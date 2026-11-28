from pathlib import Path

from quant.bot import load_ohlcv_csv
from quant.scalper import run_bollinger_session_scalper


def test_xauusd_5m_bollinger_session_scalper():
    data_path = Path(__file__).resolve().parent.parent / "data" / "xauusd_5m.csv"
    candles = load_ohlcv_csv(data_path)
    stats, trades = run_bollinger_session_scalper(candles, symbol="XAUUSD 5M")

    assert stats.total_bars >= 10_000
    assert stats.total_trades >= 70
    assert stats.win_rate_pct >= 50.0
    assert stats.profit_factor >= 1.5
    assert stats.total_return_pct > 20.0
    assert len(trades) == stats.total_trades
