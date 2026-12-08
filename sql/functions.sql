SET search_path TO hotel, public;

-- стоимость бронирования
CREATE OR REPLACE FUNCTION hotel.get_booking_cost(p_booking_id INTEGER)
RETURNS NUMERIC(10, 2)
LANGUAGE sql
AS $$
SELECT SUM(br.booking_price_per_night * (b.check_out - b.check_in))
FROM bookings b
JOIN booking_rooms br USING (booking_id)
WHERE b.booking_id = p_booking_id;
$$;

SELECT get_booking_cost(1);

-- 8 * 5300 = 42400
SELECT br.booking_price_per_night, b.check_in, b.check_out
FROM bookings b
JOIN booking_rooms br USING (booking_id) 
WHERE booking_id = 1;




-- платежи за указанный период
CREATE OR REPLACE FUNCTION hotel.get_payments_by_period(p_date_from DATE, p_date_to DATE)
RETURNS TABLE (booking_id INTEGER, guest_name TEXT, amount NUMERIC(10, 2), 
	payment_date TIMESTAMPTZ, payment_status VARCHAR(100))
LANGUAGE plpgsql
AS $$
BEGIN
	IF p_date_from > p_date_to THEN
		RAISE EXCEPTION 'Начало периода не может быть позже его окончания';
	END IF;	
	RETURN QUERY
	SELECT b.booking_id, CONCAT_WS(' ', g.first_name, g.last_name), p.amount, p.payment_date, ps.name
	FROM payments p
	JOIN bookings b USING (booking_id)
	JOIN guests g USING (guest_id)
	JOIN payment_statuses ps USING (payment_status_id)
	WHERE p.payment_date::date >= p_date_from AND p.payment_date::date < p_date_to + 1
	ORDER BY p.payment_date;
END;
$$;

SELECT * FROM get_payments_by_period('2026-01-01', '2026-01-31');



-- регистрация платежа
CREATE OR REPLACE FUNCTION hotel.register_booking_payment(
	p_booking_id INTEGER,
	p_employee_id INTEGER,
	p_amount NUMERIC(10, 2)
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
	v_booking_status VARCHAR(100);
	v_expected_amount NUMERIC(10, 2);
	v_payment_status_id INTEGER;
	v_payment_id INTEGER;
BEGIN
    SELECT bs.name INTO v_booking_status
    FROM bookings b
    JOIN booking_statuses bs USING (booking_status_id)
    WHERE b.booking_id = p_booking_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Бронирование % не найдено', p_booking_id;
    END IF;

    IF v_booking_status <> 'Подтверждено' THEN
        RAISE EXCEPTION 'Оплата возможна только по подтвержденному бронированию';
    END IF;

    IF EXISTS (SELECT 1 FROM payments WHERE booking_id = p_booking_id) THEN
        RAISE EXCEPTION 'Для бронирования % платеж уже существует', p_booking_id;
    END IF;

    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Сумма платежа должна быть положительной';
    END IF;

    v_expected_amount := get_booking_cost(p_booking_id);

	IF v_expected_amount IS NULL THEN
	    RAISE EXCEPTION 'В бронировании % нет номеров, оплата невозможна', p_booking_id;
	END IF;
	
    IF p_amount <> v_expected_amount THEN
        RAISE EXCEPTION 'Неверная сумма платежа. Ожидается %, получено %', v_expected_amount, p_amount;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM employees WHERE employee_id = p_employee_id) THEN
        RAISE EXCEPTION 'Сотрудник % не найден', p_employee_id;
    END IF;

    SELECT payment_status_id INTO v_payment_status_id
    FROM payment_statuses
    WHERE name = 'Оплачен';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Статус платежа "Оплачен" не найден';
    END IF;

    INSERT INTO payments (booking_id, payment_status_id, employee_id, amount)
    VALUES (p_booking_id, v_payment_status_id, p_employee_id, p_amount)
    RETURNING payment_id INTO v_payment_id;

    RETURN v_payment_id;
END;
$$;



-- проверка, но я не хочу портить данные
SET search_path TO hotel, public;

BEGIN;
-- бронирование: со статусом «Подтверждено», без платежа, хотя бы с одним номером
WITH candidate AS (
SELECT b.booking_id, b.employee_id
FROM bookings b
JOIN booking_statuses bs USING (booking_status_id)
WHERE bs.name = 'Подтверждено'
AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.booking_id = b.booking_id)
AND EXISTS (SELECT 1 FROM booking_rooms br WHERE br.booking_id = b.booking_id)
ORDER BY b.booking_id
LIMIT 1
)
-- регистрируем по нему платеж
SELECT register_booking_payment(
booking_id, employee_id, get_booking_cost(booking_id)) AS payment_id
FROM candidate;

--что-то неправильное
SELECT register_booking_payment(booking_id, employee_id, 100.00) AS payment_id
FROM candidate;

-- проверяем что вставилось
SELECT p.payment_id, p.booking_id, p.amount, ps.name AS status, p.payment_date
FROM payments p
JOIN payment_statuses ps USING (payment_status_id)
WHERE p.payment_id = (SELECT MAX(payment_id) FROM payments);

-- откатываем
ROLLBACK;

-- проверка что ничего не изменилось
SELECT MAX(payment_id) FROM payments;
-- вернуть генерацию к норм числу
ALTER TABLE payments
ALTER COLUMN payment_id RESTART WITH 176;



