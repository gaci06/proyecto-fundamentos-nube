import csv
import gzip
import os
from datetime import date, datetime, timezone
from pathlib import Path
from uuid import uuid4

import psycopg
import pytest

from etl.database import finish_run, start_run
from etl.config import TRIP_COLUMNS
from etl.transform import REJECT_COLUMNS


DATABASE_URL = os.environ.get("TEST_DATABASE_URL")
pytestmark = pytest.mark.skipif(
    not DATABASE_URL,
    reason="TEST_DATABASE_URL no está configurado (PostgreSQL de servicio)",
)


def _write_gzip_csv(path: Path, header: tuple[str, ...], rows: list[tuple]) -> None:
    with gzip.open(path, "wt", encoding="utf-8", newline="") as file:
        writer = csv.writer(file)
        writer.writerow(header)
        writer.writerows(rows)


def test_month_replacement_is_idempotent(tmp_path):
    schema = Path(__file__).parents[1] / "sql" / "schema.sql"
    with psycopg.connect(DATABASE_URL, autocommit=True) as connection:
        schema_name = f"etl_test_{uuid4().hex}"
        connection.execute(f'CREATE SCHEMA "{schema_name}"')
        try:
            connection.execute(f'SET search_path TO "{schema_name}"')
            connection.execute(schema.read_text(encoding="utf-8"), prepare=False)
            month = date(2025, 1, 1)
            trip_id = uuid4().hex.ljust(64, "0")
            trips_path = tmp_path / "trips.csv.gz"
            rejects_path = tmp_path / "rejects.csv.gz"
            started_at = datetime(2025, 1, 15, 12, tzinfo=timezone.utc)
            start_time_ms = int(started_at.timestamp() * 1000)
            _write_gzip_csv(
                trips_path,
                TRIP_COLUMNS,
                [
                    (
                        trip_id,
                        month.isoformat(),
                        "Station",
                        "Ville-Marie",
                        45.5,
                        -73.5,
                        "Destination",
                        "Ville-Marie",
                        45.6,
                        -73.6,
                        start_time_ms,
                        start_time_ms + 600_000,
                        started_at.isoformat(),
                        datetime.fromtimestamp(
                            (start_time_ms + 600_000) / 1000, timezone.utc
                        ).isoformat(),
                    )
                ],
            )
            _write_gzip_csv(rejects_path, REJECT_COLUMNS, [])

            for _ in range(2):
                run_id = start_run(connection, month)
                finish_run(
                    connection,
                    run_id,
                    month,
                    ["test-fixture"],
                    1,
                    1,
                    0,
                    trips_path,
                    rejects_path,
                )

            count = connection.execute(
                "SELECT count(*) FROM bixi_trips WHERE source_month = %s",
                (month,),
            ).fetchone()[0]
            assert count == 1
        finally:
            connection.execute(f'DROP SCHEMA "{schema_name}" CASCADE')
