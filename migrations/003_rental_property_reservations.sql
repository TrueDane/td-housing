ALTER TABLE properties
    ADD COLUMN rental_unit_key VARCHAR(100) CHARACTER SET ascii COLLATE ascii_general_ci NULL,
    ADD COLUMN rental_provisioning TINYINT UNSIGNED NOT NULL DEFAULT 0,
    ADD COLUMN rental_draft JSON NULL,
    ADD UNIQUE KEY uq_housing_rental_unit (rental_unit_key);
