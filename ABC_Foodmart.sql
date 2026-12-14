/* 1. STORE */

CREATE TABLE public.store (
    store_id SERIAL,
    store_name VARCHAR(100) NOT NULL,
    store_address VARCHAR(100) NOT NULL,
    store_phone VARCHAR(20),

    CONSTRAINT pk_store
        PRIMARY KEY (store_id),

    CONSTRAINT uq_store_store_name
        UNIQUE (store_name)
);


/* 2. POSITION */

CREATE TABLE public.position (
    position_id SERIAL,
    position_name VARCHAR(100) NOT NULL,
    hourly_rate NUMERIC(10,2) NOT NULL,

    CONSTRAINT pk_position
        PRIMARY KEY (position_id),

    CONSTRAINT uq_position_position_name
        UNIQUE (position_name),

    CONSTRAINT ck_position_hourly_rate_nonnegative
        CHECK (hourly_rate >= 0)
);


/* 3. PAY PERIOD */

CREATE TABLE public.pay_period (
    pay_period_id SERIAL,
    period_start DATE NOT NULL,
    period_end DATE NOT NULL,
    pay_date DATE NOT NULL,

    CONSTRAINT pk_pay_period
        PRIMARY KEY (pay_period_id),

    CONSTRAINT ck_pay_period_dates
        CHECK (period_end >= period_start),

    CONSTRAINT ck_pay_period_paydate
        CHECK (pay_date >= period_end)
);


/* 4. PAY TYPE */

CREATE TABLE public.pay_type (
    pay_type_id SERIAL,
    pay_type VARCHAR(30) NOT NULL,
    multiplier NUMERIC(4,2) NOT NULL,

    CONSTRAINT pk_pay_type
        PRIMARY KEY (pay_type_id),

    CONSTRAINT uq_pay_type_pay_type
        UNIQUE (pay_type),

    CONSTRAINT ck_pay_type_multiplier_positive
        CHECK (multiplier > 0)
);


/* 5. CATEGORY */

CREATE TABLE public.category (
    category_id SERIAL,
    category_name VARCHAR(30) NOT NULL,

    CONSTRAINT pk_category
        PRIMARY KEY (category_id),

    CONSTRAINT uq_category_category_name
        UNIQUE (category_name)
);


/* 6. VENDOR */

CREATE TABLE public.vendor (
    vendor_id SERIAL,
    vendor_name VARCHAR(100) NOT NULL,
    vendor_phone VARCHAR(20) NOT NULL,
    vendor_contact VARCHAR(100),

    CONSTRAINT pk_vendor
        PRIMARY KEY (vendor_id),

    CONSTRAINT uq_vendor_vendor_name
        UNIQUE (vendor_name)
);


/* 7. PAYMENT TYPE */

CREATE TABLE public.payment_type (
    payment_type_id SERIAL,
    payment_type VARCHAR(30) NOT NULL,

    CONSTRAINT pk_payment_type
        PRIMARY KEY (payment_type_id),

    CONSTRAINT uq_payment_type_payment_type
        UNIQUE (payment_type)
);


/* 8. PAYEE DETAIL */

CREATE TABLE public.payee_detail (
    payee_id SERIAL,
    payee_name VARCHAR(100) NOT NULL,
    payee_phone VARCHAR(20),

    CONSTRAINT pk_payee_detail
        PRIMARY KEY (payee_id)
);


/* 9. EMPLOYEE */

CREATE TABLE public.employee (
    employee_id SERIAL,
    store_id INTEGER NOT NULL,
    position_id INTEGER NOT NULL,
    manager_id INTEGER,
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NOT NULL,
    employee_phone VARCHAR(20),

    CONSTRAINT pk_employee
        PRIMARY KEY (employee_id),

    CONSTRAINT fk_employee_store_id
        FOREIGN KEY (store_id)
        REFERENCES public.store (store_id),

    CONSTRAINT fk_employee_position_id
        FOREIGN KEY (position_id)
        REFERENCES public.position (position_id),

    CONSTRAINT fk_employee_manager_id
        FOREIGN KEY (manager_id)
        REFERENCES public.employee (employee_id),

    CONSTRAINT ck_employee_manager_not_self
        CHECK (
            manager_id IS NULL
            OR manager_id <> employee_id
        )
);


/* 10. PRODUCT */

CREATE TABLE public.product (
    product_id SERIAL,
    category_id INTEGER NOT NULL,
    product_name VARCHAR(100) NOT NULL,
    retail_price NUMERIC(10,2) NOT NULL,

    CONSTRAINT pk_product
        PRIMARY KEY (product_id),

    CONSTRAINT fk_product_category_id
        FOREIGN KEY (category_id)
        REFERENCES public.category (category_id),

    CONSTRAINT ck_product_retail_price_nonnegative
        CHECK (retail_price >= 0)
);


/* 11. SHIFT */

CREATE TABLE public.shift (
    employee_id INTEGER,
    shift_date DATE,
    shift_start TIMESTAMP,
    shift_end TIMESTAMP NOT NULL,

    CONSTRAINT pk_shift
        PRIMARY KEY (
            employee_id,
            shift_date,
            shift_start
        ),

    CONSTRAINT fk_shift_employee_id
        FOREIGN KEY (employee_id)
        REFERENCES public.employee (employee_id),

    CONSTRAINT ck_shift_end_after_start
        CHECK (shift_end > shift_start),

    CONSTRAINT ck_shift_date_matches_start
        CHECK (
            shift_date = CAST(shift_start AS DATE)
        )
);


/* 12. TIME OFF */

CREATE TABLE public.time_off (
    employee_id INTEGER,
    approved_by INTEGER,
    time_off_start DATE,
    time_off_end DATE NOT NULL,
    request_status VARCHAR(100) NOT NULL,

    CONSTRAINT pk_time_off
        PRIMARY KEY (
            employee_id,
            time_off_start
        ),

    CONSTRAINT fk_time_off_employee_id
        FOREIGN KEY (employee_id)
        REFERENCES public.employee (employee_id),

    CONSTRAINT fk_time_off_approved_by
        FOREIGN KEY (approved_by)
        REFERENCES public.employee (employee_id),

    CONSTRAINT ck_time_off_valid_dates
        CHECK (
            time_off_end >= time_off_start
        ),

    CONSTRAINT ck_time_off_status
        CHECK (
            request_status IN (
                'Approved',
                'Denied',
                'Pending'
            )
        )
);


/* 13. PAYROLL */

CREATE TABLE public.payroll (
    employee_id INTEGER,
    pay_period_id INTEGER,
    pay_type_id INTEGER,
    hours_worked NUMERIC(10,2) NOT NULL,
    gross_pay NUMERIC(10,2) NOT NULL,

    CONSTRAINT pk_payroll
        PRIMARY KEY (
            employee_id,
            pay_period_id,
            pay_type_id
        ),

    CONSTRAINT fk_payroll_employee_id
        FOREIGN KEY (employee_id)
        REFERENCES public.employee (employee_id),

    CONSTRAINT fk_payroll_pay_period_id
        FOREIGN KEY (pay_period_id)
        REFERENCES public.pay_period (pay_period_id),

    CONSTRAINT fk_payroll_pay_type_id
        FOREIGN KEY (pay_type_id)
        REFERENCES public.pay_type (pay_type_id),

    CONSTRAINT ck_payroll_hours_nonnegative
        CHECK (hours_worked >= 0),

    CONSTRAINT ck_payroll_gross_pay_nonnegative
        CHECK (gross_pay >= 0)
);


/* 14. VENDOR PRODUCT */

CREATE TABLE public.vendor_product (
    vendor_id INTEGER,
    product_id INTEGER,
    unit_price NUMERIC(10,2) NOT NULL,

    CONSTRAINT pk_vendor_product
        PRIMARY KEY (
            vendor_id,
            product_id
        ),

    CONSTRAINT fk_vendor_product_vendor_id
        FOREIGN KEY (vendor_id)
        REFERENCES public.vendor (vendor_id),

    CONSTRAINT fk_vendor_product_product_id
        FOREIGN KEY (product_id)
        REFERENCES public.product (product_id),

    CONSTRAINT ck_vendor_product_unit_price_nonnegative
        CHECK (unit_price >= 0)
);


/* 15. STORE INVENTORY */

CREATE TABLE public.store_inventory (
    store_id INTEGER,
    product_id INTEGER,
    qty_on_hand INTEGER NOT NULL,
    reorder_level INTEGER NOT NULL,
    aisle VARCHAR(10),
    shelf VARCHAR(10),

    CONSTRAINT pk_store_inventory
        PRIMARY KEY (
            store_id,
            product_id
        ),

    CONSTRAINT fk_store_inventory_store_id
        FOREIGN KEY (store_id)
        REFERENCES public.store (store_id),

    CONSTRAINT fk_store_inventory_product_id
        FOREIGN KEY (product_id)
        REFERENCES public.product (product_id),

    CONSTRAINT ck_store_inventory_quantity_nonnegative
        CHECK (qty_on_hand >= 0),

    CONSTRAINT ck_store_inventory_reorder_nonnegative
        CHECK (reorder_level >= 0)
);


/* 16. PURCHASE ORDER */

CREATE TABLE public.purchase_order (
    po_number SERIAL,
    vendor_id INTEGER NOT NULL,
    store_id INTEGER NOT NULL,
    received_by INTEGER,
    order_date DATE NOT NULL,
    expected_delivery DATE NOT NULL,
    delivery_date DATE,

    CONSTRAINT pk_purchase_order
        PRIMARY KEY (po_number),

    CONSTRAINT fk_purchase_order_vendor_id
        FOREIGN KEY (vendor_id)
        REFERENCES public.vendor (vendor_id),

    CONSTRAINT fk_purchase_order_store_id
        FOREIGN KEY (store_id)
        REFERENCES public.store (store_id),

    CONSTRAINT fk_purchase_order_received_by
        FOREIGN KEY (received_by)
        REFERENCES public.employee (employee_id),

    CONSTRAINT ck_purchase_order_expected_date
        CHECK (
            expected_delivery >= order_date
        ),

    CONSTRAINT ck_purchase_order_delivered_date
        CHECK (
            delivery_date IS NULL
            OR delivery_date >= order_date
        )
);


/* 17. EXPENSE DETAIL */

CREATE TABLE public.expense_detail (
    expense_no SERIAL,
    payee_id INTEGER NOT NULL,
    store_id INTEGER NOT NULL,
    expense_date DATE NOT NULL,
    expense_type VARCHAR(30) NOT NULL,
    amount NUMERIC(10,2) NOT NULL,
    description VARCHAR(255),

    CONSTRAINT pk_expense_detail
        PRIMARY KEY (expense_no),

    CONSTRAINT fk_expense_detail_payee_id
        FOREIGN KEY (payee_id)
        REFERENCES public.payee_detail (payee_id),

    CONSTRAINT fk_expense_detail_store_id
        FOREIGN KEY (store_id)
        REFERENCES public.store (store_id),

    CONSTRAINT ck_expense_amount_nonnegative
        CHECK (amount >= 0)
);


/* 18. PURCHASE DETAIL */

CREATE TABLE public.purchase_detail (
    po_number INTEGER,
    product_id INTEGER,
    qty_ordered INTEGER NOT NULL,
    unit_cost NUMERIC(10,2) NOT NULL,
    qty_received INTEGER NOT NULL,

    CONSTRAINT pk_purchase_detail
        PRIMARY KEY (
            po_number,
            product_id
        ),

    CONSTRAINT fk_purchase_detail_po_number
        FOREIGN KEY (po_number)
        REFERENCES public.purchase_order (po_number),

    CONSTRAINT fk_purchase_detail_product_id
        FOREIGN KEY (product_id)
        REFERENCES public.product (product_id),

    CONSTRAINT ck_purchase_detail_qty_ordered
        CHECK (qty_ordered > 0),

    CONSTRAINT ck_purchase_detail_qty_received
        CHECK (qty_received >= 0),

    CONSTRAINT ck_purchase_detail_received_le_ordered
        CHECK (qty_received <= qty_ordered),

    CONSTRAINT ck_purchase_detail_unit_cost
        CHECK (unit_cost >= 0)
);


/* 19. CUSTOMER TRANSACTION */

CREATE TABLE public.customer_transaction (
    receipt_no SERIAL,
    employee_id INTEGER NOT NULL,
    store_id INTEGER NOT NULL,
    payment_type_id INTEGER NOT NULL,
    transaction_datetime TIMESTAMP NOT NULL,

    CONSTRAINT pk_customer_transaction
        PRIMARY KEY (receipt_no),

    CONSTRAINT fk_customer_transaction_employee_id
        FOREIGN KEY (employee_id)
        REFERENCES public.employee (employee_id),

    CONSTRAINT fk_customer_transaction_store_id
        FOREIGN KEY (store_id)
        REFERENCES public.store (store_id),

    CONSTRAINT fk_customer_transaction_payment_type_id
        FOREIGN KEY (payment_type_id)
        REFERENCES public.payment_type (payment_type_id)
);


/* 20. CUSTOMER PURCHASE */

CREATE TABLE public.customer_purchase (
    receipt_no INTEGER,
    product_id INTEGER,
    qty_purchased INTEGER NOT NULL,
    unit_price NUMERIC(10,2) NOT NULL,

    CONSTRAINT pk_customer_purchase
        PRIMARY KEY (
            receipt_no,
            product_id
        ),

    CONSTRAINT fk_customer_purchase_receipt_no
        FOREIGN KEY (receipt_no)
        REFERENCES public.customer_transaction (receipt_no),

    CONSTRAINT fk_customer_purchase_product_id
        FOREIGN KEY (product_id)
        REFERENCES public.product (product_id),

    CONSTRAINT ck_customer_purchase_qty_positive
        CHECK (qty_purchased > 0),

    CONSTRAINT ck_customer_purchase_price_nonnegative
        CHECK (unit_price >= 0)
);
