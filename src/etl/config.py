"""Configuración y esquema de origen de BIXI."""

from datetime import date

SOURCE_COLUMNS = (
    "STARTSTATIONNAME",
    "STARTSTATIONARRONDISSEMENT",
    "STARTSTATIONLATITUDE",
    "STARTSTATIONLONGITUDE",
    "ENDSTATIONNAME",
    "ENDSTATIONARRONDISSEMENT",
    "ENDSTATIONLATITUDE",
    "ENDSTATIONLONGITUDE",
    "STARTTIMEMS",
    "ENDTIMEMS",
)

TRIP_COLUMNS = (
    "trip_id",
    "source_month",
    "start_station_name",
    "start_district",
    "start_latitude",
    "start_longitude",
    "end_station_name",
    "end_district",
    "end_latitude",
    "end_longitude",
    "start_time_ms",
    "end_time_ms",
    "started_at",
    "ended_at",
)

SOURCE_URLS = {
    2025: (
        "https://cdn.bixi.com/wp-content/uploads/2026/02/"
        "DonneesOuvertes2025_010203040506070809101112.zip"
    ),
    2026: (
        "https://cdn.bixi.com/wp-content/uploads/2026/11/"
        "DonneesOuvertes2026_01020304050607080910.zip"
    ),
}

FIRST_MONTH = date(2025, 1, 1)
LAST_MONTH = date(2026, 6, 1)
TIME_ZONE = "America/Toronto"
