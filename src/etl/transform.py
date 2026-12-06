"""Conversión tipada y control de filas descartadas, sin cargar el mes en memoria."""

import csv
import gzip
import hashlib
import json
import math
import sqlite3
from datetime import date, datetime, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

from etl.config import SOURCE_COLUMNS, TIME_ZONE, TRIP_COLUMNS

REJECT_COLUMNS = ("trip_id", "reason", "raw_record")


def _nullable_text(value: str) -> str | None:
    return value if value != "" else None


def _nullable_float(value: str) -> float | None:
    if value == "":
        return None
    result = float(value)
    if not math.isfinite(result):
        raise ValueError("coordenada no finita")
    return result


def _row_id(row: list[str]) -> str:
    payload = json.dumps(row, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def _utc_datetime(value: str) -> datetime | None:
    if value == "":
        return None
    return datetime.fromtimestamp(int(value) / 1000, timezone.utc)


def transform_month(
    raw_path: Path,
    intermediate_path: Path,
    rejects_path: Path,
    month: date,
) -> tuple[int, int, int]:
    """Genera viajes tipados, descartes con motivo y sus recuentos."""
    rows_read = rows_loaded = rows_discarded = 0
    seen_path = intermediate_path.with_name(f"{intermediate_path.stem}.seen.sqlite")
    seen_db = sqlite3.connect(seen_path)
    try:
        with seen_db, gzip.open(
            raw_path, "rt", encoding="utf-8", newline=""
        ) as source, gzip.open(
            intermediate_path, "wt", encoding="utf-8", newline=""
        ) as intermediate, gzip.open(
            rejects_path, "wt", encoding="utf-8", newline=""
        ) as rejected:
            seen_db.execute("PRAGMA journal_mode = OFF")
            seen_db.execute("PRAGMA synchronous = OFF")
            seen_db.execute(
                "CREATE TABLE seen_ids (trip_id TEXT PRIMARY KEY) WITHOUT ROWID"
            )
            seen_cursor = seen_db.cursor()
            reader = csv.reader(source)
            header = next(reader, None)
            if tuple(header or ()) != SOURCE_COLUMNS:
                raise ValueError(f"Esquema intermedio inesperado: {header!r}")
            trip_writer = csv.writer(intermediate)
            reject_writer = csv.writer(rejected)
            trip_writer.writerow(TRIP_COLUMNS)
            reject_writer.writerow(REJECT_COLUMNS)

            for row in reader:
                rows_read += 1
                if len(row) != len(SOURCE_COLUMNS):
                    reject_writer.writerow(("", "invalid_column_count", json.dumps(row)))
                    rows_discarded += 1
                    continue

                trip_id = _row_id(row)
                seen_cursor.execute(
                    "INSERT OR IGNORE INTO seen_ids (trip_id) VALUES (?)", (trip_id,)
                )
                if seen_cursor.rowcount == 0:
                    reject_writer.writerow(
                        (
                            trip_id,
                            "duplicate_source_record",
                            json.dumps(row, ensure_ascii=False),
                        )
                    )
                    rows_discarded += 1
                    continue
                if rows_read % 10_000 == 0:
                    seen_db.commit()

                try:
                    start_ms = int(row[8])
                    started_at = datetime.fromtimestamp(start_ms / 1000, timezone.utc)
                except (ValueError, OverflowError, OSError):
                    reject_writer.writerow(
                        (
                            trip_id,
                            "invalid_start_timestamp",
                            json.dumps(row, ensure_ascii=False),
                        )
                    )
                    rows_discarded += 1
                    continue
                start_month = (
                    started_at.astimezone(ZoneInfo(TIME_ZONE)).date().replace(day=1)
                )
                if start_month != month:
                    reject_writer.writerow(
                        (
                            trip_id,
                            "outside_requested_month",
                            json.dumps(row, ensure_ascii=False),
                        )
                    )
                    rows_discarded += 1
                    continue
                try:
                    end_ms = int(row[9]) if row[9] else None
                    ended_at = _utc_datetime(row[9])
                except (ValueError, OverflowError, OSError):
                    reject_writer.writerow(
                        (
                            trip_id,
                            "invalid_end_timestamp",
                            json.dumps(row, ensure_ascii=False),
                        )
                    )
                    rows_discarded += 1
                    continue
                try:
                    start_latitude = _nullable_float(row[2])
                    start_longitude = _nullable_float(row[3])
                    end_latitude = _nullable_float(row[6])
                    end_longitude = _nullable_float(row[7])
                except ValueError:
                    reject_writer.writerow(
                        (trip_id, "invalid_coordinate", json.dumps(row, ensure_ascii=False))
                    )
                    rows_discarded += 1
                    continue

                trip_writer.writerow(
                    (
                        trip_id,
                        month.isoformat(),
                        _nullable_text(row[0]),
                        _nullable_text(row[1]),
                        start_latitude,
                        start_longitude,
                        _nullable_text(row[4]),
                        _nullable_text(row[5]),
                        end_latitude,
                        end_longitude,
                        start_ms,
                        end_ms,
                        started_at.isoformat(),
                        ended_at.isoformat() if ended_at is not None else None,
                    )
                )
                rows_loaded += 1
    finally:
        seen_db.close()
        seen_path.unlink(missing_ok=True)
    return rows_read, rows_loaded, rows_discarded
