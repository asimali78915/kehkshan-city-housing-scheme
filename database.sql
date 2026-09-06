-- ============================================================================
-- KEHKASHAN CITY HOUSING SCHEME — DATABASE SCHEMA
-- Adil Developer (Pvt.) Ltd. | Bucheki Road, District Nankana Sahib
-- PostgreSQL 14+
--
-- This file contains ONLY the database structure (tables, constraints,
-- indexes, views). It is deliberately kept separate from the application
-- code (server.js) and the frontend (public/*.html).
--
-- Reference data (blocks, plot types, plots, facilities, land-use stats,
-- the default admin user) is inserted by db/seed.js, NOT here, so it can be
-- generated programmatically from the official LOP table and re-run safely.
--
-- Run manually with:  psql "$DATABASE_URL" -f database.sql
-- (server.js also runs this automatically on first boot — see README.md)
-- ============================================================================

-- ---------------------------------------------------------------------------
-- USERS & ROLES (Admin Portal)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
    id              SERIAL PRIMARY KEY,
    username        VARCHAR(50) UNIQUE NOT NULL,
    password_hash   TEXT NOT NULL,
    full_name       VARCHAR(150),
    role            VARCHAR(20) NOT NULL DEFAULT 'admin'
                        CHECK (role IN ('super_admin','admin','viewer')),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- BLOCKS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS blocks (
    id              SERIAL PRIMARY KEY,
    name            VARCHAR(10) UNIQUE NOT NULL,      -- 'A', 'B', 'C'
    description     TEXT
);

-- ---------------------------------------------------------------------------
-- PLOT TYPES (official LOP dimensions — residential + commercial)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS plot_types (
    id              SERIAL PRIMARY KEY,
    code            VARCHAR(30) UNIQUE NOT NULL,       -- e.g. 'RES_12MARLA', 'COM_CAT1_A'
    category        VARCHAR(20) NOT NULL CHECK (category IN ('RESIDENTIAL','COMMERCIAL')),
    label           VARCHAR(60) NOT NULL,              -- '12 Marla', 'Commercial 20x95'
    width_ft        NUMERIC(8,2) NOT NULL,
    length_ft       NUMERIC(8,2) NOT NULL,
    area_sqft       NUMERIC(10,2) NOT NULL,
    area_marla      NUMERIC(8,3),
    area_kanal      NUMERIC(8,3)
);

-- ---------------------------------------------------------------------------
-- FACILITIES (parks, mosque, graveyard, society office, solid waste, etc.)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS facilities (
    id              SERIAL PRIMARY KEY,
    facility_type   VARCHAR(40) NOT NULL,   -- PARK, MOSQUE, SCHOOL_PUBLIC_BUILDING,
                                             -- GRAVEYARD, SOCIETY_OFFICE, SOLID_WASTE,
                                             -- SPONSOR_PUBLIC_BUILDING, OPEN_SPACE
    name            VARCHAR(120) NOT NULL,
    block_id        INTEGER REFERENCES blocks(id),
    area_kanal      NUMERIC(8,3),
    area_marla      NUMERIC(8,3),
    map_reference   VARCHAR(120),
    notes           TEXT
);

-- ---------------------------------------------------------------------------
-- PROJECT-LEVEL LAND-USE STATISTICS (official LOP land-use table, verbatim)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS land_use_stats (
    id              SERIAL PRIMARY KEY,
    category        VARCHAR(60) UNIQUE NOT NULL,
    area_kanal      NUMERIC(8,3) NOT NULL,
    area_marla      NUMERIC(8,3) NOT NULL,
    display_order   INTEGER DEFAULT 0
);

-- ---------------------------------------------------------------------------
-- CUSTOMERS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS customers (
    id              SERIAL PRIMARY KEY,
    name            VARCHAR(150) NOT NULL,
    father_name     VARCHAR(150),
    cnic            VARCHAR(20),
    mobile          VARCHAR(20),
    alt_mobile      VARCHAR(20),
    address         TEXT,
    email           VARCHAR(150),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- PLOTS  (single table for both residential and commercial + special areas)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS plots (
    id                  SERIAL PRIMARY KEY,
    plot_number         VARCHAR(30) NOT NULL,       -- e.g. 'A-6M-014', 'C/1', 'C/34'
    block_id            INTEGER NOT NULL REFERENCES blocks(id),
    plot_type_id        INTEGER REFERENCES plot_types(id),
    is_commercial       BOOLEAN NOT NULL DEFAULT FALSE,

    -- classification per spec section 4 (never treat these as ordinary saleable plots)
    plot_class          VARCHAR(30) NOT NULL DEFAULT 'SALEABLE'
                            CHECK (plot_class IN (
                                'SALEABLE','SOCIETY_OFFICE','SPONSOR_SPECIAL',
                                'PUBLIC_BUILDING','OTHER_RESERVED'
                            )),

    width_ft            NUMERIC(8,2),
    length_ft           NUMERIC(8,2),
    area_sqft           NUMERIC(10,2),
    area_marla          NUMERIC(8,3),
    area_kanal          NUMERIC(8,3),

    map_reference        VARCHAR(120),
    polygon_geojson       JSONB,          -- optional per-plot polygon, filled in later by admin
    latitude              NUMERIC(10,7),  -- optional point reference on the LOP overlay
    longitude             NUMERIC(10,7),

    status               VARCHAR(30) NOT NULL DEFAULT 'AVAILABLE'
                            CHECK (status IN (
                                'AVAILABLE','RESERVED','SOLD','TRANSFERRED','BLOCKED',
                                'SOCIETY_PROPERTY','SPONSOR_PROPERTY','PUBLIC_PROPERTY',
                                'PENDING_CONFIRMATION'
                            )),
    measurement_status   VARCHAR(30) NOT NULL DEFAULT 'CONFIRMED'
                            CHECK (measurement_status IN ('CONFIRMED','PENDING_CONFIRMATION')),
    plot_number_status   VARCHAR(30) NOT NULL DEFAULT 'CONFIRMED'
                            CHECK (plot_number_status IN ('CONFIRMED','PENDING_ADMIN_NUMBERING')),

    customer_id          INTEGER REFERENCES customers(id),
    current_sale_id      INTEGER,   -- FK added after sales table exists (see below)

    notes                TEXT,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now(),

    UNIQUE(block_id, plot_number)
);

-- ---------------------------------------------------------------------------
-- SALES / ALLOTMENTS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS sales (
    id                      SERIAL PRIMARY KEY,
    plot_id                 INTEGER NOT NULL REFERENCES plots(id),
    customer_id             INTEGER NOT NULL REFERENCES customers(id),
    sale_price              NUMERIC(14,2) NOT NULL DEFAULT 0,
    development_charges     NUMERIC(14,2) NOT NULL DEFAULT 0,
    total_payable           NUMERIC(14,2) GENERATED ALWAYS AS (sale_price + development_charges) STORED,
    agreement_number        VARCHAR(60),
    agreement_date          DATE,
    status                  VARCHAR(20) NOT NULL DEFAULT 'ACTIVE'
                                CHECK (status IN ('ACTIVE','CANCELLED','COMPLETED')),
    remarks                 TEXT,
    created_by              INTEGER REFERENCES users(id),
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'fk_plots_current_sale'
    ) THEN
        ALTER TABLE plots
            ADD CONSTRAINT fk_plots_current_sale
            FOREIGN KEY (current_sale_id) REFERENCES sales(id);
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- PAYMENTS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS payments (
    id                  SERIAL PRIMARY KEY,
    sale_id             INTEGER NOT NULL REFERENCES sales(id),
    amount              NUMERIC(14,2) NOT NULL,
    payment_date        DATE NOT NULL DEFAULT CURRENT_DATE,
    method              VARCHAR(30) DEFAULT 'CASH' CHECK (method IN ('CASH','BANK_TRANSFER','CHEQUE','ONLINE','OTHER')),
    receipt_number      VARCHAR(60),
    notes               TEXT,
    created_by          INTEGER REFERENCES users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- TRANSFERS (ownership changes)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS transfers (
    id                  SERIAL PRIMARY KEY,
    plot_id             INTEGER NOT NULL REFERENCES plots(id),
    from_customer_id    INTEGER REFERENCES customers(id),
    to_customer_id      INTEGER NOT NULL REFERENCES customers(id),
    transfer_date       DATE NOT NULL DEFAULT CURRENT_DATE,
    transfer_fee        NUMERIC(14,2) DEFAULT 0,
    notes               TEXT,
    created_by          INTEGER REFERENCES users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- DOCUMENTS (attachments against customers / sales / plots)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS documents (
    id                  SERIAL PRIMARY KEY,
    entity_type         VARCHAR(20) NOT NULL CHECK (entity_type IN ('CUSTOMER','SALE','PLOT')),
    entity_id           INTEGER NOT NULL,
    file_name           VARCHAR(255) NOT NULL,
    file_url            TEXT NOT NULL,
    uploaded_by         INTEGER REFERENCES users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- VERIFICATION TOKENS / QR CODES
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS verification_tokens (
    id                  SERIAL PRIMARY KEY,
    plot_id             INTEGER NOT NULL REFERENCES plots(id),
    token               VARCHAR(64) UNIQUE NOT NULL,
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- AUDIT LOG (every admin change is recorded)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS audit_logs (
    id                  SERIAL PRIMARY KEY,
    user_id             INTEGER REFERENCES users(id),
    action              VARCHAR(30) NOT NULL,      -- CREATE, UPDATE, DELETE, LOGIN, STATUS_CHANGE
    entity              VARCHAR(40) NOT NULL,      -- 'plot', 'customer', 'sale', 'payment', ...
    entity_id           INTEGER,
    old_value           JSONB,
    new_value           JSONB,
    ip_address          VARCHAR(60),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- INDEXES
-- ---------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_plots_block ON plots(block_id);
CREATE INDEX IF NOT EXISTS idx_plots_status ON plots(status);
CREATE INDEX IF NOT EXISTS idx_plots_number ON plots(plot_number);
CREATE INDEX IF NOT EXISTS idx_sales_plot ON sales(plot_id);
CREATE INDEX IF NOT EXISTS idx_sales_customer ON sales(customer_id);
CREATE INDEX IF NOT EXISTS idx_payments_sale ON payments(sale_id);
CREATE INDEX IF NOT EXISTS idx_customers_cnic ON customers(cnic);
CREATE INDEX IF NOT EXISTS idx_customers_mobile ON customers(mobile);
CREATE INDEX IF NOT EXISTS idx_verification_token ON verification_tokens(token);
CREATE INDEX IF NOT EXISTS idx_audit_entity ON audit_logs(entity, entity_id);

-- ---------------------------------------------------------------------------
-- VIEWS — used by dashboard & reports for fast aggregate reads
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_dashboard_counts AS
SELECT
    (SELECT COUNT(*) FROM plots WHERE is_commercial = FALSE) AS total_residential,
    (SELECT COUNT(*) FROM plots p JOIN blocks b ON b.id=p.block_id WHERE b.name='A' AND p.is_commercial=FALSE) AS residential_a,
    (SELECT COUNT(*) FROM plots p JOIN blocks b ON b.id=p.block_id WHERE b.name='B' AND p.is_commercial=FALSE) AS residential_b,
    (SELECT COUNT(*) FROM plots p JOIN blocks b ON b.id=p.block_id WHERE b.name='C' AND p.is_commercial=FALSE) AS residential_c,
    (SELECT COUNT(*) FROM plots WHERE is_commercial = TRUE) AS total_commercial,
    (SELECT COUNT(*) FROM plots WHERE status='AVAILABLE') AS available,
    (SELECT COUNT(*) FROM plots WHERE status='SOLD') AS sold,
    (SELECT COUNT(*) FROM plots WHERE status='RESERVED') AS reserved,
    (SELECT COUNT(*) FROM plots WHERE status='TRANSFERRED') AS transferred,
    (SELECT COUNT(*) FROM plots WHERE status IN ('SOCIETY_PROPERTY','SPONSOR_PROPERTY','PUBLIC_PROPERTY')) AS society_properties,
    (SELECT COUNT(*) FROM customers) AS total_customers,
    (SELECT COALESCE(SUM(total_payable),0) FROM sales WHERE status='ACTIVE') AS total_sale_value,
    (SELECT COALESCE(SUM(p.amount),0) FROM payments p JOIN sales s ON s.id=p.sale_id WHERE s.status='ACTIVE') AS total_received;

CREATE OR REPLACE VIEW v_sale_outstanding AS
SELECT
    s.id AS sale_id,
    s.plot_id,
    s.customer_id,
    s.total_payable,
    COALESCE(SUM(p.amount),0) AS amount_paid,
    (s.total_payable - COALESCE(SUM(p.amount),0)) AS outstanding
FROM sales s
LEFT JOIN payments p ON p.sale_id = s.id
GROUP BY s.id;
