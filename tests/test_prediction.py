from datetime import date

import pytest

from etl.analysis import calculate_forecast


def test_forecast_reports_volume_weighted_and_arithmetic_methods():
    monthly = {
        date(2025, month, 1): month * 100
        for month in range(1, 13)
    }
    monthly.update(
        {
            date(2026, month, 1): month * 100 * (1.1 if month % 2 else 1.2)
            for month in range(1, 7)
        }
    )
    monthly[date(2026, 7, 1)] = 100_000_000

    forecast = calculate_forecast(monthly)

    assert forecast.baseline == sum(month * 100 for month in range(7, 13))
    expected_weighted_ratio = sum(
        monthly[date(2026, month, 1)] for month in range(1, 7)
    ) / sum(monthly[date(2025, month, 1)] for month in range(1, 7))
    assert forecast.mean_ratio == pytest.approx(1.15)
    assert forecast.weighted_ratio == pytest.approx(expected_weighted_ratio)
    assert forecast.point == round(forecast.baseline * expected_weighted_ratio)
    assert forecast.arithmetic_point == 6555
    assert forecast.lower < forecast.point < forecast.upper


def test_forecast_requires_all_months_in_the_prediction_window():
    with pytest.raises(ValueError, match="Faltan meses"):
        calculate_forecast({})
