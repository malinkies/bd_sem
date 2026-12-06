SET search_path TO hotel, public;

-- Ближайшие бронирования
SELECT booking_id, guest_id, check_in, check_out
FROM bookings
WHERE check_in >= CURRENT_DATE
ORDER BY check_in
LIMIT 10;


-- Подробная информация о бронированиях
SELECT b.booking_id,
	CONCAT_WS(' ', g.first_name, g.last_name) AS guest_name,
	CONCAT_WS(' ', e.first_name, e.last_name) AS employee_name,
	bs.name AS booking_status,
	b.check_in,	b.check_out
FROM bookings b
JOIN guests g USING(guest_id)
JOIN employees e USING(employee_id)
JOIN booking_statuses bs USING(booking_status_id)
ORDER BY b.check_in DESC;


-- Список номеров, входящих в каждое бронирование
SELECT b.booking_id,
	r.room_number,
	rt.name AS room_type,
	br.booking_price_per_night
FROM bookings b
JOIN booking_rooms br USING(booking_id)
JOIN rooms r USING(room_id)
JOIN room_types rt USING(room_type_id)
ORDER BY b.booking_id, r.room_number;


-- Клиенты, у которых нет ни одного бронирования
SELECT g.guest_id,
	CONCAT_WS(' ', g.first_name, g.last_name) AS guest_name,
	g.email
FROM guests g
LEFT JOIN bookings b USING(guest_id)
WHERE b.booking_id IS NULL
ORDER BY 1;


-- Количество бронирований, оформленных каждым сотрудником, у которых есть 2+ бронирования
SELECT e.employee_id,
	e.first_name,
	e.last_name,
	COUNT(b.booking_id) AS bookings_count
FROM employees e
JOIN bookings b USING(employee_id)
GROUP BY e.employee_id, e.first_name, e.last_name
HAVING COUNT(b.booking_id) > 1
ORDER BY bookings_count DESC;


-- Типы номеров с количеством номеров и средней ценой
SELECT rt.name AS room_type, COUNT(*) AS rooms_count, ROUND(AVG(r.price_per_night), 2) AS avg_price
FROM rooms r
JOIN room_types rt USING(room_type_id)
GROUP BY rt.name
HAVING COUNT(*) > 3
ORDER BY avg_price DESC;


-- Информация о платежах по каждому сотруднику
SELECT e.employee_id,
	e.first_name,
	e.last_name,
	COUNT(p.payment_id) AS payments_count,
	COALESCE(SUM(p.amount) FILTER (WHERE ps.name = 'Оплачен'), 0) AS received_amount,
	COALESCE(SUM(p.amount) FILTER (WHERE ps.name = 'Возвращен'), 0) AS refunded_amount
FROM employees e
JOIN payments p USING(employee_id)
JOIN payment_statuses ps USING(payment_status_id)
GROUP BY e.employee_id, e.first_name, e.last_name
ORDER BY received_amount DESC;


-- Номера, стоимость которых выше средней стоимости всех номеров гостиницы
SELECT room_id, room_number, price_per_night
FROM rooms
WHERE price_per_night > (SELECT AVG(price_per_night) FROM rooms)
ORDER BY price_per_night DESC;


-- Клиенты, у которых есть завершенные бронирования
SELECT g.guest_id, g.first_name, g.last_name, g.email
FROM guests g
WHERE EXISTS (SELECT 1 
	FROM bookings b 
	JOIN booking_statuses bs USING(booking_status_id)
    WHERE b.guest_id = g.guest_id AND bs.name = 'Завершено')
ORDER BY 1;


-- Расчет полной стоимости каждого бронирования
WITH booking_costs AS (
SELECT b.booking_id, b.check_in, b.check_out,
	(b.check_out - b.check_in) AS nights_count,
	SUM(br.booking_price_per_night * (b.check_out - b.check_in)) AS total_cost
FROM bookings b
JOIN booking_rooms br USING(booking_id)
GROUP BY b.booking_id, b.check_in, b.check_out
)
SELECT booking_id, check_in, check_out, nights_count, total_cost
FROM booking_costs
ORDER BY 1;


-- Рейтинг сотрудников по количеству оформленных бронирований
WITH employee_statistics AS (
SELECT e.employee_id, e.first_name, e.last_name, COUNT(b.booking_id) AS bookings_count
FROM employees e
LEFT JOIN bookings b USING(employee_id)
GROUP BY e.employee_id, e.first_name, e.last_name
)
SELECT employee_id, first_name, last_name, bookings_count,
	RANK() OVER (ORDER BY bookings_count DESC) AS employee_rank
FROM employee_statistics
ORDER BY employee_rank, employee_id;


-- Все люди участвующие в системе
SELECT g.guest_id AS id, g.first_name, g.last_name, g.email, 'Клиент' AS position
FROM guests g
UNION
SELECT e.employee_id AS id, e.first_name, e.last_name, e.email, p.name AS position
FROM employees e
JOIN positions p USING(position_id);


-- Информация о бронированиях с определением периодаЫ
SELECT b.booking_id,
	CONCAT_WS(' ', g.first_name, g.last_name) AS guest_name, check_in, check_out,
	b.check_out - b.check_in AS nights_count, CASE
		WHEN b.check_in > CURRENT_DATE THEN 'Предстоящие'
		WHEN b.check_out > CURRENT_DATE THEN 'Текущие'
		ELSE 'Прошедшие' END AS booking_period,
	bs.name AS status
FROM bookings b
JOIN guests g USING(guest_id)
JOIN booking_statuses bs USING(booking_status_id)
ORDER BY b.check_in;


-- Сводная информация о бронированиях
CREATE OR REPLACE VIEW hotel.booking_summary AS
SELECT b.booking_id,
    CONCAT_WS(' ', g.first_name, g.last_name) AS guest_name,
    CONCAT_WS(' ', e.first_name, e.last_name) AS employee_name,
    bs.name AS booking_status, b.check_in, b.check_out,
    b.check_out - b.check_in AS nights_count,
    COUNT(br.room_id) AS rooms_count,
    COALESCE(SUM(br.booking_price_per_night * (b.check_out - b.check_in)), 0) AS total_cost
FROM bookings b
JOIN guests g USING(guest_id)
JOIN employees e USING(employee_id)
JOIN booking_statuses bs USING(booking_status_id)
LEFT JOIN booking_rooms br USING(booking_id)
GROUP BY b.booking_id, g.first_name, g.last_name, e.first_name, e.last_name, bs.name, b.check_in, b.check_out;

SELECT * FROM booking_summary ORDER BY check_in DESC;
-- Платежи, сумма которых не совпадает со стоимостью бронирования
-- должно вернуть пустой результат
SELECT p.payment_id, p.booking_id, p.amount, bsum.total_cost
FROM payments p
JOIN booking_summary bsum USING(booking_id)
WHERE p.amount <> bsum.total_cost;


-- Загрузка гостиничных номеров - количество бронирований каждого номера, самые популярные сначала
SELECT r.room_id, r.room_number, rt.name AS room_type, r.price_per_night, COUNT(br.booking_id) AS bookings_count
FROM rooms r
JOIN room_types rt USING(room_type_id)
LEFT JOIN booking_rooms br USING(room_id)
GROUP BY r.room_id, r.room_number, rt.name, r.price_per_night
ORDER BY bookings_count DESC, r.room_number;


-- Бронирования, по которым отсутствует платеж
SELECT b.booking_id,
	CONCAT_WS(' ', g.first_name, g.last_name) AS guest_name,
	b.check_in, b.check_out, bs.name AS booking_status
FROM bookings b
JOIN guests g USING(guest_id)
JOIN booking_statuses bs USING(booking_status_id)
LEFT JOIN payments p USING(booking_id)
WHERE p.payment_id IS NULL
ORDER BY b.check_in;
