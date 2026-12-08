-- триггер 1
-- проверка разрешенных переходов
CREATE OR REPLACE FUNCTION hotel.check_booking_status_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_status VARCHAR(100);
    v_new_status VARCHAR(100);
BEGIN
	SELECT name INTO v_old_status
	FROM hotel.booking_statuses
	WHERE booking_status_id = OLD.booking_status_id;

	SELECT name INTO v_new_status
	FROM hotel.booking_statuses
	WHERE booking_status_id = NEW.booking_status_id;

	IF v_old_status = 'Подтверждено' AND v_new_status = 'В процессе проживания' THEN
		IF NOT EXISTS (
			SELECT 1 FROM hotel.payments p
			JOIN hotel.payment_statuses ps USING(payment_status_id)
			WHERE p.booking_id = OLD.booking_id AND ps.name = 'Оплачен'
		) THEN
			RAISE EXCEPTION 'Заселение возможно только по оплаченному бронированию (booking_id = %)', OLD.booking_id;
		END IF;
	END IF;

	IF (v_old_status = 'Подтверждено' AND v_new_status IN ('В процессе проживания', 'Отменено')) 
			OR (v_old_status = 'В процессе проживания' AND v_new_status = 'Завершено') THEN
		RETURN NEW;
	END IF;

	RAISE EXCEPTION 'Недопустимый переход статуса бронирования: % -> %', v_old_status, v_new_status;
END;
$$;


CREATE TRIGGER trg_check_booking_status_transition
BEFORE UPDATE OF booking_status_id ON hotel.bookings
FOR EACH ROW
WHEN (NEW.booking_status_id IS DISTINCT FROM OLD.booking_status_id)
EXECUTE FUNCTION hotel.check_booking_status_transition();



-- триггер 2
-- возврат оплаты
CREATE OR REPLACE FUNCTION hotel.refund_payment_on_booking_cancel()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_cancelled_status_id INTEGER;
    v_paid_status_id INTEGER;
    v_refunded_status_id INTEGER;
BEGIN
	SELECT booking_status_id INTO v_cancelled_status_id
	FROM hotel.booking_statuses
    WHERE name = 'Отменено';
	
	SELECT payment_status_id INTO v_paid_status_id
	FROM hotel.payment_statuses
    WHERE name = 'Оплачен';

	SELECT payment_status_id INTO v_refunded_status_id
    FROM hotel.payment_statuses
    WHERE name = 'Возвращен';

	IF NEW.booking_status_id = v_cancelled_status_id
		AND OLD.booking_status_id IS DISTINCT FROM NEW.booking_status_id THEN
		UPDATE hotel.payments
		SET payment_status_id = v_refunded_status_id
		WHERE booking_id = NEW.booking_id
  			AND payment_status_id = v_paid_status_id;
	END IF;		
	RETURN NULL;
END;
$$;

CREATE TRIGGER trg_refund_payment_on_booking_cancel
AFTER UPDATE OF booking_status_id ON hotel.bookings
FOR EACH ROW
EXECUTE FUNCTION hotel.refund_payment_on_booking_cancel();


-- триггер 3
-- изменения цены комнат в журнал аудита
-- создание журнала
CREATE SCHEMA IF NOT EXISTS audit;
CREATE TABLE audit.room_audit (
    audit_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    room_id INTEGER NOT NULL,
    old_price_per_night NUMERIC(10, 2),
    new_price_per_night NUMERIC(10, 2),
    changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
	changed_by TEXT NOT NULL DEFAULT CURRENT_USER
);


CREATE OR REPLACE FUNCTION audit.audit_room_prices()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
	IF TG_OP = 'INSERT' THEN
        INSERT INTO audit.room_audit (room_id, old_price_per_night, new_price_per_night)
        VALUES (NEW.room_id, NULL, NEW.price_per_night);
    ELSIF OLD.price_per_night IS DISTINCT FROM NEW.price_per_night THEN
        INSERT INTO audit.room_audit (room_id, old_price_per_night, new_price_per_night)
        VALUES (NEW.room_id, OLD.price_per_night, NEW.price_per_night);
    END IF;
	RETURN NULL;
END;
$$;


CREATE TRIGGER trg_audit_room_prices
AFTER INSERT OR UPDATE OF price_per_night ON hotel.rooms
FOR EACH ROW
EXECUTE FUNCTION audit.audit_room_prices();


-- триггер 4
-- пересечение броней
CREATE OR REPLACE FUNCTION hotel.check_room_availability()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_check_in  DATE;
    v_check_out DATE;
BEGIN
    SELECT check_in, check_out INTO v_check_in, v_check_out
    FROM hotel.bookings
    WHERE booking_id = NEW.booking_id;

    IF EXISTS (
        SELECT 1
        FROM hotel.booking_rooms br
        JOIN hotel.bookings b USING(booking_id)
        JOIN hotel.booking_statuses bs USING(booking_status_id)
        WHERE br.room_id = NEW.room_id
          AND br.booking_id <> NEW.booking_id
          AND bs.name IN ('Подтверждено', 'В процессе проживания')
          AND b.check_in < v_check_out AND b.check_out > v_check_in
    ) THEN
        RAISE EXCEPTION 'Номер % уже занят на период % - %', NEW.room_id, v_check_in, v_check_out;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_check_room_availability
BEFORE INSERT OR UPDATE OF room_id ON hotel.booking_rooms
FOR EACH ROW
EXECUTE FUNCTION hotel.check_room_availability();


-- триггер 5
-- запрет изменения зафиксированной цены
CREATE OR REPLACE FUNCTION hotel.prevent_booking_price_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'Цена номера в бронировании не может быть изменена (booking_id = %, room_id = %)',
        OLD.booking_id, OLD.room_id;
END;
$$;

CREATE TRIGGER trg_prevent_booking_price_change
BEFORE UPDATE OF booking_price_per_night ON hotel.booking_rooms
FOR EACH ROW
WHEN (NEW.booking_price_per_night IS DISTINCT FROM OLD.booking_price_per_night)
EXECUTE FUNCTION hotel.prevent_booking_price_change();
