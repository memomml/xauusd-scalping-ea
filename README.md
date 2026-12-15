# ⚡ xauusd-scalping-ea — Institutional Gold (`XAUUSD`) MQL5 EA Suite

> Production-grade **MetaTrader 5 Expert Advisors** engineered for **`XAUUSD` / `XAUUSDm` (`M5`)** — featuring **`BBTrendRunnerEA v3.60`** (**`+106.2%/yr`**, **Sharpe `6.63`**, **Balance Max DD `19.04%`** on **91.6M Real Ticks / 100% History Quality**), plus **`ScalpingMomentumEA v4.0`**, **`StopGridMartingaleEA v5.0`**, **`AlwaysOnTrendScalperEA v6.0`**, and an on-demand **Telegram Remote Controller**.

![Return](https://img.shields.io/badge/2026_Real_Ticks-+106.2%25_($3k_→_$6.18k)-00E676?style=for-the-badge)
![Sharpe](https://img.shields.io/badge/Sharpe_Ratio-6.63-00F5D4?style=for-the-badge)
![MaxDD](https://img.shields.io/badge/Balance_Max_DD-19.04%25-27C93F?style=for-the-badge)
![Quality](https://img.shields.io/badge/MT5_History_Quality-100%25_(91.6M_Ticks)-7B2CBF?style=for-the-badge)

---

## 🏆 Flagship Showcase: `BBTrendRunnerEA_v3.60` (`XAUUSDm, M5`)

**No Martingale · No Grid · Hard Stop Loss on Every Trade · House-Money Step-Up Compounding**

Tested on **Exness `XAUUSDm` (`M5`)** using **100% Real Ticks (`91,657,983` ticks, full year 2026)** starting from **`$3,000.00`**:

| Metric | **`BBTrendRunnerEA_v3.60`** (Default `Step = $600`) |
| :--- | :--- |
| **Initial Deposit** | `$3,000.00` |
| **Total Net Profit** | **`+$3,186.15` (`+106.2%`/yr)** → Final Balance **`$6,186.15`** |
| **Equity DD Absolute (Below Start)** | **`-$407.89`** (Lowest point `$2,592` — never threatens capital) |
| **Balance Drawdown Maximal** | **`19.04%`** (`$1,175.16`) |
| **Profit Factor** | **`1.30`** |
| **Sharpe Ratio** | **`6.63`** |
| **Recovery Factor** | **`2.05`** |
| **LR Correlation** | **`0.92`** |
| **Margin Level (Minimum)** | **`2,209.23%`** |
| **Total Trades / Win Rate** | **`576` Trades** (`49.48%` WR · Avg Win `+$48.49` vs Avg Loss `-$36.54`) |

### 📈 Equity Curve (`$3,000 → $6,186`, 91.6M Real Ticks)
![BBTrendRunnerEA v3.60 Equity Curve](assets/bbtrend_v360_equity_curve.jpg)

### 📊 MT5 Strategy Tester Full Report (`100%` History Quality)
![BBTrendRunnerEA v3.60 MT5 Backtest Report](assets/bbtrend_v360_backtest_report.jpg)

---

## 🔬 Version Benchmark Matrix (`XAUUSDm, M5` · 91.6M Real Ticks · `$3,000` Start)

| Version | File | Net Profit | Dip Below `$3k` | Balance Max DD | Profit Factor | Sharpe | Recovery | Trades | Best For |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`v3.60` (Default)** | [`BBTrendRunnerEA_v3.60.mq5`](mql5/BBTrendRunnerEA_v3.60.mq5) | **`+$3,186` (`+106%`)** | **`-$407`** | **`19.04%`** | **`1.30`** | **`6.63`** | `2.05` | **`576`** | **Best All-Around Growth + Low DD** |
| **`v3.60` (Smooth `$1200`)** | [`BBTrendRunnerEA_v3.60.mq5`](mql5/BBTrendRunnerEA_v3.60.mq5) | `+$2,572` (`+86%`) | **`-$407`** | `23.48%` | **`1.35`** | **`7.16`** | **`2.61`** | **`580`** | **Highest Sharpe Ratio (`7.16`)** |
| **`v3.70` (Ultra-Safe)** | [`BBTrendRunnerEA_v3.70.mq5`](mql5/BBTrendRunnerEA_v3.70.mq5) | `+$1,092` (`+36%`) | **`-$133`** | **`12.67%`** | `1.25` | `6.88` | `2.22` | `434` | **Ultra-Conservative (`<13%` DD)** |
| **`v3.80` (`0.04` Base)** | [`BBTrendRunnerEA_v3.80.mq5`](mql5/BBTrendRunnerEA_v3.80.mq5) | `+$2,730` (`+91%`) | `-$786` | `27.91%` | `1.28` | `6.44` | `2.44` | `428` | **Higher Fixed Base Lot** |

---

## 🧠 Core Strategy Architecture (`BBTrendRunnerEA_v3.60`)

1. **Multi-Timeframe Trend Alignment**: Requires **H1 Macro EMA(50)** slope alignment + **M5 EMA(9/21/50)** structure + **ADX(14) >= 25** anti-chop filter.
2. **2-Order Split Execution (Spread-Proof for `0.01–0.02` Lots)**:
   - **Leg-1 Scalp (`1.2R`)**: Banks high-probability quick profits (`~49.5%` WR) to fund risk.
   - **Leg-2 Runner (`3.5R`)**: Moves SL to Breakeven at `+1.5R`, then trails loosely at `1.8× ATR` after `+2.2R` to capture big trend legs.
3. **House-Money Step-Up Compounding**: Starts safely at **`0.02` lot/leg** and ONLY scales up (`+0.01` lot every `+$600` profit above starting balance) — never drops below base lot (zero recovery trap!).
4. **Institutional Session & Risk Guards**: Skips Monday chop, blocks NY-open news whipsaw (`12:00–17:00 UTC`), enforces a 2-loss `60`-minute cooldown, and a `5%` daily circuit breaker.

### 🚀 Quick Start (MetaTrader 5)
1. Copy [`mql5/BBTrendRunnerEA_v3.60.mq5`](mql5/BBTrendRunnerEA_v3.60.mq5) into `MQL5\Experts\` and compile in MetaEditor (`0 errors, 0 warnings`).
2. Attach to **`XAUUSDm` (`M5`)** — all winning parameters (`Step = $600`, `Base Lot = 0.02`, `Short-Only`) are baked in as defaults (or load [`mql5/presets/BBTrendRunnerEA_v3.60.set`](mql5/presets/BBTrendRunnerEA_v3.60.set)).

---

## 📦 Complete EA & Tooling Suite in This Repository

| File | Description |
| :--- | :--- |
| [`mql5/BBTrendRunnerEA_v3.60.mq5`](mql5/BBTrendRunnerEA_v3.60.mq5) | **Flagship** Spread-Proof ADX + H1 Trend Pullback 2-Order Split Runner (`+106%/yr`, Sharpe `6.63`) |
| [`mql5/ScalpingMomentumEA.mq5`](mql5/ScalpingMomentumEA.mq5) | **QuantSMC Institutional v4.0** (`2,626` LOC 7-Class OOP SMC/ICT + 3-Tier Scaling) |
| [`mql5/StopGridMartingaleEA.mq5`](mql5/StopGridMartingaleEA.mq5) | Dual-Side STOP-Only Martingale Set with unified profit-lock & strict 3-second post-close delay guard |
| [`mql5/AlwaysOnTrendScalperEA.mq5`](mql5/AlwaysOnTrendScalperEA.mq5) | Bi-Directional Positive Pyramiding Stop-Order Engine + Telegram File-Bridge |
| [`mql5/tg_controller.py`](mql5/tg_controller.py) | On-Demand Telegram Remote Controller (Check Balance/Orders, Start, Stop, Close All) |

---

## 🏛️ `ScalpingMomentumEA v4.0` — 7-Class OOP SMC/ICT Architecture

1. **`CMarketRegimeEngine`** — H1/M15 EMA slopes, ADX `+DI/-DI`, ATR 100-bar percentile rank, Killzone session detector, & 256-slot millisecond tick-velocity ring buffer.
2. **`CInstitutionalPriceAction`** — Dynamic unmitigated Swing Fractals, 3-bar Fair Value Gaps (FVGs), Volume Order Blocks, Stop-Hunt Liquidity Sweeps, Market Structure Shifts (MSS), 50% Equilibrium, & `0–100` Confluence Scoring.
3. **`CRiskAndCapitalManager`** — `GlobalVariable` High-Water Mark persistence, Total/Daily DD circuit breakers, Loss-streak cooldown timer, Spread-to-ATR guard, & Clamped Fractional Kelly + `OrderCalcMargin()` lot sizing.
4. **`CExecutionEngine`** — 5-attempt transient fault retry loop (`REQUOTE`, `PRICE_CHANGED`, `OFF_QUOTES`, `CONTEXT_BUSY`) with `StopsLevel` & `FreezeLevel` validation.
5. **`CTradeManagementEngine`** — Tick-level 3-Tier Scaling (`40%` @ `1.2R` + BE lock, `40%` @ `2.5R` + `+1.2R` lock, `20%` @ `4.0R` ATR Chandelier Runner) + Time-Based Stagnation Exit & Friday Flatten.
6. **`CQuantDashboardHUD`** — Flicker-free Dark Cyber chart HUD (`OBJ_RECTANGLE_LABEL` & `OBJ_LABEL`) with prefix cleanup.
7. **`CTradeJournalLogger`** — Automated CSV deal-out audit trail in `MQL5\Files\`.

## 🧪 Run Python Tests

```bash
python -m pytest -v
```
