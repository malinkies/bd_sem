CREATE SCHEMA IF NOT EXISTS hotel;
SET search_path TO hotel, public;

-- Должности сотрудников
CREATE TABLE positions (
    position_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);


-- Статусы платежей
CREATE TABLE payment_statuses (
    payment_status_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);


-- Статусы бронирований
CREATE TABLE booking_statuses (
    booking_status_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);


-- Типы номеров
CREATE TABLE room_types (
    room_type_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT,
    capacity INTEGER NOT NULL,

    CONSTRAINT ck_room_types_capacity
        CHECK (capacity > 0)
);


-- Сотрудники
CREATE TABLE employees (
    employee_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    position_id INTEGER NOT NULL,
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    phone VARCHAR(12) NOT NULL,

    CONSTRAINT fk_employees_positions
        FOREIGN KEY (position_id)
        REFERENCES positions(position_id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_employees_first_name
        CHECK (LENGTH(TRIM(first_name)) > 0),

    CONSTRAINT ck_employees_last_name
        CHECK (LENGTH(TRIM(last_name)) > 0),

    CONSTRAINT ck_employees_email
        CHECK (email ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}$'),

    CONSTRAINT ck_employees_phone
        CHECK (phone ~ '^[+]7[0-9]{10}$')
);


-- Клиенты
CREATE TABLE guests (
    guest_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    phone VARCHAR(12) NOT NULL,

    CONSTRAINT ck_guests_first_name
        CHECK (LENGTH(TRIM(first_name)) > 0),

    CONSTRAINT ck_guests_last_name
        CHECK (LENGTH(TRIM(last_name)) > 0),

    CONSTRAINT ck_guests_email
        CHECK (email ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}$'),

    CONSTRAINT ck_guests_phone
        CHECK (phone ~ '^[+]7[0-9]{10}$')
);


-- Номера гостиницы
CREATE TABLE rooms (
    room_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    room_type_id INTEGER NOT NULL,
    room_number VARCHAR(10) NOT NULL UNIQUE,
    floor INTEGER NOT NULL,
    price_per_night NUMERIC(10, 2) NOT NULL,

    CONSTRAINT fk_rooms_room_types
        FOREIGN KEY (room_type_id)
        REFERENCES room_types(room_type_id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_rooms_price
        CHECK (price_per_night > 0),

	CONSTRAINT ck_rooms_floor
    	CHECK (floor >= 0)
);


-- Бронирования
CREATE TABLE bookings (
    booking_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id INTEGER NOT NULL,
    guest_id INTEGER NOT NULL,
    booking_status_id INTEGER NOT NULL,
    check_in DATE NOT NULL,
    check_out DATE NOT NULL,

    CONSTRAINT fk_bookings_employees
        FOREIGN KEY (employee_id)
        REFERENCES employees(employee_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_bookings_guests
        FOREIGN KEY (guest_id)
        REFERENCES guests(guest_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_bookings_statuses
        FOREIGN KEY (booking_status_id)
        REFERENCES booking_statuses(booking_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_bookings_dates
        CHECK (check_out > check_in)
);


-- Номера в бронированиях
CREATE TABLE booking_rooms (
    booking_id INTEGER NOT NULL,
    room_id INTEGER NOT NULL,
    booking_price_per_night NUMERIC(10, 2) NOT NULL,

    PRIMARY KEY (booking_id, room_id),

    CONSTRAINT fk_booking_rooms_bookings
        FOREIGN KEY (booking_id)
        REFERENCES bookings(booking_id)
        ON DELETE CASCADE
        ,

    CONSTRAINT fk_booking_rooms_rooms
        FOREIGN KEY (room_id)
        REFERENCES rooms(room_id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_booking_rooms_price
        CHECK (booking_price_per_night > 0)
);


-- Платежи
CREATE TABLE payments (
    payment_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id INTEGER NOT NULL UNIQUE,
    payment_status_id INTEGER NOT NULL,
    employee_id INTEGER NOT NULL,
    amount NUMERIC(10, 2) NOT NULL,
    payment_date TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_payments_bookings
        FOREIGN KEY (booking_id)
        REFERENCES bookings(booking_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_payments_statuses
        FOREIGN KEY (payment_status_id)
        REFERENCES payment_statuses(payment_status_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_payments_employees
        FOREIGN KEY (employee_id)
        REFERENCES employees(employee_id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_payments_amount
        CHECK (amount > 0)
);
