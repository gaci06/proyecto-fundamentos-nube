"""Extracción en streaming de los ZIP anuales publicados por BIXI."""

import csv
import gzip
import io
import zipfile
from datetime import date, datetime, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

from etl.config import SOURCE_COLUMNS, TIME_ZONE


def parse_month(value: str) -> date:
    """Convierte AAAA-MM a la fecha del primer día y valida la ventana."""
    try:
        month = date.fromisoformat(f"{value}-01")
    except ValueError as exc:
        raise ValueError(f"Mes no válido: {value!r}; usa el formato AAAA-MM") from exc
    if month.strftime("%Y-%m") != value:
        raise ValueError(f"Mes no válido: {value!r}; usa el formato AAAA-MM")
    if not date(2025, 1, 1) <= month <= date(2026, 6, 1):
        raise ValueError("El mes debe estar entre 2025-01 y 2026-06")
    return month


def local_month(timestamp_ms: str, line_number: int) -> date:
    """Devuelve el mes de inicio en la zona horaria de Montreal."""
    try:
        timestamp = int(timestamp_ms)
        local = datetime.fromtimestamp(timestamp / 1000, timezone.utc).astimezone(
            ZoneInfo(TIME_ZONE)
        )
    except (ValueError, OverflowError, OSError) as exc:
        raise ValueError(
            f"STARTTIMEMS inválido en la fila {line_number}: {timestamp_ms!r}"
        ) from exc
    return local.date().replace(day=1)


def extract_month(archive_path: Path, month: date, output_path: Path) -> int:
    """Escribe las filas originales del mes en CSV gzip y devuelve su número."""
    with zipfile.ZipFile(archive_path) as archive:
        csv_files = [item for item in archive.infolist() if item.filename.lower().endswith(".csv")]
        if len(csv_files) != 1:
            raise ValueError(
                f"Se esperaba un CSV en {archive_path.name}; encontrados: {len(csv_files)}"
            )
        with archive.open(csv_files[0]) as binary, io.TextIOWrapper(
            binary, encoding="utf-8-sig", newline=""
        ) as source, gzip.open(output_path, "wt", encoding="utf-8", newline="") as target:
            reader = csv.reader(source)
            header = next(reader, None)
            if tuple(header or ()) != SOURCE_COLUMNS:
                raise ValueError(
                    f"Esquema BIXI inesperado en {archive_path.name}: {header!r}"
                )
            writer = csv.writer(target)
            writer.writerow(SOURCE_COLUMNS)
            selected = 0
            for line_number, row in enumerate(reader, start=2):
                if len(row) < 9:
                    raise ValueError(
                        f"No se puede asignar la fila {line_number} a un mes: "
                        "falta STARTTIMEMS"
                    )
                if local_month(row[8], line_number) == month:
                    writer.writerow(row)
                    selected += 1
    return selected
