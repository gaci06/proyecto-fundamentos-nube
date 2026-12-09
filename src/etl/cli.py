"""CLI de la ETL BIXI."""

import argparse
import logging
from pathlib import Path

from etl.pipeline import run_month
from etl.source import parse_month


def main() -> None:
    parser = argparse.ArgumentParser(description="Carga mensual de viajes BIXI en Montreal.")
    parser.add_argument("--month", required=True, help="Mes que cargar (AAAA-MM)")
    parser.add_argument(
        "--source-path",
        type=Path,
        help="ZIP anual descargado de BIXI; si se omite, se descarga desde la fuente oficial",
    )
    parser.add_argument(
        "--from-blob",
        action="store_true",
        help="Recarga usando el CSV mensual de raw en Blob, sin descargar el ZIP",
    )
    args = parser.parse_args()
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    )
    run_month(parse_month(args.month), args.source_path, args.from_blob)
