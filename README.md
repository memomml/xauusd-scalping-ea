# ⚡ xauusd-scalping-ea — QuantSMC Institutional v4.0 (`2,626` Lines MQL5 OOP)

> Production-grade **MetaTrader 5 M1/M5 Smart Money Concepts (SMC) & Microstructure Scalping Expert Advisor** (`mql5/ScalpingMomentumEA.mq5`) + Python Multi-Regime Backtesting Suite.

![MQL5](https://img.shields.io/badge/MetaTrader_5-2%2C626_LOC_OOP_EA-00F5D4?style=for-the-badge)
![Architecture](https://img.shields.io/badge/Architecture-7--Class_OOP-7B2CBF?style=for-the-badge)
![Scaling](https://img.shields.io/badge/Scaling-3--Tier_(1.2R_%7C_2.5R_%7C_4.0R)-27C93F?style=for-the-badge)

## 🏛️ 7-Class Object-Oriented Architecture (`mql5/ScalpingMomentumEA.mq5`)

1. **`CMarketRegimeEngine`** — H1/M15 EMA slopes, ADX `+DI/-DI`, ATR 100-bar percentile rank, Killzone session detector, & 256-slot millisecond tick-velocity ring buffer.
2. **`CInstitutionalPriceAction`** — Dynamic unmitigated Swing Fractals, 3-bar Fair Value Gaps (FVGs), Volume Order Blocks, Stop-Hunt Liquidity Sweeps, Market Structure Shifts (MSS), 50% Equilibrium, & `0–100` Confluence Scoring.
3. **`CRiskAndCapitalManager`** — `GlobalVariable` High-Water Mark persistence, Total/Daily DD circuit breakers, Loss-streak cooldown timer, Spread-to-ATR guard, & Clamped Fractional Kelly + `OrderCalcMargin()` lot sizing.
4. **`CExecutionEngine`** — 5-attempt transient fault retry loop (`REQUOTE`, `PRICE_CHANGED`, `OFF_QUOTES`, `CONTEXT_BUSY`) with `StopsLevel` & `FreezeLevel` validation.
5. **`CTradeManagementEngine`** — Tick-level 3-Tier Scaling (`40%` @ `1.2R` + BE lock, `40%` @ `2.5R` + `+1.2R` lock, `20%` @ `4.0R` ATR Chandelier Runner) + Time-Based Stagnation Exit & Friday Flatten.
6. **`CQuantDashboardHUD`** — Flicker-free Dark Cyber chart HUD (`OBJ_RECTANGLE_LABEL` & `OBJ_LABEL`) with prefix cleanup.
7. **`CTradeJournalLogger`** — Automated CSV deal-out audit trail in `MQL5\Files\`.

## 📊 Multi-Timeframe & Multi-Regime Real `XAUUSD` Backtests (`MinConfluenceScore = 80`)

| Timeframe | Bars | Trades | Win Rate | Profit Factor | Net Return (`1%` Risk) | Max DD |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **TradingView `OANDA:XAUUSD` `15m`** | `Sep–Nov 2026` | **`100`** | **`61.00%`** | **`1.736`** | **`+10.96%` (`+$109.56`)** | **`3.33%`** |
| **`M5` Python (60 Days)** | `13,527` | `131` | `48.09%` | **`1.22`** | **`+14.41%`** | `8.65%` |
| **`M15` (60 Days)** | `4,523` | `60` | **`51.67%`** | **`1.19`** | **`+4.87%`** | `7.23%` |
| **`D1` (5 Years, Score 80)** | `1,258` | `29` | `44.83%` | **`1.29`** | **`+4.06%`** | `3.94%` |
| **`D1` (5 Years, Score 85)** | `1,258` | `15` | **`60.00%`** | **`2.56`** | **`+8.20%`** | **`1.99%`** |

## 🧪 Run Tests

```bash
python -m pytest -v
```
