-- тесты 1

-- положительный тест Подтверждено -> В процессе проживания
BEGIN;
UPDATE hotel.bookings
SET booking_status_id = (
	SELECT booking_status_id
	FROM hotel.booking_statuses
	WHERE name = 'В процессе проживания'
)
WHERE booking_id = (
    SELECT b.booking_id
    FROM hotel.bookings b
    JOIN hotel.booking_statuses bs USING (booking_status_id)
    JOIN hotel.payments p USING (booking_id)
    JOIN hotel.payment_statuses ps USING (payment_status_id)
    WHERE bs.name = 'Подтверждено' AND ps.name = 'Оплачен'
    ORDER BY b.booking_id
    LIMIT 1
)
RETURNING booking_id, booking_status_id;
ROLLBACK;

-- отрицательный тест Завершено -> Подтверждено
UPDATE hotel.bookings
SET booking_status_id = (
	SELECT booking_status_id
	FROM hotel.booking_statuses
	WHERE name = 'Подтверждено'
)
WHERE booking_id = (
    SELECT b.booking_id
    FROM hotel.bookings b
    JOIN hotel.booking_statuses bs USING (booking_status_id)
    WHERE bs.name = 'Завершено'
    ORDER BY b.booking_id
    LIMIT 1
);

-- отрицательный тест заселение по не оплаченному бронированию
UPDATE hotel.bookings
SET booking_status_id = (
    SELECT booking_status_id FROM hotel.booking_statuses
    WHERE name = 'В процессе проживания'
)
WHERE booking_id = (
    SELECT b.booking_id
    FROM hotel.bookings b
    JOIN hotel.booking_statuses bs USING (booking_status_id)
    WHERE bs.name = 'Подтверждено'
      AND NOT EXISTS (SELECT 1 FROM hotel.payments p WHERE p.booking_id = b.booking_id)
    ORDER BY b.booking_id
    LIMIT 1
);


-- тесты 2
SELECT b.booking_id
FROM hotel.bookings b
JOIN hotel.booking_statuses bs USING(booking_status_id)
JOIN hotel.payments p USING(booking_id)
JOIN hotel.payment_statuses ps USING(payment_status_id)
WHERE bs.name = 'Подтверждено' AND ps.name = 'Оплачен'
ORDER BY b.booking_id
LIMIT 1;
-- booking_id для подходящего условию бронированию = 150

SELECT b.booking_id
FROM hotel.bookings b
JOIN hotel.booking_statuses bs USING (booking_status_id)
WHERE bs.name = 'Подтверждено'
	AND NOT EXISTS (SELECT 1 FROM hotel.payments p WHERE p.booking_id = b.booking_id)
ORDER BY b.booking_id
LIMIT 1;  
-- неподходящее, не оплачен айди = 156

-- положительный тест
BEGIN;
UPDATE hotel.bookings
SET booking_status_id = (
    SELECT booking_status_id
    FROM hotel.booking_statuses
    WHERE name = 'Отменено'
)
WHERE booking_id = 150;

SELECT b.booking_id, bs.name AS booking_status, ps.name AS payment_status
FROM hotel.bookings b
JOIN hotel.booking_statuses bs USING(booking_status_id)
JOIN hotel.payments p USING(booking_id)
JOIN hotel.payment_statuses ps USING(payment_status_id)
WHERE b.booking_id = 150;
ROLLBACK;

-- отрицательный тест отмена брони без платежа ничего не создает и не меняет
BEGIN;
UPDATE hotel.bookings
SET booking_status_id = (SELECT booking_status_id FROM hotel.booking_statuses WHERE name = 'Отменено')
WHERE booking_id = 156;

SELECT * FROM hotel.payments WHERE booking_id = 156;
ROLLBACK;


-- тесты 3
BEGIN;
-- добавляем тестовый номер
INSERT INTO hotel.rooms (room_type_id, room_number, floor, price_per_night)
VALUES(1, 'TEST', 0, 1000.00);

-- положительный: смена цены попадает в журнал
UPDATE hotel.rooms SET price_per_night = 1500.00 WHERE room_number = 'TEST';

-- отрицательный: цена не изменилась
UPDATE hotel.rooms SET price_per_night = 1500.00 WHERE room_number = 'TEST';

SELECT a.*
FROM audit.room_audit a
JOIN hotel.rooms r USING(room_id)
WHERE r.room_number = 'TEST'
ORDER BY a.audit_id;
ROLLBACK;

-- вернуть назад айди
ALTER TABLE hotel.rooms ALTER COLUMN room_id RESTART WITH 51;


-- тесты 4
-- положительный непересекающиеся периоды
BEGIN;
INSERT INTO hotel.bookings (employee_id, guest_id, booking_status_id, check_in, check_out)
VALUES (1, 1, (SELECT booking_status_id FROM hotel.booking_statuses WHERE name = 'Подтверждено'),
        DATE '2030-01-10', DATE '2030-01-15');

INSERT INTO hotel.booking_rooms (booking_id, room_id, booking_price_per_night)
SELECT booking_id, 1, 5000.00
FROM hotel.bookings
WHERE check_in = DATE '2030-01-10' AND check_out = DATE '2030-01-15';

INSERT INTO hotel.bookings (employee_id, guest_id, booking_status_id, check_in, check_out)
VALUES (1, 1, (SELECT booking_status_id FROM hotel.booking_statuses WHERE name = 'Подтверждено'),
        DATE '2030-01-15', DATE '2030-01-20');

INSERT INTO hotel.booking_rooms (booking_id, room_id, booking_price_per_night)
SELECT booking_id, 1, 5000.00
FROM hotel.bookings
WHERE check_in = DATE '2030-01-15' AND check_out = DATE '2030-01-20';

SELECT b.booking_id, b.check_in, b.check_out, br.room_id
FROM hotel.bookings b
JOIN hotel.booking_rooms br USING(booking_id)
WHERE br.room_id = 1 AND b.check_in >= DATE '2030-01-01'
ORDER BY b.check_in;
ROLLBACK;


-- отрицательный тест пересечение периодов на том же номере
BEGIN;
INSERT INTO hotel.bookings (employee_id, guest_id, booking_status_id, check_in, check_out)
VALUES (1, 1, (SELECT booking_status_id FROM hotel.booking_statuses WHERE name = 'Подтверждено'),
        DATE '2030-01-10', DATE '2030-01-15');

INSERT INTO hotel.booking_rooms (booking_id, room_id, booking_price_per_night)
SELECT booking_id, 1, 5000.00
FROM hotel.bookings
WHERE check_in = DATE '2030-01-10' AND check_out = DATE '2030-01-15';


INSERT INTO hotel.bookings (employee_id, guest_id, booking_status_id, check_in, check_out)
VALUES (1, 1, (SELECT booking_status_id FROM hotel.booking_statuses WHERE name = 'Подтверждено'),
        DATE '2030-01-12', DATE '2030-01-17');

INSERT INTO hotel.booking_rooms (booking_id, room_id, booking_price_per_night)
SELECT booking_id, 1, 5000.00
FROM hotel.bookings
WHERE check_in = DATE '2030-01-12' AND check_out = DATE '2030-01-17';
ROLLBACK;


-- тесты 5
-- положительный тест смена цены номера в rooms не меняет цену в существующей брони
BEGIN;
SELECT booking_price_per_night
FROM hotel.booking_rooms 
WHERE booking_id = 1 AND room_id = 44; 
-- 5300.00

UPDATE hotel.rooms SET price_per_night = price_per_night + 100 WHERE room_id = 44;
SELECT booking_price_per_night
FROM hotel.booking_rooms 
WHERE booking_id = 1 AND room_id = 44;
-- 5300.00
ROLLBACK;

-- отрицательный тест прямое изменение цены в брони
UPDATE hotel.booking_rooms
SET booking_price_per_night = booking_price_per_night + 100
WHERE booking_id = 1;


SELECT MAX(room_id) FROM hotel.rooms;  -- 50
ALTER TABLE hotel.rooms ALTER COLUMN room_id RESTART WITH 51;
SELECT MAX(booking_id) FROM hotel.bookings;  -- 200
ALTER TABLE hotel.bookings ALTER COLUMN booking_id RESTART WITH 201;
ALTER TABLE audit.room_audit ALTER COLUMN audit_id RESTART WITH 1;