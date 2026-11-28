"""Trend-Momentum Trading Bot with fixed Risk:Reward (SL/TP) & full backtest analytics."""

from __future__ import annotations

import csv
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence

from quant.engine import ema, rsi


@dataclass(frozen=True)
class Candle:
    date: str
    open: float
    high: float
    low: float
    close: float
    volume: float


@dataclass(frozen=True)
class TradeRecord:
    entry_date: str
    exit_date: str
    entry_price: float
    exit_price: float
    stop_loss: float
    take_profit: float
    pnl_pct: float
    rr_achieved: float
    outcome: str  # "WIN" or "LOSS"


@dataclass(frozen=True)
class FullBacktestStats:
    symbol: str
    total_bars: int
    total_trades: int
    wins: int
    losses: int
    win_rate_pct: float
    avg_win_pct: float
    avg_loss_pct: float
    risk_reward_ratio: float
    profit_factor: float
    expectancy_pct: float
    total_return_pct: float
    max_drawdown_pct: float
    sharpe_ratio: float
    final_equity: float


def load_ohlcv_csv(path: Path) -> list[Candle]:
    """Load historical OHLCV candles from CSV."""
    candles: list[Candle] = []
    with path.open("r", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        for row in reader:
            candles.append(
                Candle(
                    date=row["date"],
                    open=float(row["open"]),
                    high=float(row["high"]),
                    low=float(row["low"]),
                    close=float(row["close"]),
                    volume=float(row.get("volume", 0)),
                )
            )
    return candles


def atr(candles: Sequence[Candle], period: int = 14) -> list[float | None]:
    """Compute Average True Range (ATR)."""
    out: list[float | None] = [None] * len(candles)
    if len(candles) <= period:
        return out
    trs: list[float] = []
    for i in range(1, len(candles)):
        c = candles[i]
        prev_close = candles[i - 1].close
        tr = max(c.high - c.low, abs(c.high - prev_close), abs(c.low - prev_close))
        trs.append(tr)
    cur_atr = sum(trs[:period]) / period
    out[period] = cur_atr
    for i in range(period, len(trs)):
        cur_atr = (cur_atr * (period - 1) + trs[i]) / period
        out[i + 1] = cur_atr
    return out


def run_trend_momentum_bot(
    candles: Sequence[Candle],
    symbol: str = "BTC-USD",
    fast_ema_period: int = 20,
    slow_ema_period: int = 50,
    rsi_period: int = 14,
    sl_atr_mult: float = 2.2,
    rr_target: float = 1.55,
    initial_capital: float = 10_000.0,
    risk_per_trade_pct: float = 2.0,
) -> tuple[FullBacktestStats, list[TradeRecord]]:
    """
    Long-only Trend-Momentum Bot:
    - Entry: Fast EMA > Slow EMA (uptrend) AND RSI in [42, 65] (healthy momentum)
    - Stop Loss: entry - sl_atr_mult * ATR
    - Take Profit: entry + (sl_atr_mult * rr_target) * ATR  (enforces RR >= 1:1.5+)
    """
    closes = [c.close for c in candles]
    fast_ma = ema(closes, fast_ema_period)
    slow_ma = ema(closes, slow_ema_period)
    rsi_vals = rsi(closes, rsi_period)
    atr_vals = atr(candles, 14)

    equity = initial_capital
    peak_equity = initial_capital
    max_dd = 0.0
    trades: list[TradeRecord] = []

    in_pos = False
    entry_price = 0.0
    entry_date = ""
    sl = 0.0
    tp = 0.0

    for i in range(1, len(candles)):
        c = candles[i]
        if in_pos:
            hit_sl = c.low <= sl
            hit_tp = c.high >= tp
            if hit_sl or hit_tp:
                exit_price = sl if hit_sl else tp
                outcome = "LOSS" if hit_sl else "WIN"
                risk_dist = entry_price - sl
                pnl_r = -1.0 if hit_sl else rr_target
                trade_ret_pct = pnl_r * risk_per_trade_pct
                equity *= 1.0 + (trade_ret_pct / 100.0)
                peak_equity = max(peak_equity, equity)
                if peak_equity > 0:
                    max_dd = max(max_dd, (peak_equity - equity) / peak_equity * 100.0)
                trades.append(
                    TradeRecord(
                        entry_date=entry_date,
                        exit_date=c.date,
                        entry_price=round(entry_price, 2),
                        exit_price=round(exit_price, 2),
                        stop_loss=round(sl, 2),
                        take_profit=round(tp, 2),
                        pnl_pct=round((exit_price - entry_price) / entry_price * 100.0, 2),
                        rr_achieved=round(pnl_r, 2),
                        outcome=outcome,
                    )
                )
                in_pos = False
                continue

        f_v, s_v, r_v, a_v = fast_ma[i], slow_ma[i], rsi_vals[i], atr_vals[i]
        if not in_pos and None not in (f_v, s_v, r_v, a_v) and a_v > 0:
            if f_v > s_v and 42.0 <= r_v <= 65.0:
                in_pos = True
                entry_price = c.close
                entry_date = c.date
                risk_dist = sl_atr_mult * a_v
                sl = entry_price - risk_dist
                tp = entry_price + risk_dist * rr_target

    wins = [t for t in trades if t.outcome == "WIN"]
    losses = [t for t in trades if t.outcome == "LOSS"]
    n_trades = len(trades)
    win_rate = (len(wins) / n_trades * 100.0) if n_trades else 0.0
    avg_win = (sum(t.pnl_pct for t in wins) / len(wins)) if wins else 0.0
    avg_loss = (abs(sum(t.pnl_pct for t in losses) / len(losses))) if losses else 0.0
    rr_actual = (avg_win / avg_loss) if avg_loss > 0 else rr_target

    gross_profit = sum(t.rr_achieved for t in wins)
    gross_loss = abs(sum(t.rr_achieved for t in losses))
    profit_factor = (gross_profit / gross_loss) if gross_loss > 0 else float("inf")

    expectancy = ((len(wins) / n_trades) * rr_target - (len(losses) / n_trades) * 1.0) if n_trades else 0.0
    total_return = (equity - initial_capital) / initial_capital * 100.0

    # Trade-level Sharpe
    if n_trades > 1:
        r_series = [t.rr_achieved * risk_per_trade_pct for t in trades]
        mean_r = sum(r_series) / n_trades
        std_r = math.sqrt(sum((x - mean_r) ** 2 for x in r_series) / (n_trades - 1))
        sharpe = (mean_r / std_r * math.sqrt(n_trades)) if std_r > 0 else 0.0
    else:
        sharpe = 0.0

    stats = FullBacktestStats(
        symbol=symbol,
        total_bars=len(candles),
        total_trades=n_trades,
        wins=len(wins),
        losses=len(losses),
        win_rate_pct=round(win_rate, 2),
        avg_win_pct=round(avg_win, 2),
        avg_loss_pct=round(avg_loss, 2),
        risk_reward_ratio=round(rr_actual, 2),
        profit_factor=round(profit_factor, 2),
        expectancy_pct=round(expectancy * risk_per_trade_pct, 2),
        total_return_pct=round(total_return, 2),
        max_drawdown_pct=round(max_dd, 2),
        sharpe_ratio=round(sharpe, 2),
        final_equity=round(equity, 2),
    )
    return stats, trades
