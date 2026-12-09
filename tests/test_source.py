import csv
import gzip
import zipfile
from datetime import date, datetime, timezone

import pytest

from etl.config import SOURCE_COLUMNS
from etl.source import extract_month, local_month, parse_month
from etl.transform import transform_month


def _row(timestamp_ms: int, station: str = "Station") -> list[str]:
    return [
        station,
        "Ville-Marie",
        "45.5",
        "-73.5",
        "Destination",
        "Ville-Marie",
        "45.6",
        "-73.6",
        str(timestamp_ms),
        str(timestamp_ms + 600_000),
    ]


def _timestamp(year: int, month: int, day: int = 15) -> int:
    local = datetime(year, month, day, 12, tzinfo=timezone.utc)
    return int(local.timestamp() * 1000)


def _archive(path, rows) -> None:
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        with archive.open("rides.csv", "w") as binary:
            import io

            with io.TextIOWrapper(binary, encoding="utf-8", newline="") as text:
                writer = csv.writer(text)
                writer.writerow(SOURCE_COLUMNS)
                writer.writerows(rows)


def test_month_validation_and_montreal_timezone_boundary():
    assert parse_month("2025-01") == date(2025, 1, 1)
    with pytest.raises(ValueError):
        parse_month("2026-07")

    utc_new_year = int(datetime(2025, 1, 1, 2, tzinfo=timezone.utc).timestamp() * 1000)
    assert local_month(str(utc_new_year), 2) == date(2024, 12, 1)


def test_extract_and_transform_month_streams_deduplicates_and_accounts(tmp_path):
    archive_path = tmp_path / "source.zip"
    raw_path = tmp_path / "raw.csv.gz"
    intermediate_path = tmp_path / "trips.csv.gz"
    rejects_path = tmp_path / "rejects.csv.gz"
    valid = _row(_timestamp(2025, 5))
    duplicate = valid.copy()
    invalid_coordinate = _row(_timestamp(2025, 5), "Bad coordinate")
    invalid_coordinate[2] = "not-a-number"
    malformed = _row(_timestamp(2025, 5))
    malformed.pop()
    outside_month = _row(_timestamp(2025, 6))
    _archive(archive_path, [valid, duplicate, invalid_coordinate, malformed, outside_month])

    assert extract_month(archive_path, date(2025, 5, 1), raw_path) == 4
    read, loaded, discarded = transform_month(
        raw_path, intermediate_path, rejects_path, date(2025, 5, 1)
    )
    assert (read, loaded, discarded) == (4, 1, 3)

    with gzip.open(rejects_path, "rt", encoding="utf-8", newline="") as file:
        rejected = list(csv.DictReader(file))
    assert {row["reason"] for row in rejected} == {
        "duplicate_source_record",
        "invalid_coordinate",
        "invalid_column_count",
    }

    with gzip.open(intermediate_path, "rt", encoding="utf-8", newline="") as file:
        trips = list(csv.DictReader(file))
    assert len(trips) == 1
    assert trips[0]["start_station_name"] == "Station"
