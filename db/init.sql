CREATE TABLE calculations (
    id              UUID NOT NULL,
    beam_length     DOUBLE PRECISION NOT NULL,
    force           DOUBLE PRECISION NOT NULL,
    result_stress   DOUBLE PRECISION,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    version         INT NOT NULL DEFAULT 1,
    is_latest       BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

CREATE TABLE calculations_2026_06 PARTITION OF calculations
    FOR VALUES FROM ('2026-06-01') TO ('2026-07-01');
CREATE TABLE calculations_2026_07 PARTITION OF calculations
    FOR VALUES FROM ('2026-07-01') TO ('2026-08-01');
CREATE TABLE calculations_2026_08 PARTITION OF calculations
    FOR VALUES FROM ('2026-08-01') TO ('2026-09-01');
CREATE TABLE calculations_2026_09 PARTITION OF calculations
    FOR VALUES FROM ('2026-09-01') TO ('2026-10-01');

CREATE TABLE calculation_versions (
    version_id      BIGSERIAL PRIMARY KEY,
    calculation_id  UUID NOT NULL,
    beam_length     DOUBLE PRECISION NOT NULL,
    force           DOUBLE PRECISION NOT NULL,
    result_stress   DOUBLE PRECISION,
    created_at      TIMESTAMPTZ NOT NULL,
    updated_at      TIMESTAMPTZ NOT NULL,
    version         INT NOT NULL,
    archived_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION archive_calculation_version()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.is_latest THEN
        INSERT INTO calculation_versions (
            calculation_id, beam_length, force, result_stress,
            created_at, updated_at, version, archived_at
        ) VALUES (
            OLD.id, OLD.beam_length, OLD.force, OLD.result_stress,
            OLD.created_at, OLD.updated_at, OLD.version, now()
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_archive_calculation
    BEFORE UPDATE ON calculations
    FOR EACH ROW
    EXECUTE FUNCTION archive_calculation_version();
