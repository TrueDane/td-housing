CREATE TABLE IF NOT EXISTS td_housing_furniture_orders (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    buyer VARCHAR(100) COLLATE utf8mb4_bin NOT NULL,
    request_key VARCHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    price INT UNSIGNED NOT NULL,
    state ENUM('payment','paid','declined') NOT NULL DEFAULT 'payment',
    PRIMARY KEY (id),
    UNIQUE KEY uq_furniture_order_request (buyer, request_key),
    KEY ix_furniture_orders_recovery (buyer, state)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS td_housing_furniture_items (
    serial CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    token CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    order_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    model VARCHAR(100) NOT NULL,
    label VARCHAR(100) NOT NULL,
    furniture_type VARCHAR(24) NULL,
    holder VARCHAR(100) COLLATE utf8mb4_bin NOT NULL,
    state ENUM('delivery','carried','placing','placed','returning','archived') NOT NULL DEFAULT 'delivery',
    property_id INT UNSIGNED NULL,
    contract_id VARCHAR(20) CHARACTER SET ascii COLLATE ascii_bin NULL,
    placement JSON NULL,
    operation_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    PRIMARY KEY (serial),
    KEY ix_furniture_order (order_id, state),
    KEY ix_furniture_property (property_id, state),
    KEY ix_furniture_contract (contract_id, state),
    KEY ix_furniture_holder (holder, state)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
