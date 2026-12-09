"""EDA temporal, espacial y de calidad, más previsión de viajes BIXI."""

import argparse
import csv
import os
import statistics
from collections import defaultdict
from dataclasses import dataclass
from datetime import date
from pathlib import Path

import matplotlib.pyplot as plt
import psycopg

from etl.config import TIME_ZONE

START_MONTH = date(2025, 1, 1)
END_MONTH = date(2026, 6, 1)
MAX_ANALYTICAL_DURATION_MS = 86_400_000


@dataclass(frozen=True)
class Forecast:
    baseline: int
    point: int
    arithmetic_point: int
    lower: int
    upper: int
    mean_ratio: float
    weighted_ratio: float
    dispersion: float


def _connection() -> psycopg.Connection:
    return psycopg.connect(
        host=os.environ["PGHOST"],
        port=os.environ.get("PGPORT", "5432"),
        dbname=os.environ["PGDATABASE"],
        user=os.environ["PGUSER"],
        password=os.environ["PGPASSWORD"],
        sslmode=os.environ.get("PGSSLMODE", "require"),
    )


def _monthly_counts(connection: psycopg.Connection) -> dict[date, int]:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            SELECT source_month, count(*)
            FROM bixi_trips
            WHERE source_month BETWEEN %s AND %s
            GROUP BY source_month
            ORDER BY source_month
            """,
            (START_MONTH, END_MONTH),
        )
        return dict(cursor.fetchall())


def _rejected_by_month(connection: psycopg.Connection) -> list[tuple]:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            WITH last_runs AS (
                SELECT DISTINCT ON (source_month) id, source_month
                FROM bixi_load_runs
                WHERE status = 'succeeded'
                  AND source_month BETWEEN %s AND %s
                ORDER BY source_month, finished_at DESC
            )
            SELECT r.reason, l.id, l.source_month, count(*)
            FROM bixi_rejected_rows AS r
            JOIN last_runs AS l ON l.id = r.load_run_id
            GROUP BY r.reason, l.id, l.source_month
            ORDER BY l.source_month, r.reason
            """,
            (START_MONTH, END_MONTH),
        )
        return cursor.fetchall()


def _validate_month_coverage(monthly: dict[date, int]) -> None:
    required = [date(2025, month, 1) for month in range(1, 13)]
    required.extend(date(2026, month, 1) for month in range(1, 7))
    missing = [month.strftime("%Y-%m") for month in required if month not in monthly]
    if missing:
        raise ValueError(
            "Faltan meses cargados para analizar: " + ", ".join(missing)
        )


def eda_main() -> None:
    parser = argparse.ArgumentParser(description="EDA de los viajes BIXI de Montreal.")
    parser.add_argument("--output-dir", type=Path, default=Path("reports"))
    args = parser.parse_args()
    run_eda(args.output_dir)


def run_eda(output_dir: Path) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    with _connection() as connection:
        monthly = _monthly_counts(connection)
        _validate_month_coverage(monthly)
        with connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT extract(isodow FROM started_at AT TIME ZONE %s)::int,
                       extract(hour FROM started_at AT TIME ZONE %s)::int,
                       count(*)
                FROM bixi_trips
                WHERE source_month BETWEEN %s AND %s
                GROUP BY 1, 2
                ORDER BY 1, 2
                """,
                (TIME_ZONE, TIME_ZONE, START_MONTH, END_MONTH),
            )
            weekday_hour = cursor.fetchall()

            cursor.execute(
                """
                WITH calendar AS (
                    SELECT generated_day::date AS local_day,
                           extract(isodow FROM generated_day)::int AS weekday_iso
                    FROM generate_series(%s::date, %s::date, interval '1 day')
                         AS calendar_days(generated_day)
                ),
                daily AS (
                    SELECT (started_at AT TIME ZONE %s)::date AS local_day,
                           count(*) AS trips
                    FROM bixi_trips
                    WHERE source_month BETWEEN %s AND %s
                    GROUP BY 1
                )
                SELECT calendar.weekday_iso, sum(coalesce(daily.trips, 0)),
                       count(*), avg(coalesce(daily.trips, 0))::double precision
                FROM calendar
                LEFT JOIN daily USING (local_day)
                GROUP BY calendar.weekday_iso
                ORDER BY calendar.weekday_iso
                """,
                (
                    START_MONTH,
                    date(2026, 6, 30),
                    TIME_ZONE,
                    START_MONTH,
                    END_MONTH,
                ),
            )
            weekday_daily = cursor.fetchall()

            cursor.execute(
                """
                SELECT source_month,
                       count(*) AS trips,
                       percentile_cont(0.50) WITHIN GROUP (ORDER BY duration_seconds),
                       percentile_cont(0.90) WITHIN GROUP (ORDER BY duration_seconds),
                       percentile_cont(0.95) WITHIN GROUP (ORDER BY duration_seconds),
                       percentile_cont(0.99) WITHIN GROUP (ORDER BY duration_seconds),
                       avg(duration_seconds),
                       count(*) FILTER (
                           WHERE duration_seconds > 3600
                       ) AS over_one_hour
                FROM bixi_completed_trips_clean
                WHERE source_month BETWEEN %s AND %s
                GROUP BY source_month
                ORDER BY source_month
                """,
                (START_MONTH, END_MONTH),
            )
            duration_stats = cursor.fetchall()

            cursor.execute(
                """
                SELECT count(*) AS total,
                       count(*) FILTER (WHERE start_station_name IS NULL)
                           AS null_start_station,
                       count(*) FILTER (
                           WHERE start_latitude IS NULL OR start_longitude IS NULL
                       ) AS null_start_coordinates,
                       count(*) FILTER (WHERE end_time_ms IS NULL) AS null_end_time,
                       count(*) FILTER (WHERE end_station_name IS NULL)
                           AS null_end_station,
                       count(*) FILTER (
                           WHERE end_time_ms IS NOT NULL
                             AND end_time_ms <= start_time_ms
                       ) AS non_positive_duration,
                       count(*) FILTER (
                           WHERE end_time_ms - start_time_ms > %s
                       ) AS duration_over_24_hours,
                       count(*) FILTER (
                           WHERE end_time_ms > start_time_ms
                       ) AS positive_duration,
                       count(*) FILTER (
                           WHERE end_time_ms > start_time_ms
                             AND end_time_ms - start_time_ms <= %s
                       ) AS included_in_duration_analysis
                FROM bixi_trips
                WHERE source_month BETWEEN %s AND %s
                """,
                (
                    MAX_ANALYTICAL_DURATION_MS,
                    MAX_ANALYTICAL_DURATION_MS,
                    START_MONTH,
                    END_MONTH,
                ),
            )
            quality = cursor.fetchone()

            rejected_by_month = _rejected_by_month(connection)

            cursor.execute(
                """
                WITH station_usage AS (
                    SELECT start_station_name AS station,
                           start_district AS district,
                           count(*) AS departures,
                           0::bigint AS arrivals
                    FROM bixi_trips
                    WHERE source_month BETWEEN %s AND %s
                    GROUP BY start_station_name, start_district
                    UNION ALL
                    SELECT end_station_name AS station,
                           end_district AS district,
                           0::bigint AS departures,
                           count(*) AS arrivals
                    FROM bixi_trips
                    WHERE source_month BETWEEN %s AND %s
                    GROUP BY end_station_name, end_district
                )
                SELECT district, station, sum(departures), sum(arrivals),
                       sum(departures + arrivals) AS total_movements
                FROM station_usage
                WHERE station IS NOT NULL
                GROUP BY district, station
                ORDER BY total_movements DESC, station
                LIMIT 50
                """,
                (START_MONTH, END_MONTH, START_MONTH, END_MONTH),
            )
            stations = cursor.fetchall()

            cursor.execute(
                """
                SELECT start_district, end_district, count(*) AS trips
                FROM bixi_trips
                WHERE source_month BETWEEN %s AND %s
                  AND start_district IS NOT NULL
                  AND end_district IS NOT NULL
                GROUP BY start_district, end_district
                ORDER BY trips DESC
                LIMIT 50
                """,
                (START_MONTH, END_MONTH),
            )
            district_flows = cursor.fetchall()

    _write_csv(
        output_dir / "monthly_trips.csv",
        ("month", "trips"),
        ((month.isoformat(), count) for month, count in sorted(monthly.items())),
    )
    _write_csv(
        output_dir / "weekday_hour.csv",
        ("weekday_iso", "hour_local", "trips"),
        weekday_hour,
    )
    _write_csv(
        output_dir / "weekday_daily_average.csv",
        ("weekday_iso", "trips", "observed_days", "average_trips_per_day"),
        weekday_daily,
    )
    _write_csv(
        output_dir / "duration_distribution.csv",
        (
            "month",
            "included_trips",
            "median_seconds",
            "p90_seconds",
            "p95_seconds",
            "p99_seconds",
            "mean_seconds",
            "over_60_minutes",
        ),
        duration_stats,
    )
    _write_csv(
        output_dir / "data_quality.csv",
        ("metric", "rows"),
        zip(
            (
                "total",
                "null_start_station",
                "null_start_coordinates",
                "null_end_time",
                "null_end_station",
                "non_positive_duration",
                "duration_over_24_hours",
                "positive_duration",
                "included_in_duration_analysis",
            ),
            quality,
        ),
    )
    _write_csv(
        output_dir / "rejected_by_month.csv",
        ("reason", "load_run_id", "month", "rows"),
        rejected_by_month,
    )
    _write_csv(
        output_dir / "top_stations.csv",
        ("district", "station", "departures", "arrivals", "total_movements"),
        stations,
    )
    _write_csv(
        output_dir / "top_district_flows.csv",
        ("origin_district", "destination_district", "trips"),
        district_flows,
    )
    _write_cleaning_report(output_dir / "cleaning_decisions.md", quality)

    _plot_monthly(output_dir / "monthly_trips.png", monthly)
    _plot_weekday_hour(output_dir / "weekday_hour.png", weekday_hour)
    _plot_weekday_daily(output_dir / "weekday_daily_average.png", weekday_daily)
    _plot_duration(output_dir / "duration_percentiles.png", duration_stats)
    _plot_stations(output_dir / "top_stations.png", stations)
    print(f"EDA guardada en {output_dir}")
    print(f"Viajes analizados: {quality[0]:,}")


def prediction_main() -> None:
    parser = argparse.ArgumentParser(
        description="Extrapolación de viajes para julio-diciembre de 2026."
    )
    parser.add_argument("--output-dir", type=Path, default=Path("reports"))
    args = parser.parse_args()
    run_prediction(args.output_dir)


def run_prediction(output_dir: Path) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    with _connection() as connection:
        monthly = _monthly_counts(connection)

    result = calculate_forecast(monthly)
    ratios = [
        monthly[date(2026, month, 1)] / monthly[date(2025, month, 1)]
        for month in range(1, 7)
    ]
    _write_csv(
        output_dir / "prediction_ratios.csv",
        ("comparison_month", "rides_2025", "rides_2026", "ratio"),
        (
            (
                date(2025, month, 1).strftime("%Y-%m"),
                monthly[date(2025, month, 1)],
                monthly[date(2026, month, 1)],
                ratios[month - 1],
            )
            for month in range(1, 7)
        ),
    )
    weighted_change = (result.weighted_ratio - 1) * 100
    arithmetic_change = (result.mean_ratio - 1) * 100
    report = (
        "# Previsión BIXI: segundo semestre de 2026\n\n"
        "## Estimación principal (ponderada por volumen)\n\n"
        "Se divide el total de viajes de enero-junio de 2026 por el total del mismo "
        "periodo de 2025. Este cociente pondera cada mes por el volumen de viajes de "
        "su mes base, evitando que un mes invernal pequeño tenga el mismo peso que "
        "uno de verano. Se aplica al total observado de julio-diciembre de 2025.\n\n"
        f"- Base H2 2025: **{result.baseline:,}** viajes.\n"
        f"- Crecimiento agregado H1: **{weighted_change:+.1f}%** "
        f"(cociente **{result.weighted_ratio:.3f}**).\n"
        f"- Estimación principal H2 2026: **{result.point:,}** viajes.\n"
        f"- Escenario orientativo usando la dispersión mensual: "
        f"**{result.lower:,}–{result.upper:,}** viajes.\n\n"
        "## Comparación no ponderada\n\n"
        "La media aritmética da el mismo peso a cada porcentaje mensual y se incluye "
        "como contraste, no como estimación principal.\n\n"
        f"- Media de los seis cocientes mensuales: **{result.mean_ratio:.3f}** "
        f"({arithmetic_change:+.1f}%).\n"
        f"- Estimación si se aplicara esa media a H2 2025: "
        f"**{result.arithmetic_point:,}** viajes.\n\n"
        "El escenario de dispersión es una desviación típica de los seis cocientes "
        "mensuales alrededor del cociente agregado; no es un intervalo de confianza. "
        "La predicción solo usa datos hasta junio de 2026. Supone que el crecimiento "
        "interanual agregado del primer semestre es aplicable al segundo; no modela "
        "clima, cambios de estaciones ni condiciones operativas.\n"
    )
    (output_dir / "prediccion_2026_h2.md").write_text(report, encoding="utf-8")
    print(report)


def calculate_forecast(monthly: dict[date, int]) -> Forecast:
    """Compara H1 por mes y volumen; no usa observaciones posteriores a junio."""
    _validate_month_coverage(monthly)

    ratios = []
    for month in range(1, 7):
        baseline_month = monthly[date(2025, month, 1)]
        if baseline_month <= 0:
            raise ValueError(f"El mes base 2025-{month:02d} no tiene viajes")
        ratios.append(monthly[date(2026, month, 1)] / baseline_month)

    h1_2025 = sum(monthly[date(2025, month, 1)] for month in range(1, 7))
    h1_2026 = sum(monthly[date(2026, month, 1)] for month in range(1, 7))
    baseline = sum(monthly[date(2025, month, 1)] for month in range(7, 13))
    mean_ratio = statistics.mean(ratios)
    weighted_ratio = h1_2026 / h1_2025
    dispersion = statistics.stdev(ratios)
    return Forecast(
        baseline=baseline,
        point=round(baseline * weighted_ratio),
        arithmetic_point=round(baseline * mean_ratio),
        lower=round(baseline * max(0, weighted_ratio - dispersion)),
        upper=round(baseline * (weighted_ratio + dispersion)),
        mean_ratio=mean_ratio,
        weighted_ratio=weighted_ratio,
        dispersion=dispersion,
    )


def _write_csv(path: Path, header, rows) -> None:
    with path.open("w", encoding="utf-8", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(header)
        writer.writerows(rows)


def _write_cleaning_report(path: Path, quality) -> None:
    total = quality[0]
    included = quality[8]
    pct = included / total * 100 if total else 0
    report = (
        "# Criterios de calidad y limpieza analítica\n\n"
        "La tabla `bixi_trips` conserva los valores de origen tipados y no elimina "
        "viajes por nulos ni por duración. La vista `bixi_completed_trips_clean` "
        "se usa solo al estudiar duración: requiere hora de fin, duración positiva "
        "y duración de hasta 24 horas. El límite excluye errores evidentes de "
        "duración/transcripción sin borrar esos viajes del registro original; "
        "conviene contrastar la distribución y el límite con el equipo antes de "
        "tratarlo como una regla operacional de BIXI.\n\n"
        "| Medida | Viajes |\n| --- | ---: |\n"
        f"| Total en la ventana | {quality[0]:,} |\n"
        f"| Sin estación de salida | {quality[1]:,} |\n"
        f"| Sin coordenadas de salida | {quality[2]:,} |\n"
        f"| Sin hora de fin | {quality[3]:,} |\n"
        f"| Sin estación de llegada | {quality[4]:,} |\n"
        f"| Duración no positiva | {quality[5]:,} |\n"
        f"| Duración superior a 24 horas | {quality[6]:,} |\n"
        f"| Duración positiva (con fin) | {quality[7]:,} |\n"
        f"| Incluidos en análisis de duración | {included:,} ({pct:.2f}%) |\n\n"
        "Los nulos de destino/fin no invalidan un viaje iniciado y se conservan para "
        "los recuentos de demanda. Las métricas de descartes de la ETL se publican "
        "por motivo y mes en `rejected_by_month.csv`; esos descartes no son lo mismo "
        "que los viajes excluidos de la vista analítica de duración.\n"
    )
    path.write_text(report, encoding="utf-8")


def _plot_monthly(path: Path, monthly: dict[date, int]) -> None:
    months = sorted(monthly)
    fig, axis = plt.subplots(figsize=(12, 5))
    axis.bar(
        [month.strftime("%Y-%m") for month in months],
        [monthly[month] for month in months],
        color="#1d78a5",
    )
    axis.set(title="Viajes BIXI por mes (hora local de Montreal)", ylabel="Viajes")
    axis.tick_params(axis="x", rotation=60)
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def _plot_weekday_hour(path: Path, rows) -> None:
    counts = defaultdict(int)
    for weekday, hour, count in rows:
        counts[(weekday, hour)] = count
    matrix = [[counts[(weekday, hour)] for hour in range(24)] for weekday in range(1, 8)]
    fig, axis = plt.subplots(figsize=(12, 4))
    image = axis.imshow(matrix, aspect="auto", origin="lower", cmap="Blues")
    axis.set(
        title="Total de viajes por día de semana y hora local",
        xlabel="Hora",
        ylabel="Día (1=lunes)",
        xticks=range(24),
        yticks=range(7),
        yticklabels=("Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"),
    )
    fig.colorbar(image, ax=axis, label="Viajes")
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def _plot_weekday_daily(path: Path, rows) -> None:
    weekdays = [row[0] for row in rows]
    average = [row[3] for row in rows]
    labels = ("Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom")
    fig, axis = plt.subplots(figsize=(8, 4))
    axis.bar([labels[day - 1] for day in weekdays], average, color="#538c73")
    axis.set(
        title="Viajes medios por día calendario (incluye días sin viajes)",
        ylabel="Viajes / día",
    )
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def _plot_duration(path: Path, rows) -> None:
    months = [row[0].strftime("%Y-%m") for row in rows]
    median = [row[2] / 60 for row in rows]
    p90 = [row[3] / 60 for row in rows]
    p95 = [row[4] / 60 for row in rows]
    fig, axis = plt.subplots(figsize=(12, 4))
    axis.plot(months, median, marker="o", label="Mediana")
    axis.plot(months, p90, marker=".", label="P90")
    axis.plot(months, p95, marker=".", label="P95")
    axis.set(
        title="Duración de viajes completos válidos por mes",
        ylabel="Minutos",
        xlabel="Mes de inicio",
    )
    axis.tick_params(axis="x", rotation=60)
    axis.legend()
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def _plot_stations(path: Path, rows) -> None:
    top = rows[:15]
    labels = [
        f"{station} ({district or 'sin distrito'})"
        for district, station, *_ in reversed(top)
    ]
    movements = [row[4] for row in reversed(top)]
    fig, axis = plt.subplots(figsize=(10, 7))
    axis.barh(labels, movements, color="#538c73")
    axis.set(title="15 estaciones con más movimientos", xlabel="Salidas + llegadas")
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)
