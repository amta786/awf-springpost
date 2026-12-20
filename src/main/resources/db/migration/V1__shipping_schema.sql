-- =====================================================================
-- V1: PIN-code based shipping & delivery module (additive only)
-- Legacy tables (users, products, orders, payments) are managed by the
-- existing JPA/Drizzle setup and use TEXT ids. To stay safe on fresh
-- databases (where Flyway runs before Hibernate creates those tables),
-- references to them are plain TEXT columns validated in the service
-- layer, not foreign keys. All new tables use UUID keys + FKs.
-- Money: NUMERIC(12,2). Soft delete: deleted_at where noted.
-- =====================================================================

CREATE TABLE shipping_zones (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code        VARCHAR(40)  NOT NULL UNIQUE,         -- LOCAL, REGIONAL, NATIONAL, NORTHEAST, JK_LADAKH ...
    name        VARCHAR(120) NOT NULL,
    zone_type   VARCHAR(20)  NOT NULL CHECK (zone_type IN ('LOCAL','REGIONAL','METRO','NATIONAL','SPECIAL')),
    description TEXT,
    active      BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    deleted_at  TIMESTAMPTZ
);

CREATE TABLE shipping_pincodes (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    pincode          CHAR(6)      NOT NULL UNIQUE CHECK (pincode ~ '^[1-9][0-9]{5}$'),
    city             VARCHAR(120),
    district         VARCHAR(120),
    state            VARCHAR(80)  NOT NULL,
    region           VARCHAR(40),                      -- North / South / East / West / Central / North-East
    zone_id          UUID REFERENCES shipping_zones(id),
    is_metro         BOOLEAN      NOT NULL DEFAULT FALSE,
    is_remote        BOOLEAN      NOT NULL DEFAULT FALSE,
    active           BOOLEAN      NOT NULL DEFAULT TRUE,
    disruption_until TIMESTAMPTZ,                      -- temporary service disruption window
    disruption_note  TEXT,
    created_at       TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ  NOT NULL DEFAULT now(),
    deleted_at       TIMESTAMPTZ
);
CREATE INDEX idx_shipping_pincodes_state ON shipping_pincodes(state) WHERE deleted_at IS NULL;
CREATE INDEX idx_shipping_pincodes_zone  ON shipping_pincodes(zone_id);

CREATE TABLE shipping_methods (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code        VARCHAR(30)  NOT NULL UNIQUE,
    name        VARCHAR(80)  NOT NULL,
    description TEXT,
    min_days    INT          NOT NULL DEFAULT 0 CHECK (min_days >= 0),
    max_days    INT          NOT NULL DEFAULT 0 CHECK (max_days >= min_days),
    sort_order  INT          NOT NULL DEFAULT 0,
    active      BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    deleted_at  TIMESTAMPTZ
);

CREATE TABLE courier_partners (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code                  VARCHAR(30)  NOT NULL UNIQUE,   -- SHIPROCKET, DELHIVERY, BLUEDART, ECOMEXPRESS
    name                  VARCHAR(80)  NOT NULL,
    enabled               BOOLEAN      NOT NULL DEFAULT FALSE,
    api_enabled           BOOLEAN      NOT NULL DEFAULT FALSE,  -- use live API for rates/serviceability
    priority              INT          NOT NULL DEFAULT 100,
    volumetric_divisor    INT          NOT NULL DEFAULT 5000 CHECK (volumetric_divisor > 0),
    api_base_url          VARCHAR(255),
    credentials_encrypted TEXT,                              -- AES-GCM ciphertext; never returned by APIs
    config                JSONB        NOT NULL DEFAULT '{}'::jsonb,
    created_at            TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at            TIMESTAMPTZ  NOT NULL DEFAULT now(),
    deleted_at            TIMESTAMPTZ
);

CREATE TABLE courier_serviceability (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    courier_id        UUID    NOT NULL REFERENCES courier_partners(id),
    pincode           CHAR(6) NOT NULL CHECK (pincode ~ '^[1-9][0-9]{5}$'),
    delivery_prepaid  BOOLEAN NOT NULL DEFAULT TRUE,
    delivery_cod      BOOLEAN NOT NULL DEFAULT FALSE,
    reverse_pickup    BOOLEAN NOT NULL DEFAULT FALSE,
    pickup            BOOLEAN NOT NULL DEFAULT FALSE,
    est_days_min      INT,
    est_days_max      INT,
    source            VARCHAR(20) NOT NULL DEFAULT 'IMPORT' CHECK (source IN ('API','IMPORT','MANUAL')),
    active            BOOLEAN NOT NULL DEFAULT TRUE,
    disruption_until  TIMESTAMPTZ,
    last_verified_at  TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (courier_id, pincode)
);
CREATE INDEX idx_courier_serviceability_pin ON courier_serviceability(pincode) WHERE active;

CREATE TABLE shipping_rates (
    id                     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    scope_type             VARCHAR(10) NOT NULL CHECK (scope_type IN ('PINCODE','STATE','ZONE','DEFAULT')),
    pincode                CHAR(6),
    state                  VARCHAR(80),
    zone_id                UUID REFERENCES shipping_zones(id),
    method_id              UUID NOT NULL REFERENCES shipping_methods(id),
    courier_id             UUID REFERENCES courier_partners(id),   -- NULL = any / configured fallback card
    min_shipping_charge    NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (min_shipping_charge >= 0),
    cod_fixed_charge       NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (cod_fixed_charge >= 0),
    cod_percent            NUMERIC(6,3)  NOT NULL DEFAULT 0 CHECK (cod_percent >= 0),
    fuel_surcharge_percent NUMERIC(6,3)  NOT NULL DEFAULT 0 CHECK (fuel_surcharge_percent >= 0),
    remote_area_surcharge  NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (remote_area_surcharge >= 0),
    handling_fee           NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (handling_fee >= 0),
    reverse_pickup_charge  NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (reverse_pickup_charge >= 0),
    gst_percent            NUMERIC(5,2)  NOT NULL DEFAULT 0 CHECK (gst_percent >= 0),
    gst_mode               VARCHAR(10)   NOT NULL DEFAULT 'EXCLUSIVE' CHECK (gst_mode IN ('EXCLUSIVE','INCLUSIVE','NONE')),
    volumetric_divisor     INT CHECK (volumetric_divisor IS NULL OR volumetric_divisor > 0), -- overrides courier's
    rounding_step_kg       NUMERIC(6,3)  NOT NULL DEFAULT 0.5 CHECK (rounding_step_kg > 0),
    min_chargeable_kg      NUMERIC(6,3)  NOT NULL DEFAULT 0.5 CHECK (min_chargeable_kg >= 0),
    effective_from         TIMESTAMPTZ   NOT NULL DEFAULT now(),
    effective_to           TIMESTAMPTZ,
    active                 BOOLEAN       NOT NULL DEFAULT TRUE,
    created_by             VARCHAR(120),
    created_at             TIMESTAMPTZ   NOT NULL DEFAULT now(),
    updated_at             TIMESTAMPTZ   NOT NULL DEFAULT now(),
    deleted_at             TIMESTAMPTZ,
    CHECK (effective_to IS NULL OR effective_to > effective_from),
    CHECK ((scope_type = 'PINCODE' AND pincode IS NOT NULL)
        OR (scope_type = 'STATE'   AND state   IS NOT NULL)
        OR (scope_type = 'ZONE'    AND zone_id IS NOT NULL)
        OR (scope_type = 'DEFAULT'))
);
CREATE INDEX idx_shipping_rates_lookup ON shipping_rates(scope_type, method_id, active, effective_from);
CREATE INDEX idx_shipping_rates_pin    ON shipping_rates(pincode) WHERE pincode IS NOT NULL;
CREATE INDEX idx_shipping_rates_state  ON shipping_rates(state)   WHERE state IS NOT NULL;
CREATE INDEX idx_shipping_rates_zone   ON shipping_rates(zone_id) WHERE zone_id IS NOT NULL;

-- Weight slabs. Slab covers (from_kg, to_kg]; to_kg NULL = open-ended and may
-- carry an "additional step" charge: charge + ceil((w - from_kg)/step) * step_charge
CREATE TABLE shipping_weight_slabs (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    rate_id             UUID NOT NULL REFERENCES shipping_rates(id) ON DELETE CASCADE,
    from_kg             NUMERIC(8,3) NOT NULL CHECK (from_kg >= 0),
    to_kg               NUMERIC(8,3),
    charge              NUMERIC(12,2) NOT NULL CHECK (charge >= 0),
    additional_step_kg  NUMERIC(8,3),
    additional_step_charge NUMERIC(12,2),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (to_kg IS NULL OR to_kg > from_kg),
    CHECK ((additional_step_kg IS NULL) = (additional_step_charge IS NULL))
);
CREATE INDEX idx_weight_slabs_rate ON shipping_weight_slabs(rate_id, from_kg);

CREATE TABLE warehouses (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code            VARCHAR(40)  NOT NULL UNIQUE,
    name            VARCHAR(160) NOT NULL,
    seller_id       TEXT,                               -- matches products.seller_id (no FK, see header)
    pincode         CHAR(6)      NOT NULL CHECK (pincode ~ '^[1-9][0-9]{5}$'),
    address_line1   VARCHAR(255) NOT NULL,
    address_line2   VARCHAR(255),
    city            VARCHAR(120) NOT NULL,
    state           VARCHAR(80)  NOT NULL,
    country         VARCHAR(2)   NOT NULL DEFAULT 'IN',
    contact_name    VARCHAR(120),
    contact_phone   VARCHAR(20),
    contact_email   VARCHAR(160),
    is_default      BOOLEAN      NOT NULL DEFAULT FALSE,
    shipping_config JSONB        NOT NULL DEFAULT '{}'::jsonb,   -- e.g. {"handlingHours":24,"sellerManagedShipping":false}
    active          BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT now(),
    deleted_at      TIMESTAMPTZ
);
CREATE INDEX idx_warehouses_seller ON warehouses(seller_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX uq_warehouses_one_default ON warehouses(is_default) WHERE is_default AND deleted_at IS NULL;

CREATE TABLE warehouse_inventory (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    warehouse_id  UUID NOT NULL REFERENCES warehouses(id),
    product_id    TEXT NOT NULL,                        -- products.id (no FK, see header)
    sku           TEXT,
    quantity      INT  NOT NULL DEFAULT 0 CHECK (quantity >= 0),
    reserved      INT  NOT NULL DEFAULT 0 CHECK (reserved >= 0 AND reserved <= quantity),
    -- structured shipping attributes (products only carry a free-text JSON blob today)
    weight_kg     NUMERIC(8,3) CHECK (weight_kg IS NULL OR weight_kg > 0),
    length_cm     NUMERIC(8,2) CHECK (length_cm IS NULL OR length_cm > 0),
    width_cm      NUMERIC(8,2) CHECK (width_cm  IS NULL OR width_cm  > 0),
    height_cm     NUMERIC(8,2) CHECK (height_cm IS NULL OR height_cm > 0),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (warehouse_id, product_id)
);
CREATE INDEX idx_warehouse_inventory_product ON warehouse_inventory(product_id);

CREATE TABLE shipping_rules (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name                VARCHAR(160) NOT NULL,
    rule_type           VARCHAR(30)  NOT NULL CHECK (rule_type IN
                         ('CART_VALUE','PRODUCT','CATEGORY','PINCODE','ZONE','PROMOTION','MEMBERSHIP')),
    threshold_amount    NUMERIC(12,2) CHECK (threshold_amount IS NULL OR threshold_amount >= 0),
    threshold_basis     VARCHAR(20) NOT NULL DEFAULT 'AFTER_DISCOUNT' CHECK (threshold_basis IN ('BEFORE_DISCOUNT','AFTER_DISCOUNT')),
    prepaid_only        BOOLEAN NOT NULL DEFAULT FALSE,
    waive_cod_charge    BOOLEAN NOT NULL DEFAULT FALSE,
    product_ids         TEXT[]  NOT NULL DEFAULT '{}',
    categories          TEXT[]  NOT NULL DEFAULT '{}',
    pincodes            TEXT[]  NOT NULL DEFAULT '{}',
    zone_codes          TEXT[]  NOT NULL DEFAULT '{}',
    promo_code          VARCHAR(60),
    membership_tier     VARCHAR(60),
    priority            INT     NOT NULL DEFAULT 100,
    valid_from          TIMESTAMPTZ,
    valid_to            TIMESTAMPTZ,
    active              BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at          TIMESTAMPTZ
);

-- Immutable snapshot of every quote/calculation. order_id is set when an order
-- is created so historical orders are unaffected by later rate changes.
CREATE TABLE shipping_calculations (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id           TEXT,
    input_hash         VARCHAR(64) NOT NULL,
    pickup_pincode     CHAR(6)     NOT NULL,
    delivery_pincode   CHAR(6)     NOT NULL,
    warehouse_id       UUID REFERENCES warehouses(id),
    courier_id         UUID REFERENCES courier_partners(id),
    method_id          UUID REFERENCES shipping_methods(id),
    rate_id            UUID REFERENCES shipping_rates(id),
    payment_method     VARCHAR(10) NOT NULL CHECK (payment_method IN ('PREPAID','COD')),
    order_subtotal     NUMERIC(12,2) NOT NULL,
    actual_weight_kg   NUMERIC(10,3) NOT NULL,
    volumetric_weight_kg NUMERIC(10,3) NOT NULL,
    chargeable_weight_kg NUMERIC(10,3) NOT NULL,
    total_shipping     NUMERIC(12,2) NOT NULL,
    price_source       VARCHAR(20) NOT NULL CHECK (price_source IN ('COURIER_API','CONFIGURED','FALLBACK')),
    estimated          BOOLEAN NOT NULL DEFAULT FALSE,
    breakdown          JSONB NOT NULL,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_shipping_calc_order ON shipping_calculations(order_id) WHERE order_id IS NOT NULL;
CREATE INDEX idx_shipping_calc_hash  ON shipping_calculations(input_hash, created_at DESC);

CREATE TABLE shipments (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id            TEXT NOT NULL,
    idempotency_key     VARCHAR(100) NOT NULL UNIQUE,       -- prevents duplicate shipments on retries
    warehouse_id        UUID NOT NULL REFERENCES warehouses(id),
    courier_id          UUID REFERENCES courier_partners(id),
    method_id           UUID REFERENCES shipping_methods(id),
    calculation_id      UUID REFERENCES shipping_calculations(id),
    courier_shipment_id VARCHAR(100),
    awb                 VARCHAR(60),
    status              VARCHAR(30) NOT NULL DEFAULT 'PENDING' CHECK (status IN
                         ('PENDING','CREATING','CREATED','PICKUP_SCHEDULED','PICKED_UP','IN_TRANSIT','OUT_FOR_DELIVERY',
                          'DELIVERED','FAILED_DELIVERY','NDR','RTO_INITIATED','RTO_DELIVERED','CANCELLED','CREATION_FAILED')),
    payment_method      VARCHAR(10) NOT NULL CHECK (payment_method IN ('PREPAID','COD')),
    cod_amount          NUMERIC(12,2) NOT NULL DEFAULT 0,
    shipping_charge     NUMERIC(12,2) NOT NULL DEFAULT 0,
    weight_kg           NUMERIC(10,3),
    label_url           TEXT,
    tracking_url        TEXT,
    pickup_scheduled_at TIMESTAMPTZ,
    delivered_at        TIMESTAMPTZ,
    cancelled_at        TIMESTAMPTZ,
    ndr_count           INT NOT NULL DEFAULT 0,
    courier_response    JSONB,
    last_error          TEXT,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at          TIMESTAMPTZ
);
CREATE INDEX idx_shipments_order  ON shipments(order_id);
CREATE INDEX idx_shipments_status ON shipments(status) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX uq_shipments_courier_awb ON shipments(courier_id, awb) WHERE awb IS NOT NULL;

CREATE TABLE shipment_tracking_events (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shipment_id       UUID NOT NULL REFERENCES shipments(id) ON DELETE CASCADE,
    external_event_id VARCHAR(120),                 -- dedupes replayed webhooks
    status            VARCHAR(40) NOT NULL,
    description       TEXT,
    location          VARCHAR(200),
    event_time        TIMESTAMPTZ NOT NULL,
    raw_payload       JSONB,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_tracking_shipment ON shipment_tracking_events(shipment_id, event_time DESC);
CREATE UNIQUE INDEX uq_tracking_external ON shipment_tracking_events(shipment_id, external_event_id) WHERE external_event_id IS NOT NULL;

CREATE TABLE reverse_pickups (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shipment_id        UUID NOT NULL REFERENCES shipments(id),
    idempotency_key    VARCHAR(100) NOT NULL UNIQUE,
    reason             TEXT NOT NULL,
    status             VARCHAR(20) NOT NULL DEFAULT 'REQUESTED' CHECK (status IN
                        ('REQUESTED','SCHEDULED','PICKED_UP','IN_TRANSIT','DELIVERED','CANCELLED','FAILED')),
    courier_reference  VARCHAR(100),
    awb                VARCHAR(60),
    pickup_address     JSONB NOT NULL,
    charge             NUMERIC(12,2) NOT NULL DEFAULT 0,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE shipping_rate_history (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    rate_id     UUID NOT NULL,
    action      VARCHAR(10) NOT NULL CHECK (action IN ('CREATE','UPDATE','DELETE')),
    old_value   JSONB,
    new_value   JSONB,
    changed_by  VARCHAR(120) NOT NULL,
    changed_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_rate_history_rate ON shipping_rate_history(rate_id, changed_at DESC);

-- Audit log for ALL admin shipping configuration changes (zones, pincodes,
-- couriers, warehouses, rules, imports). Rates additionally have rate_history.
CREATE TABLE shipping_audit_log (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entity_type VARCHAR(40) NOT NULL,
    entity_id   TEXT,
    action      VARCHAR(20) NOT NULL,
    old_value   JSONB,
    new_value   JSONB,
    actor       VARCHAR(120) NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_shipping_audit_entity ON shipping_audit_log(entity_type, created_at DESC);
