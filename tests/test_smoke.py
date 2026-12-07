import sys


def test_main_dispatches_requested_month(monkeypatch):
    from etl import cli

    calls = []
    monkeypatch.setattr(cli, "run_month", lambda *args: calls.append(args))
    monkeypatch.setattr(sys, "argv", ["etl", "--month", "2025-01"])

    cli.main()

    assert calls[0][0].isoformat() == "2025-01-01"
