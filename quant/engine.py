"""Technical indicators and simple MA-crossover backtester."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Sequence


@dataclass(frozen=True)
class BacktestResult:
    """Summary metrics from a strategy backtest."""

    initial_capital: float
    final_equity: float
    total_return_pct: float
    max_drawdown_pct: float
    trades: int


def sma(prices: Sequence[float], period: int) -> list[float | None]:
    """Compute Simple Moving Average (SMA)."""
    if period <= 0:
        raise ValueError("period must be positive.")
    out: list[float | None] = []
    for i in range(len(prices)):
        if i + 1 < period:
            out.append(None)
        else:
            window = prices[i + 1 - period : i + 1]
            out.append(sum(window) / period)
    return out


def ema(prices: Sequence[float], period: int) -> list[float | None]:
    """Compute Exponential Moving Average (EMA)."""
    if period <= 0:
        raise ValueError("period must be positive.")
    if not prices:
        return []
    k = 2.0 / (period + 1)
    out: list[float | None] = [None] * len(prices)
    if len(prices) < period:
        return out
    prev = sum(prices[:period]) / period
    out[period - 1] = prev
    for i in range(period, len(prices)):
        prev = prices[i] * k + prev * (1.0 - k)
        out[i] = prev
    return out


def rsi(prices: Sequence[float], period: int = 14) -> list[float | None]:
    """Compute Relative Strength Index (RSI) in [0, 100]."""
    if period <= 0:
        raise ValueError("period must be positive.")
    out: list[float | None] = [None] * len(prices)
    if len(prices) <= period:
        return out
    deltas = [prices[i] - prices[i - 1] for i in range(1, len(prices))]
    gains = [max(0.0, d) for d in deltas[:period]]
    losses = [max(0.0, -d) for d in deltas[:period]]
    avg_gain = sum(gains) / period
    avg_loss = sum(losses) / period

    def _to_rsi(g: float, l: float) -> float:
        if l == 0:
            return 100.0
        rs = g / l
        return 100.0 - (100.0 / (1.0 + rs))

    out[period] = round(_to_rsi(avg_gain, avg_loss), 2)
    for i in range(period, len(deltas)):
        d = deltas[i]
        avg_gain = (avg_gain * (period - 1) + max(0.0, d)) / period
        avg_loss = (avg_loss * (period - 1) + max(0.0, -d)) / period
        out[i + 1] = round(_to_rsi(avg_gain, avg_loss), 2)
    return out


def backtest_sma_crossover(
    prices: Sequence[float],
    fast: int = 5,
    slow: int = 20,
    initial_capital: float = 10_000.0,
) -> BacktestResult:
    """Backtest a long-only SMA crossover strategy."""
    if fast >= slow:
        raise ValueError("fast period must be smaller than slow period.")
    fast_ma = sma(prices, fast)
    slow_ma = sma(prices, slow)

    cash = initial_capital
    position = 0.0
    trades = 0
    peak_equity = initial_capital
    max_dd = 0.0

    for price, f_val, s_val in zip(prices, fast_ma, slow_ma):
        if f_val is not None and s_val is not None:
            if f_val > s_val and position == 0.0:
                position = cash / price
                cash = 0.0
                trades += 1
            elif f_val < s_val and position > 0.0:
                cash = position * price
                position = 0.0
                trades += 1
        equity = cash + position * price
        peak_equity = max(peak_equity, equity)
        if peak_equity > 0:
            max_dd = max(max_dd, (peak_equity - equity) / peak_equity * 100.0)

    final_equity = cash + position * prices[-1] if prices else initial_capital
    total_ret = (final_equity - initial_capital) / initial_capital * 100.0
    return BacktestResult(
        initial_capital=round(initial_capital, 2),
        final_equity=round(final_equity, 2),
        total_return_pct=round(total_ret, 2),
        max_drawdown_pct=round(max_dd, 2),
        trades=trades,
    )
