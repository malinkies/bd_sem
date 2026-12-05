SET search_path TO hotel, public;

-- 1. Заполнение справочников.
INSERT INTO positions (name)
VALUES
    ('Администратор'),
    ('Менеджер по бронированию'),
    ('Сотрудник стойки регистрации'),
    ('Кассир'),
    ('Оператор call-центра');

INSERT INTO room_types (name, description, capacity)
VALUES
    ('Одноместный', 'Одна односпальная кровать, рабочее место', 1),
    ('Стандарт', 'Двуспальная кровать или две односпальные', 2),
    ('Комфорт', 'Увеличенная площадь, зона отдыха', 2),
    ('Семейный', 'Двуспальная кровать и дополнительные спальные места', 4),
    ('Люкс', NULL, 3);

INSERT INTO booking_statuses (name)
VALUES
    ('Подтверждено'),
    ('В процессе проживания'),
    ('Завершено'),
    ('Отменено');

INSERT INTO payment_statuses (name)
VALUES
    ('Оплачен'),
    ('Возвращен');


-- 2. Промежуточные таблицы. 
CREATE SCHEMA temp;

CREATE TABLE temp.tmp_employee (position TEXT, first_name TEXT, last_name TEXT, email TEXT, phone TEXT);
CREATE TABLE temp.tmp_guest (first_name TEXT, last_name TEXT, email TEXT, phone TEXT);
CREATE TABLE temp.tmp_room (room_type TEXT, room_number TEXT, floor TEXT, price_per_night TEXT);
CREATE TABLE temp.tmp_booking (employee_email TEXT, guest_email TEXT, status TEXT, check_in TEXT, check_out TEXT);
CREATE TABLE temp.tmp_booking_room (guest_email TEXT, check_in TEXT, check_out TEXT, room_number TEXT, booking_price_per_night TEXT);
CREATE TABLE temp.tmp_payment (guest_email TEXT, check_in TEXT, check_out TEXT, status TEXT, employee_email TEXT, amount TEXT, payment_date TEXT);

-- 3. Загрузка CSV в промежуточные таблицы командами psql. в psql tool.
/*
\copy temp.tmp_employee FROM 'C:\Users\Malika\Desktop\csv\employees.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
\copy temp.tmp_guest FROM 'C:\Users\Malika\Desktop\csv\guests.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
\copy temp.tmp_room FROM 'C:\Users\Malika\Desktop\csv\rooms.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
\copy temp.tmp_booking FROM 'C:\Users\Malika\Desktop\csv\bookings.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
\copy temp.tmp_booking_room FROM 'C:\Users\Malika\Desktop\csv\booking_rooms.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
\copy temp.tmp_payment FROM 'C:\Users\Malika\Desktop\csv\payments.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
*/

-- 4. Перенос данных в hotel в порядке внешних ключей.
INSERT INTO hotel.employees (position_id, first_name, last_name, email, phone)
SELECT p.position_id, trim(s.first_name), trim(s.last_name), lower(trim(s.email)), trim(s.phone)
FROM temp.tmp_employee s
JOIN hotel.positions p ON p.name = trim(s.position);

INSERT INTO hotel.guests (first_name, last_name, email, phone)
SELECT trim(first_name), trim(last_name), lower(trim(email)), trim(phone)
FROM temp.tmp_guest;

INSERT INTO hotel.rooms (room_type_id, room_number, floor, price_per_night)
SELECT rt.room_type_id, trim(s.room_number), trim(s.floor)::int, replace(trim(s.price_per_night), ',', '.')::numeric(10,2)
FROM temp.tmp_room s
JOIN hotel.room_types rt ON rt.name = trim(s.room_type);

INSERT INTO hotel.bookings (employee_id, guest_id, booking_status_id, check_in, check_out)
SELECT e.employee_id, g.guest_id, bs.booking_status_id, trim(s.check_in)::date, trim(s.check_out)::date
FROM temp.tmp_booking s
JOIN hotel.employees e ON e.email = lower(trim(s.employee_email))
JOIN hotel.guests g ON g.email = lower(trim(s.guest_email))
JOIN hotel.booking_statuses bs ON bs.name = trim(s.status);

INSERT INTO hotel.booking_rooms (booking_id, room_id, booking_price_per_night)
SELECT b.booking_id, r.room_id, replace(trim(s.booking_price_per_night), ',', '.')::numeric(10,2)
FROM temp.tmp_booking_room s
JOIN hotel.guests g ON g.email = lower(trim(s.guest_email))
JOIN hotel.bookings b ON b.guest_id = g.guest_id
	AND b.check_in = trim(s.check_in)::date
	AND b.check_out = trim(s.check_out)::date
JOIN hotel.rooms r ON r.room_number = trim(s.room_number);

INSERT INTO hotel.payments (booking_id, payment_status_id, employee_id, amount, payment_date)
SELECT b.booking_id, ps.payment_status_id, e.employee_id, replace(trim(s.amount), ',', '.')::numeric(10,2), trim(s.payment_date)::timestamptz
FROM temp.tmp_payment s
JOIN hotel.guests g ON g.email = lower(trim(s.guest_email))
JOIN hotel.bookings b ON b.guest_id = g.guest_id
	AND b.check_in = trim(s.check_in)::date
	AND b.check_out = trim(s.check_out)::date
JOIN hotel.payment_statuses ps ON ps.name = trim(s.status)
JOIN hotel.employees e ON e.email = lower(trim(s.employee_email));

-- 5. Удаление промежуточных таблиц.
DROP SCHEMA temp CASCADE;
