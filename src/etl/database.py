"""Carga transaccional e idempotente en PostgreSQL."""

import csv
import gzip
import json
import os
import uuid
from contextlib import contextmanager
from datetime import date, datetime
from pathlib import Path
from typing import Iterator

import psycopg
from psycopg.types.json import Jsonb

from etl.config import TRIP_COLUMNS
from etl.transform import REJECT_COLUMNS

TRIP_INSERT = """
INSERT INTO bixi_trips (
    trip_id, source_month, start_station_name, start_district, start_latitude,
    start_longitude, end_station_name, end_district, end_latitude, end_longitude,
    start_time_ms, end_time_ms, started_at, ended_at
) VALUES (
    %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s
)
"""
REJECT_INSERT = """
INSERT INTO bixi_rejected_rows (load_run_id, trip_id, reason, raw_record)
VALUES (%s, %s, %s, %s)
"""


def connect() -> psycopg.Connection:
    """Conecta usando PG* del entorno y exige TLS por defecto."""
    return psycopg.connect(
        host=os.environ["PGHOST"],
        port=os.environ.get("PGPORT", "5432"),
        dbname=os.environ["PGDATABASE"],
        user=os.environ["PGUSER"],
        password=os.environ["PGPASSWORD"],
        sslmode=os.environ.get("PGSSLMODE", "require"),
        autocommit=True,
    )


def start_run(connection: psycopg.Connection, month: date) -> uuid.UUID:
    run_id = uuid.uuid4()
    with connection.cursor() as cursor:
        cursor.execute(
            """
            INSERT INTO bixi_load_runs (id, source_month, status, image_tag, source_files)
            VALUES (%s, %s, 'running', %s, %s)
            """,
            (
                run_id,
                month,
                os.environ.get("IMAGE_TAG", "local"),
                [],
            ),
        )
    return run_id


def fail_run(connection: psycopg.Connection, run_id: uuid.UUID, error: str) -> None:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            UPDATE bixi_load_runs
            SET status = 'failed', finished_at = now(), error_message = %s
            WHERE id = %s
            """,
            (error[:2000], run_id),
        )


def finish_run(
    connection: psycopg.Connection,
    run_id: uuid.UUID,
    month: date,
    source_files: list[str],
    rows_read: int,
    rows_loaded: int,
    rows_discarded: int,
    trips_path: Path,
    rejects_path: Path,
) -> None:
    """Reemplaza el mes y registra los resultados dentro de una transacción."""
    if rows_read != rows_loaded + rows_discarded:
        raise ValueError(
            f"El cuadre no coincide: {rows_read} leídas, {rows_loaded} cargadas y "
            f"{rows_discarded} descartadas"
        )

    with connection.transaction():
        with connection.cursor() as cursor:
            cursor.execute(
                "DELETE FROM bixi_trips WHERE source_month = %s",
                (month,),
            )
            with gzip_csv_rows(trips_path, TRIP_COLUMNS) as rows:
                _insert_trips(cursor, rows)

            with gzip_csv_rows(rejects_path, REJECT_COLUMNS) as rows:
                _insert_rejects(cursor, run_id, rows)

            cursor.execute(
                "SELECT count(*) FROM bixi_trips WHERE source_month = %s",
                (month,),
            )
            actual_loaded = cursor.fetchone()[0]
            if actual_loaded != rows_loaded:
                raise ValueError(
                    f"Conteo destino inesperado para {month:%Y-%m}: "
                    f"{actual_loaded} != {rows_loaded}"
                )
            cursor.execute(
                """
                UPDATE bixi_load_runs
                SET status = 'succeeded', finished_at = now(), source_files = %s,
                    rows_read = %s, rows_loaded = %s, rows_discarded = %s
                WHERE id = %s
                """,
                (source_files, rows_read, rows_loaded, rows_discarded, run_id),
            )


@contextmanager
def gzip_csv_rows(
    path: Path, expected_header: tuple[str, ...]
) -> Iterator[list[str]]:
    """Abre un CSV gzip y valida su cabecera antes de ceder el iterador."""
    with gzip.open(path, "rt", encoding="utf-8", newline="") as source:
        reader = csv.reader(source)
        header = tuple(next(reader, ()))
        if header != expected_header:
            raise ValueError(f"Cabecera inesperada en {path.name}: {header!r}")
        yield reader


def _insert_trips(cursor: psycopg.Cursor, rows) -> None:
    batch = []
    for row in rows:
        batch.append(
            (
                row[0],
                date.fromisoformat(row[1]),
                _none(row[2]),
                _none(row[3]),
                _float(row[4]),
                _float(row[5]),
                _none(row[6]),
                _none(row[7]),
                _float(row[8]),
                _float(row[9]),
                int(row[10]),
                int(row[11]) if row[11] else None,
                datetime.fromisoformat(row[12]),
                datetime.fromisoformat(row[13]) if row[13] else None,
            )
        )
        if len(batch) == 2000:
            cursor.executemany(TRIP_INSERT, batch)
            batch.clear()
    if batch:
        cursor.executemany(TRIP_INSERT, batch)


def _insert_rejects(cursor: psycopg.Cursor, run_id: uuid.UUID, rows) -> None:
    batch = []
    for row in rows:
        batch.append(
            (
                run_id,
                row[0] or None,
                row[1],
                Jsonb(json.loads(row[2])),
            )
        )
        if len(batch) == 2000:
            cursor.executemany(REJECT_INSERT, batch)
            batch.clear()
    if batch:
        cursor.executemany(REJECT_INSERT, batch)


def _none(value: str) -> str | None:
    return value if value != "" else None


def _float(value: str) -> float | None:
    return float(value) if value != "" else None
