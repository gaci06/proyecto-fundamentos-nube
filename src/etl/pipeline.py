"""Orquestación de una carga mensual."""

import logging
import os
import shutil
import tempfile
import urllib.request
from datetime import date
from pathlib import Path

from etl.config import SOURCE_URLS
from etl.database import connect, fail_run, finish_run, start_run
from etl.source import extract_month
from etl.storage import BlobStore
from etl.transform import transform_month

LOGGER = logging.getLogger(__name__)


def run_month(
    month: date, source_path: Path | None = None, from_blob: bool = False
) -> None:
    year = month.year
    raw_month_blob = f"{year}/{month:%m}/trips.csv.gz"
    archive_name = f"DonneesOuvertes{year}.zip"
    archive_blob = f"{year}/{archive_name}"
    connection = connect()
    run_id = start_run(connection, month)

    try:
        storage = BlobStore()
        with tempfile.TemporaryDirectory(prefix="bixi-etl-") as workdir:
            temp = Path(workdir)
            raw_path = temp / "trips.csv.gz"
            trips_path = temp / "intermediate.csv.gz"
            rejects_path = temp / "rejected.csv.gz"
            source_files = [raw_month_blob]

            if from_blob or storage.exists("raw", raw_month_blob):
                if not storage.exists("raw", raw_month_blob):
                    raise FileNotFoundError(
                        f"No existe el original mensual en Blob: {raw_month_blob}"
                    )
                storage.download("raw", raw_month_blob, raw_path)
            else:
                archive_path = _cached_archive(year)
                if not archive_path.exists():
                    partial_path = archive_path.with_suffix(".zip.part")
                    if storage.exists("raw", archive_blob):
                        storage.download("raw", archive_blob, partial_path)
                    elif source_path is not None:
                        shutil.copyfile(source_path, partial_path)
                    else:
                        _download_source(year, partial_path)
                    partial_path.replace(archive_path)
                if not storage.exists("raw", archive_blob):
                    storage.upload("raw", archive_blob, archive_path, overwrite=False)
                row_count = extract_month(archive_path, month, raw_path)
                storage.upload("raw", raw_month_blob, raw_path, overwrite=False)
                LOGGER.info("Filas del mes extraídas: %s", row_count)
                source_files.append(archive_blob)

            rows_read, rows_loaded, rows_discarded = transform_month(
                raw_path, trips_path, rejects_path, month
            )
            storage.upload(
                "intermediate",
                f"{year}/{month:%m}/trips.csv.gz",
                trips_path,
                overwrite=True,
            )
            storage.upload(
                "intermediate",
                f"{year}/{month:%m}/rejected.csv.gz",
                rejects_path,
                overwrite=True,
            )
            finish_run(
                connection,
                run_id,
                month,
                source_files,
                rows_read,
                rows_loaded,
                rows_discarded,
                trips_path,
                rejects_path,
            )
            LOGGER.info(
                "Carga %s completada: leídas=%s cargadas=%s descartadas=%s",
                month.strftime("%Y-%m"),
                rows_read,
                rows_loaded,
                rows_discarded,
            )
    except Exception as exc:
        try:
            fail_run(connection, run_id, f"{type(exc).__name__}: {exc}")
        except Exception:
            LOGGER.exception("No se pudo registrar el fallo de la carga %s", run_id)
        raise
    finally:
        connection.close()


def _download_source(year: int, destination: Path) -> None:
    try:
        url = SOURCE_URLS[year]
    except KeyError as exc:
        raise ValueError(f"No hay una URL BIXI configurada para {year}") from exc
    request = urllib.request.Request(url, headers={"User-Agent": "bixi-montreal-etl/1.0"})
    with urllib.request.urlopen(request, timeout=60) as response:
        with destination.open("wb") as target:
            shutil.copyfileobj(response, target, length=1024 * 1024)


def _cached_archive(year: int) -> Path:
    cache_dir = Path(
        os.environ.get(
            "BIXI_CACHE_DIR",
            str(Path.home() / ".cache" / "bixi-etl"),
        )
    )
    cache_dir.mkdir(parents=True, exist_ok=True)
    return cache_dir / f"DonneesOuvertes{year}.zip"
