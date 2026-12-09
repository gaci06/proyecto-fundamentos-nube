import csv
from datetime import date

from etl import analysis


class FakeCursor:
    queries = []

    def __init__(self):
        self.rows = []

    def __enter__(self):
        return self

    def __exit__(self, *_):
        return None

    def execute(self, query, params):
        self.__class__.queries.append((query, params))
        if "SELECT source_month, count(*)" in query:
            self.rows = [
                (date(year, month, 1), 1000)
                for year, months in ((2025, range(1, 13)), (2026, range(1, 7)))
                for month in months
            ]
        elif "extract(isodow" in query and "extract(hour" in query:
            self.rows = [(1, 17, 100), (6, 12, 50)]
        elif "WITH calendar AS" in query:
            self.rows = [(day, 10, 78, 10.0) for day in range(1, 8)]
        elif "percentile_cont(0.50)" in query:
            self.rows = [(date(2025, 1, 1), 10, 600, 1200, 1800, 2400, 800, 2)]
        elif "AS positive_duration" in query:
            self.rows = (1000, 2, 3, 10, 11, 1, 5, 980, 970)
        elif "FROM bixi_rejected_rows" in query:
            self.rows = [("duplicate_source_record", "run-id", date(2025, 1, 1), 1)]
        elif "WITH station_usage AS" in query:
            self.rows = [("Ville-Marie", "Station A", 100, 90, 190)]
        elif "FROM bixi_trips" in query and "GROUP BY start_district, end_district" in query:
            self.rows = [("Ville-Marie", "Le Plateau", 80)]
        else:
            raise AssertionError(f"Consulta de EDA no contemplada: {query}")

    def fetchall(self):
        return self.rows

    def fetchone(self):
        return self.rows


class FakeConnection:
    def __enter__(self):
        return self

    def __exit__(self, *_):
        return None

    def cursor(self):
        return FakeCursor()


def test_eda_generates_quality_station_and_normalized_time_outputs(tmp_path, monkeypatch):
    monkeypatch.setattr(analysis, "_connection", FakeConnection)
    FakeCursor.queries = []

    analysis.run_eda(tmp_path)

    expected = (
        "monthly_trips.csv",
        "weekday_daily_average.csv",
        "duration_distribution.csv",
        "data_quality.csv",
        "rejected_by_month.csv",
        "top_stations.csv",
        "top_district_flows.csv",
        "cleaning_decisions.md",
        "weekday_daily_average.png",
        "duration_percentiles.png",
        "top_stations.png",
    )
    assert all((tmp_path / name).exists() for name in expected)

    with (tmp_path / "data_quality.csv").open(encoding="utf-8", newline="") as file:
        quality = dict(csv.reader(file))
    assert quality["duration_over_24_hours"] == "5"
    assert quality["included_in_duration_analysis"] == "970"

    with (tmp_path / "top_stations.csv").open(encoding="utf-8", newline="") as file:
        stations = list(csv.DictReader(file))
    assert stations[0]["station"] == "Station A"

    cleaning = (tmp_path / "cleaning_decisions.md").read_text(encoding="utf-8")
    assert "no elimina" in cleaning
    assert "24 horas" in cleaning


def test_rejected_rows_use_latest_succeeded_run_per_month():
    FakeCursor.queries = []

    analysis._rejected_by_month(FakeConnection())

    rejected_query = next(
        query
        for query, _params in FakeCursor.queries
        if "FROM bixi_rejected_rows" in query
    )
    assert "WITH last_runs AS" in rejected_query
    assert "SELECT DISTINCT ON (source_month)" in rejected_query
    assert "WHERE status = 'succeeded'" in rejected_query
    assert "ORDER BY source_month, finished_at DESC" in rejected_query
