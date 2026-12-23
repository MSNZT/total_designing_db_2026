CREATE TABLE address (
    address_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    street VARCHAR(150) NOT NULL,
    house_number VARCHAR(20) NOT NULL,
    apartment_office VARCHAR(20),

    UNIQUE NULLS NOT DISTINCT (street, house_number, apartment_office)
);

CREATE TABLE client (
    client_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    login VARCHAR(50) NOT NULL UNIQUE,
    password VARCHAR(32) NOT NULL CHECK (password ~ '^[0-9a-f]{32}$'),
    phone_number VARCHAR(12) NOT NULL UNIQUE
);

CREATE TABLE client_address (
    client_id UUID NOT NULL REFERENCES client(client_id),
    address_id UUID NOT NULL REFERENCES address(address_id),

    PRIMARY KEY (client_id, address_id)
);

CREATE TABLE restaurant (
    restaurant_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    restaurant_name VARCHAR(50) NOT NULL,
    address_id UUID NOT NULL UNIQUE REFERENCES address(address_id),
    description TEXT NOT NULL,
    work_start TIME NOT NULL,
    work_end TIME NOT NULL CHECK (work_end > work_start),
    inn VARCHAR(12) NOT NULL,
    ogrn VARCHAR(15) NOT NULL,
    checking_account VARCHAR(20) NOT NULL,
    rating NUMERIC(3,2) CHECK (rating BETWEEN 0 AND 5),
    status restaurant_status NOT NULL
);

CREATE TABLE courier (
    courier_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    last_name VARCHAR(50) NOT NULL,
    first_name VARCHAR(50) NOT NULL,
    middle_name VARCHAR(50) NOT NULL,
    phone_number VARCHAR(12) NOT NULL,
    status courier_status NOT NULL,
    hire_date DATE NOT NULL,
    dismissal_date DATE,
    coefficient NUMERIC(1,1) NOT NULL DEFAULT 0.1
        CHECK (coefficient BETWEEN 0.1 AND 0.5),

    CHECK (status <> 'уволен' OR dismissal_date IS NOT NULL),
    CHECK (dismissal_date >= hire_date)
);

CREATE TABLE courier_pay (
    year SMALLINT NOT NULL,
    month SMALLINT NOT NULL CHECK (month BETWEEN 1 AND 12),
    courier_id UUID NOT NULL REFERENCES courier(courier_id),
    amount NUMERIC(18,2) NOT NULL CHECK (amount >= 0 AND amount <> 'NaN'::NUMERIC),
    coefficient_used NUMERIC(1,1) NOT NULL
        CHECK (coefficient_used BETWEEN 0.1 AND 0.5),

    PRIMARY KEY (year, month, courier_id)
);

CREATE TABLE orders (
    order_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    courier_id UUID REFERENCES courier(courier_id),
    client_id UUID NOT NULL REFERENCES client(client_id),
    address_id UUID NOT NULL REFERENCES address(address_id),
    restaurant_id UUID NOT NULL REFERENCES restaurant(restaurant_id),
    order_timestamp TIMESTAMP NOT NULL,
    delivery_timestamp TIMESTAMP
        CHECK (delivery_timestamp >= order_timestamp),
    order_amount NUMERIC(12,2) NOT NULL CHECK (order_amount <> 'NaN'::NUMERIC),
    commission NUMERIC(12,2)
        GENERATED ALWAYS AS (ROUND(order_amount * 0.10, 2)) STORED NOT NULL,
    total_amount NUMERIC(13,2)
        GENERATED ALWAYS AS (
            order_amount + ROUND(order_amount * 0.10, 2)
        ) STORED NOT NULL CHECK (total_amount >= 1000),
    status order_status NOT NULL,
    pay_status order_pay_status NOT NULL DEFAULT 'ожидает',
    description TEXT NOT NULL,

    CHECK (
        status <> 'доставлен'
        OR delivery_timestamp IS NOT NULL
    ),
    CHECK (
        status NOT IN ('в_доставке', 'доставлен') 
        OR courier_id IS NOT NULL
    ),

    FOREIGN KEY (client_id, address_id)
        REFERENCES client_address(client_id, address_id),

    UNIQUE (order_id, client_id),
    UNIQUE (order_id, total_amount)
);

CREATE TABLE payment (
    payment_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    order_id UUID NOT NULL,
    payment_type payment_type NOT NULL,
    amount NUMERIC(13,2) NOT NULL,
    status payment_status NOT NULL,
    transaction_id VARCHAR(255) NOT NULL UNIQUE,
    transaction_timestamp TIMESTAMP NOT NULL,

    FOREIGN KEY (order_id, amount)
        REFERENCES orders(order_id, total_amount)
);

CREATE TABLE product_category (
    product_category_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    product_category_name VARCHAR(255) NOT NULL
);

CREATE TABLE product (
    product_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    product_name VARCHAR(255) NOT NULL,
    product_category_id UUID NOT NULL REFERENCES product_category(product_category_id),
    price NUMERIC(6,2) NOT NULL CHECK (price BETWEEN 0 AND 9999),
    restaurant_id UUID NOT NULL REFERENCES restaurant(restaurant_id),
    photo_url TEXT,
    rating NUMERIC(3,2) CHECK (rating BETWEEN 0 AND 5),
    status dish_status NOT NULL,
    description TEXT NOT NULL
);

CREATE TABLE order_structure (
    order_id UUID NOT NULL REFERENCES orders(order_id),
    product_id UUID NOT NULL REFERENCES product(product_id),
    quantity NUMERIC NOT NULL CHECK (quantity > 0 AND quantity < 'Infinity'::NUMERIC),

    PRIMARY KEY (order_id, product_id)
);

CREATE TABLE review (
    review_id UUID PRIMARY KEY DEFAULT exts.uuid_generate_v4(),
    client_id UUID NOT NULL REFERENCES client(client_id),
    review_timestamp TIMESTAMP NOT NULL,
    entity_id UUID NOT NULL,
    entity_type entity_type NOT NULL,
    order_id UUID NOT NULL,
    description TEXT NOT NULL,
    photo_url TEXT,
    rating NUMERIC(3,2) NOT NULL CHECK (rating BETWEEN 1 AND 5),

    FOREIGN KEY (order_id, client_id)
        REFERENCES orders(order_id, client_id),

    CHECK (entity_type <> 'заказ' OR entity_id = order_id),
    UNIQUE (order_id, entity_id, entity_type)
);
