# ⚡ xauusd-scalping-ea — Institutional Gold (`XAUUSD`) MQL5 EA Suite

> Production-grade **MetaTrader 5 Expert Advisors** engineered for **`XAUUSD` / `XAUUSDm` (`M5`)** — led by **`GoldAlphaTripleEA_v5.00`** (**`+281.4%/yr`**, **`$3,000 → $11,441`**, **PF `1.44`**, **Recovery Factor `3.07`**, **`752` Trades**, **Long+Short >50% WR** on **92,007,088 Real Ticks / 100% History Quality**) with a **Double-Verified Live Forward Test on Myfxbook**.

[![Myfxbook Live](https://img.shields.io/badge/Myfxbook_Forward_Test-Track_Record_%26_Privileges_VERIFIED_%E2%9C%85-00E676?style=for-the-badge)](https://www.myfxbook.com/portfolio/goldalphatripleea-v500/12369436)
![Return](https://img.shields.io/badge/2026_Real_Ticks-+281.4%25_($3k_→_$11.4k)-00F5D4?style=for-the-badge)
![PF](https://img.shields.io/badge/Profit_Factor-1.44_%7C_RF_3.07-27C93F?style=for-the-badge)
![Quality](https://img.shields.io/badge/MT5_History_Quality-100%25_(92M_Ticks)-7B2CBF?style=for-the-badge)

---

## 🏆 Flagship Showcase: `GoldAlphaTripleEA_v5.00` (`XAUUSD / XAUUSDm, M5`)

**All-Weather Triple-Engine Portfolio · Long & Short · No Martingale · Hard SL on Every Trade · Price-Scale Invariant**

🔗 **Live Verified Forward Test (Exness Demo Pro `$3,000`, Swap-Free, `1:1000`)**:
👉 **https://www.myfxbook.com/portfolio/goldalphatripleea-v500/12369436** (`Track Record Verified ✅` · `Trading Privileges Verified ✅`)

Tested on **Exness `XAUUSDm` (`M5`)** using **100% Real Ticks (`92,007,088` ticks, full year 2026)** starting from **`$3,000.00`**:

| Metric | **`GoldAlphaTripleEA_v5.00`** | `BBTrendRunnerEA_v3.60` |
| :--- | :---: | :---: |
| **Initial Deposit** | **`$3,000.00`** | `$3,000.00` |
| **Total Net Profit** | **`+$8,441.05` (`+281.4%`/yr → `$11,441.05`)** | `+$3,186.15` (`+106.2%`/yr) |
| **Balance DD Absolute (Below `$3k`)** | **`-$156.26`** (`5.2%` of capital!) | `-$356.49` |
| **Equity DD Absolute (Below `$3k`)** | **`-$202.54`** (`6.75%` of capital!) | `-$407.89` |
| **Balance Drawdown Maximal / Relative** | **`21.95%`** | `19.04%` / `25.40%` |
| **Profit Factor** | **`1.44`** | `1.30` |
| **Recovery Factor** | **`3.07`** | `2.05` |
| **Expected Payoff / Trade** | **`$11.22`** | `$5.53` |
| **Minimum Margin Level** | **`3,555.62%`** | `2,209.23%` |
| **Total Trades (Lot Pumping)** | **`752` Trades** (`1,504` Deals) | `576` Trades |
| **Win Rate (Long & Short)** | **`50.80%`** (**Short `51.18%`** · **Long `50.30%`**) | `49.48%` (Short Only) |
| **Average Win vs Average Loss** | **`+$71.91` vs `-$51.43` (`1.40:1` RR)** | `+$48.49` vs `-$36.54` |

### 📈 Equity Curve (`$3,000 → $11,441`, 92M Real Ticks)
![GoldAlphaTripleEA v5.00 Equity Curve](assets/goldalpha_v500_equity_curve.jpg)

### 📊 MT5 Strategy Tester Full Report (`100%` History Quality)
![GoldAlphaTripleEA v5.00 MT5 Backtest Report](assets/goldalpha_v500_backtest_report.jpg)

---

## 🧠 Triple-Engine Portfolio Architecture (`GoldAlphaTripleEA_v5.00`)

1. **Engine 1 — H1 Donchian 24-Hour Breakout + H4 Trend (`EMA20/50`)**:
   - Captures major multi-day bull & bear trends using a **2-Leg Split Runner** (`Leg-1 = 1.5R` bank + `Leg-2 = 8.0R` fat-tail Chandelier ATR trailing runner).
2. **Engine 2 — H1 RSI(7) Extreme Pullback Reclaim + H4 Trend**:
   - Uncorrelated counter-chop stabilizer that buys oversold dips (`RSI7 < 28`) in H4 uptrends and sells overbought pops (`RSI7 > 72`) in H4 downtrends.
3. **Engine 3 — M5 Bollinger Band `(20, 2.0)` + RSI(7) Pullback + H1/H4 Alignment**:
   - High-frequency London/NY (`07:00–20:00 UTC`) spread-proof alpha engine guarded by a **Spread-to-ATR Friction Filter (`Spread <= 15% ATR`)** that automatically pauses during dead low-ATR regimes.
4. **Institutional Risk & Capital Engine**:
   - **1.0% Risk per Setup** (`0.5%` per leg, `OrderCalcMargin()` validated, `0.15` max lot cap on `$3k`), **Hard Stop Loss on every order**, **5% daily circuit breaker**, and **100% price-scale invariant** ATR stops.

### 🚀 Quick Start (MetaTrader 5)
1. Copy [`mql5/GoldAlphaTripleEA_v5.00.mq5`](mql5/GoldAlphaTripleEA_v5.00.mq5) into `MQL5\Experts\` and compile in MetaEditor (`0 errors, 0 warnings`).
2. Recommended Broker Account: **Exness `Pro` or `Raw Spread` (MT5 Hedge, Extended Swap-Free)**.
3. Attach to **`XAUUSD` (`M5`)** with default inputs and enable **Algo Trading**.

---

## 🔬 Full Strategy Evolution Benchmark (`XAUUSDm, M5` · 92M Real Ticks · `$3,000` Start)

| Version | File | Net Profit | Dip Below `$3k` | Balance Max DD | Profit Factor | Recovery | Trades | Notes |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`v5.00` (Flagship)** | [`GoldAlphaTripleEA_v5.00.mq5`](mql5/GoldAlphaTripleEA_v5.00.mq5) | **`+$8,441` (`+281%`)** | **`-$202`** | `21.95%` | **`1.44`** | **`3.07`** | **`752`** | **Triple-Engine Long+Short · Myfxbook Verified** |
| **`v3.60` (Turbo)** | [`BBTrendRunnerEA_v3.60.mq5`](mql5/BBTrendRunnerEA_v3.60.mq5) | `+$3,186` (`+106%`) | `-$407` | **`19.04%`** | `1.30` | `2.05` | `576` | Short-Only · Sharpe `6.63` |
| **`v3.70` (Safe)** | [`BBTrendRunnerEA_v3.70.mq5`](mql5/BBTrendRunnerEA_v3.70.mq5) | `+$1,092` (`+36%`) | **`-$133`** | **`12.67%`** | `1.25` | `2.22` | `434` | Ultra-Conservative `<13%` DD |
| **`v3.80` (`0.04`)** | [`BBTrendRunnerEA_v3.80.mq5`](mql5/BBTrendRunnerEA_v3.80.mq5) | `+$2,730` (`+91%`) | `-$786` | `27.91%` | `1.28` | `2.44` | `428` | Higher Fixed Base Lot |

---

## 📦 Complete EA & Tooling Suite in This Repository

| File | Description |
| :--- | :--- |
| [`mql5/GoldAlphaTripleEA_v5.00.mq5`](mql5/GoldAlphaTripleEA_v5.00.mq5) | **Flagship** All-Weather Triple-Engine Gold EA (`+281.4%/yr`, PF `1.44`, RF `3.07`, Myfxbook Verified) |
| [`mql5/GoldAlphaTripleEA_v5.10.mq5`](mql5/GoldAlphaTripleEA_v5.10.mq5) | **10-Year D1-Filtered Edition** (`D1 EMA(100)` + `10%` E3 Friction Guard + Instant Requote Retry · `9/10` Winning Years, PF `1.49–1.54`) |
| [`mql5/BBTrendRunnerEA_v3.60.mq5`](mql5/BBTrendRunnerEA_v3.60.mq5) | Spread-Proof ADX + H1 Trend Pullback 2-Order Split Runner (`+106%/yr`, Sharpe `6.63`) |
| [`mql5/ScalpingMomentumEA.mq5`](mql5/ScalpingMomentumEA.mq5) | **QuantSMC Institutional v4.0** (`2,626` LOC 7-Class OOP SMC/ICT + 3-Tier Scaling) |
| [`mql5/StopGridMartingaleEA.mq5`](mql5/StopGridMartingaleEA.mq5) | Dual-Side STOP-Only Martingale Set with unified profit-lock & strict 3-second post-close delay guard |
| [`mql5/AlwaysOnTrendScalperEA.mq5`](mql5/AlwaysOnTrendScalperEA.mq5) | Bi-Directional Positive Pyramiding Stop-Order Engine + Telegram File-Bridge |
| [`mql5/tg_controller.py`](mql5/tg_controller.py) | On-Demand Telegram Remote Controller (Check Balance/Orders, Start, Stop, Close All) |

---

## 🧪 Run Python Tests

```bash
python -m pytest -v
```
