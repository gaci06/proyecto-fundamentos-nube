CREATE TABLE IF NOT EXISTS bixi_load_runs (
    id uuid PRIMARY KEY,
    source_month date NOT NULL,
    source_files text[] NOT NULL DEFAULT '{}',
    rows_read bigint,
    rows_loaded bigint,
    rows_discarded bigint,
    started_at timestamptz NOT NULL DEFAULT now(),
    finished_at timestamptz,
    status text NOT NULL CHECK (status IN ('running', 'succeeded', 'failed')),
    image_tag text NOT NULL,
    error_message text
);

CREATE INDEX IF NOT EXISTS idx_bixi_load_runs_month
    ON bixi_load_runs (source_month, started_at DESC);

CREATE TABLE IF NOT EXISTS bixi_trips (
    trip_id char(64) PRIMARY KEY,
    source_month date NOT NULL,
    start_station_name text,
    start_district text,
    start_latitude double precision,
    start_longitude double precision,
    end_station_name text,
    end_district text,
    end_latitude double precision,
    end_longitude double precision,
    start_time_ms bigint NOT NULL,
    end_time_ms bigint,
    started_at timestamptz NOT NULL,
    ended_at timestamptz,
    CONSTRAINT bixi_trip_source_month_window
        CHECK (source_month BETWEEN DATE '2025-01-01' AND DATE '2026-06-01')
);

CREATE INDEX IF NOT EXISTS idx_bixi_trips_month
    ON bixi_trips (source_month);
CREATE INDEX IF NOT EXISTS idx_bixi_trips_started_at
    ON bixi_trips (started_at);
CREATE INDEX IF NOT EXISTS idx_bixi_trips_start_station
    ON bixi_trips (start_station_name);
CREATE INDEX IF NOT EXISTS idx_bixi_trips_end_station
    ON bixi_trips (end_station_name);

CREATE OR REPLACE VIEW bixi_completed_trips_clean AS
SELECT *,
       (end_time_ms - start_time_ms) / 1000.0 AS duration_seconds
FROM bixi_trips
WHERE end_time_ms IS NOT NULL
  AND end_time_ms > start_time_ms
  AND end_time_ms - start_time_ms <= 86400000;

CREATE TABLE IF NOT EXISTS bixi_rejected_rows (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    load_run_id uuid NOT NULL REFERENCES bixi_load_runs (id),
    trip_id char(64),
    reason text NOT NULL,
    raw_record jsonb NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_bixi_rejected_rows_run
    ON bixi_rejected_rows (load_run_id);
