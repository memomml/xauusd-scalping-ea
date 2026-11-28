"""Bollinger Band + RSI + Session Mean-Reversion Scalper (M5 XAUUSD)."""

from __future__ import annotations

import math
from typing import Sequence

from quant.bot import Candle, FullBacktestStats, TradeRecord, atr
from quant.engine import rsi, sma


def run_bollinger_session_scalper(
    candles: Sequence[Candle],
    symbol: str = "XAUUSD 5M",
    bb_period: int = 20,
    bb_std: float = 2.0,
    rsi_period: int = 14,
    sl_atr_mult: float = 1.5,
    rr_target: float = 1.6,
    session_start_utc: int = 12,
    session_end_utc: int = 19,
    initial_capital: float = 10_000.0,
    risk_per_trade_pct: float = 1.0,
) -> tuple[FullBacktestStats, list[TradeRecord]]:
    """
    Two-way (Long & Short) Session Mean-Reversion Scalper:
    - Active during London/NY overlap (12:00-19:00 UTC)
    - Long: previous bar swept <= Lower BB(20, 2.0), RSI(14) < 35, current bar closes bullish
    - Short: previous bar swept >= Upper BB(20, 2.0), RSI(14) > 65, current bar closes bearish
    """
    closes = [c.close for c in candles]
    s20 = sma(closes, bb_period)
    r14 = rsi(closes, rsi_period)
    a14 = atr(candles, 14)

    equity = initial_capital
    peak_equity = initial_capital
    max_dd = 0.0
    trades: list[TradeRecord] = []

    in_pos = 0  # 1 long, -1 short
    entry_price = 0.0
    entry_date = ""
    sl = 0.0
    tp = 0.0

    for i in range(max(25, bb_period), len(candles)):
        c = candles[i]
        if in_pos != 0:
            hit_sl = (c.low <= sl) if in_pos == 1 else (c.high >= sl)
            hit_tp = (c.high >= tp) if in_pos == 1 else (c.low <= tp)
            if hit_sl or hit_tp:
                exit_price = sl if hit_sl else tp
                outcome = "LOSS" if hit_sl else "WIN"
                pnl_r = -1.0 if hit_sl else rr_target
                equity *= 1.0 + (pnl_r * risk_per_trade_pct / 100.0)
                peak_equity = max(peak_equity, equity)
                if peak_equity > 0:
                    max_dd = max(max_dd, (peak_equity - equity) / peak_equity * 100.0)
                raw_pct = ((exit_price - entry_price) / entry_price * 100.0) * in_pos
                trades.append(
                    TradeRecord(
                        entry_date=entry_date,
                        exit_date=c.date,
                        entry_price=round(entry_price, 2),
                        exit_price=round(exit_price, 2),
                        stop_loss=round(sl, 2),
                        take_profit=round(tp, 2),
                        pnl_pct=round(raw_pct, 2),
                        rr_achieved=round(pnl_r, 2),
                        outcome=outcome,
                    )
                )
                in_pos = 0
                continue

        if None in (s20[i], r14[i], a14[i]) or a14[i] <= 0:
            continue

        hour_utc = int(c.date.split(" ")[1].split(":")[0])
        if not (session_start_utc <= hour_utc <= session_end_utc):
            continue

        window = closes[i - bb_period + 1 : i + 1]
        mean = s20[i]
        std = math.sqrt(sum((x - mean) ** 2 for x in window) / bb_period)
        upper = mean + bb_std * std
        lower = mean - bb_std * std
        dist = sl_atr_mult * a14[i]

        if candles[i - 1].low <= lower and r14[i] < 35.0 and c.close > c.open:
            in_pos = 1
            entry_price = c.close
            entry_date = c.date
            sl = entry_price - dist
            tp = entry_price + dist * rr_target
        elif candles[i - 1].high >= upper and r14[i] > 65.0 and c.close < c.open:
            in_pos = -1
            entry_price = c.close
            entry_date = c.date
            sl = entry_price + dist
            tp = entry_price - dist * rr_target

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
