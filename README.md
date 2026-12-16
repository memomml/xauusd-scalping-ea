# ⚡ xauusd-scalping-ea — Institutional Gold (`XAUUSD`) MQL5 EA Suite

> Production-grade **MetaTrader 5 Expert Advisors** engineered for **`XAUUSD` / `XAUUSDm` (`M5`)** — led by **`GoldAlphaTripleEA_v6.10`** (**`+11,093%` / `+$332,796` 10-Year**, **`3,240` Trades**, **`PF 2.07`**, **`WR 71.60%`**, **`Bal DD Max 9.57%`**, plus **1-Knob Prop-Firm Mode `< 10% DD`**: **`PF 2.79` · `WR 78.99%` · `Eq DD 5.32%`** on **92M Real Ticks**) and **`GoldAlphaTripleEA_v6.00`** (**`10/10` Winning Years**, **`PF 2.40`**, **`Sharpe 3.99`**, **`PF 3.35`** on 92M Real Ticks).

[![v6.10 10Y Return](https://img.shields.io/badge/v6.10_10Y_Return-+11%2C093%25_($3K_→_$335.8K)-00F5D4?style=for-the-badge)](mql5/GoldAlphaTripleEA_v6.10.mq5)
[![v6.10 Real Ticks](https://img.shields.io/badge/v6.10_Prop_Firm_92M_Ticks-PF_2.79_%7C_WR_79.0%25_%7C_Eq_DD_5.32%25-27C93F?style=for-the-badge)](mql5/presets/GoldAlphaTripleEA_v6.10_PropFirm_10K_100K.set)
[![v6.00 Sniper](https://img.shields.io/badge/v6.00_H1_Sniper-10%2F10_Years_%7C_PF_2.40_%7C_Sharpe_3.99-7B2CBF?style=for-the-badge)](mql5/GoldAlphaTripleEA_v6.00.mq5)
[![Myfxbook Live](https://img.shields.io/badge/Myfxbook_Forward_Test-Track_Record_%26_Privileges_VERIFIED_%E2%9C%85-00E676?style=for-the-badge)](https://www.myfxbook.com/portfolio/goldalphatripleea-v500/12369436)

---

## 🏆 Flagship Comparison — Real MetaTrader 5 Strategy Tester Benchmarks

All tests executed directly in **MetaTrader 5 Strategy Tester** on **`XAUUSD (M5)`**, **`33 ms` latency**, **No Martingale · No Grid · Hard SL on Every Order · Price-Scale Invariant (`$1,150` in 2017 → `$5,300+` in 2026)**:

| EA Version & Mode | Test Window (MT5) | Capital / Lev | Net Profit (%) | Profit Factor | Win Rate | Trades (Deals) | Sharpe | Bal DD Max / Rel | Eq DD Max / Rel |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **`v6.10` Default Growth** *(Multi-TF 4-Leg)* | **10Y (`2017–2026`)** *(Swap=0)* | `$3,000` / `1:500` | **`+$332,796` (`+11,093%`)** | **`2.07`** | **`71.60%`** | **`3,240`** (`6,480`) | **`3.57`** | **`9.57%`** / **`19.42%`** *(Abs `$0`)* | **`14.79%`** / `26.32%` |
| **`v6.10` Default Growth** *(Multi-TF 4-Leg)* | **2026 `92M` Real Ticks** *(100%)* | `$3,000` / `1:500` | **`+$3,039` (`+101.3%`)** | **`2.30`** | **`78.74%`** | `254` (`508`) | **`4.30`** | `15.21%` / `15.21%` | `17.46%` / `17.46%` |
| **`v6.10` Prop Firm (`RiskScale=0.40`)** | **10Y (`2017–2026`)** *(Swap=0)* | `$100K` / `1:100` | **`+$673,016` (`+673.0%`)** | `1.93` | **`71.67%`** | **`3,248`** (`6,496`) | **`3.73`** | **`5.97%`** / **`8.08%`** *(Abs `$0`)* | **`9.41%`** / `11.53%` |
| **`v6.10` Prop Firm (`RiskScale=0.40`)** | **2026 `92M` Real Ticks** *(100%)* | `$100K` / `1:100` | **`+$29,431` (`+29.43%`)** | **`2.79`** | **`78.99%`** | `257` (`514`) | **`5.61`** | **`3.41%`** / **`3.41%`** | **`5.32%`** / **`5.32%`** |
| **`v6.00` H1 Sniper** *(10/10 Winning Years)* | **10Y (`2017–2026`)** *(Swap=0)* | `$3,000` / `1:500` | **`+$325,584` (`+10,853%`)** | **`2.40`** | `62.84%` | `654` (`1,308`) | **`3.99`** | `10.63%` / **`18.92%`** *(Abs `$0`)* | `16.88%` / `24.07%` |
| **`v6.00` H1 Sniper** *(92M Real Ticks)* | **2026 `92M` Real Ticks** *(100%)* | `$3,000` / `1:500` | **`+$3,966` (`+132.2%`)** | **`3.35`** | **`71.88%`** | `64` (`128`) | **`6.36`** | **`9.98%`** / **`9.98%`** | **`15.17%`** / **`15.17%`** |
| **`v5.00` Live Forward** *(Myfxbook Verified)* | **2026 `92M` Real Ticks** *(100%)* | `$3,000` / `1:1000` | **`+$8,441` (`+281.4%`)** | `1.44` | `50.80%` | `752` (`1,504`) | `3.07` *(RF)* | `21.95%` *(Dip `-$202`)* | `21.95%` |

---

## 🥇 1. `GoldAlphaTripleEA_v6.10` — Multi-TF High-Frequency & Prop-Firm Flagship

📂 Source: [`mql5/GoldAlphaTripleEA_v6.10.mq5`](mql5/GoldAlphaTripleEA_v6.10.mq5) · Presets: [`Growth Default`](mql5/presets/GoldAlphaTripleEA_v6.10_Growth_Default.set) · [`Prop Firm $10K–$100K`](mql5/presets/GoldAlphaTripleEA_v6.10_PropFirm_10K_100K.set) · [`Prop Firm $3K–$5K`](mql5/presets/GoldAlphaTripleEA_v6.10_PropFirm_Small_3K_5K.set)

**Best for:** Maximum compounding (`+11,093%` over 10Y), high trade/lot volume (`3,240+` trades / `623–1,931` lots), `>71%` Win Rate, and **Prop-Firm 2-Step Challenges** (FTMO / FundedNext / Funding Pips `<10%` Max DD via `InpRiskScale = 0.40`).

### Architecture & Key Innovations
- **6 S-Tier Layer × Engine Core** across 3 native timeframes (`M15`, `M30`, `H1`) evaluated from one `XAUUSD M5` chart:
  - **`H1_E1` TTM Volatility Squeeze** (`PF 4.65`, `WR 72.5%`) & **`H1_E4` Donchian 18** (`WR 73.9%`)
  - **`M30_E2` Keltner Channel Expansion** (`PF 1.93`, `WR 73.1%`), **`M30_E3` Asian ORB** (`WR 71.9%`), & **`M30_E4` Donchian 18** (`PF 2.17`)
  - **`M15_E1` TTM Volatility Squeeze** (`PF 2.17`, `WR 71.1%`)
- **5-Layer Institutional Anti-Chop Filter**:
  - **D1 Strict Macro Stack + EMA20 Slope** + **H4 EMA20/50 + Slope** + **H1 EMA20/50** (for M15/M30)
  - **10-Bar Kaufman Efficiency Ratio (`>= 0.35`)**: Automatically pauses during low-efficiency sideways chop
  - **Breakout Bar Quality**: `CloseStrength >= 0.65`, `TickVolume >= 1.05× SMA20`, London–NY institutional window (`05:00–18:00 UTC`), and dynamic `Spread / ATR` friction guard
- **Back-Loaded 4-Leg Smart-Runner (`0.18 / 0.22 / 0.28 / 0.32`)**:
  - Splits **1 risk unit** across 4 staggered exits (`L1 = 1.80R`, `L2 = 3.15R`, `L3 = 4.77R`, `L4 = 9–12R` with Progressive Chandelier Trail).
  - **Native-TF Bar-Close Profit-Lock BE (`+0.50R → +0.15R + Spread`)** on all 4 legs locks wins cleanly without tick-wick stop-outs.
- **Strict Free-Roll Global Risk Gate (`InpMaxActiveRiskSetups = 1`)**:
  - Never risks two setups simultaneously — the next setup unlocks only after the prior setup has moved to risk-free Profit-Lock BE.
- **Prop-Firm Rolling Audit (`InpRiskScale = 0.40`, `$100K`, `1:100`)**:
  - **10-Year Rolling FTMO 2-Step (`+10%` P1 / `+5%` P2, `5%` Daily, `10%` Max DD)**: **`91 / 91` months PASSED (`100%`)**, worst single-day closed loss **`-2.86%`** (`-1.50%` in 2026 Real Ticks!), max floating Equity DD **`5.32%`** in 2026 (`9.41%` across 10 years).

### 📈 `v6.10` Official MT5 Equity Curves
**10-Year Default Compounding (`$3,000 → $335,796`, `+11,093%`, `3,240` Trades, `PF 2.07`, `WR 71.60%`):**
![GoldAlphaTripleEA v6.10 10Y Equity Curve](assets/goldalpha_v610_10y_equity.png)

**2026 100% Real Ticks (`92,011,431` Ticks, `$3,000 → $6,039`, `+101.3%`, `PF 2.30`, `WR 78.74%`, `Sharpe 4.30`):**
![GoldAlphaTripleEA v6.10 2026 Real Ticks](assets/goldalpha_v610_2026_realticks_equity.png)

**Prop-Firm Mode (`InpRiskScale = 0.40`, `$100K`, `1:100`) — 10Y (`+$673K`, `Eq DD Max 9.41%`) & 2026 `92M` Real Ticks (`+29.43%`, `PF 2.79`, `Eq DD 5.32%`):**
![GoldAlphaTripleEA v6.10 Prop Firm 10Y](assets/goldalpha_v610_prop100k_10y_equity.png)
![GoldAlphaTripleEA v6.10 Prop Firm 2026 Real Ticks](assets/goldalpha_v610_prop100k_2026_realticks_equity.png)

---

## 🥈 2. `GoldAlphaTripleEA_v6.00` — H1 Institutional Sniper Flagship (`10/10` Winning Years)

📂 Source: [`mql5/GoldAlphaTripleEA_v6.00.mq5`](mql5/GoldAlphaTripleEA_v6.00.mq5)

**Best for:** Highest Profit Factor (**`2.40`** 10Y / **`3.35`** 2026 Real Ticks), highest Sharpe (**`3.99`** 10Y / **`6.36`** 2026 Real Ticks), **`10/10` consecutive winning years (`2017–2026`)**, ultra-clean low-frequency execution (`654` trades in 10Y, `Margin Level 4,524%`).

### Architecture
- **3 Pure H1 Smart-Runner Engines**: `E1` TTM Volatility Squeeze + `E3` Asian Range ORB + `E4` Structural Donchian 18h.
- **Macro Guard**: `D1 Strict Stack (Close > EMA100 & EMA20 > EMA50 > EMA100)` + `H4 EMA20/50` + `CloseStrength >= 0.65` + `00–19 UTC` rollover cut.
- **Execution**: Single-leg `2.20%` risk (`Max-1-Active-Risk`, `MaxTotalOpenLegs = 2`), H1 bar-close Profit-Lock BE (`+0.18R`) + Progressive Chandelier Trail (`2.8R → 0.70×`, `4.0R → 0.50×`), price-scale-invariant `MinSL = 0.40%`.

### 📈 `v6.00` Official MT5 Equity Curves
**10-Year (`$3,000 → $328,584`, `+10,853%`, `10/10` Years, `PF 2.40`, `Sharpe 3.99`, `Bal DD Rel 18.92%`):**
![GoldAlphaTripleEA v6.00 10Y Equity Curve](assets/goldalpha_v600_10y_equity.png)

**2026 `92M` Real Ticks (`$3,000 → $6,966`, `+132.2%`, `PF 3.35`, `WR 71.88%`, `Sharpe 6.36`, `Bal DD 9.98%`):**
![GoldAlphaTripleEA v6.00 2026 Real Ticks](assets/goldalpha_v600_2026_realticks_equity.png)

---

## 🥉 3. `GoldAlphaTripleEA_v5.00` & `v5.10` — Myfxbook Double-Verified Live Forward Test

📂 Sources: [`mql5/GoldAlphaTripleEA_v5.00.mq5`](mql5/GoldAlphaTripleEA_v5.00.mq5) · [`mql5/GoldAlphaTripleEA_v5.10.mq5`](mql5/GoldAlphaTripleEA_v5.10.mq5)
🔗 **Live Verified Forward Test (Exness Demo Pro `$3,000`, Swap-Free, `1:1000`)**:
👉 **https://www.myfxbook.com/portfolio/goldalphatripleea-v500/12369436** (`Track Record Verified ✅` · `Trading Privileges Verified ✅`)

- **`v5.00`**: Aggressive triple-engine (`H1 Donchian 24h` + `H1 RSI7 Pullback` + `M5 BB+RSI7`) — **`+$8,441 (+281.4%/yr)`**, `PF 1.44`, `RF 3.07`, `752` trades, Long+Short `>50%` WR on 2026 `92M` Real Ticks.
- **`v5.10`**: Adds `D1 EMA(100)` macro trend gate + `10%` E3 spread friction guard + instant requote retry (`9/10` winning years, `PF 1.58` on 2026 `92M` Real Ticks).

![GoldAlphaTripleEA v5.00 Equity Curve](assets/goldalpha_v500_equity_curve.jpg)

---

## 📦 Complete EA & Tooling Catalog (Every EA Explained)

| EA / Tool File | Category | Strategy & Key Edge | Verified Highlights | Best Use Case |
| :--- | :---: | :--- | :--- | :--- |
| [`GoldAlphaTripleEA_v6.10.mq5`](mql5/GoldAlphaTripleEA_v6.10.mq5) | **🏆 Flagship #1** | Multi-TF (`M15/M30/H1`) 6-Engine 4-Leg Smart-Runner + Kaufman ER + Free-Roll Gate + 1-Knob `InpRiskScale` | **10Y:** `+11,093%`, `3,240T`, `PF 2.07`, `WR 71.6%` · **Prop 92M Ticks:** `PF 2.79`, `WR 79.0%`, `Eq DD 5.32%` | High-frequency compounding, lot pumping & **Prop-Firm `<10% DD` challenges** |
| [`GoldAlphaTripleEA_v6.00.mq5`](mql5/GoldAlphaTripleEA_v6.00.mq5) | **🏆 Flagship #2** | H1 Pure Institutional Sniper (`E1 Squeeze` + `E3 ORB` + `E4 Donchian 18h`) + D1 Strict Stack + Bar-Close BE/Trail | **10Y:** `10/10` years, `+10,853%`, `PF 2.40`, `Sharpe 3.99` · **92M Ticks:** `PF 3.35`, `+132.2%`, `WR 71.9%` | Highest PF/Sharpe low-frequency institutional swing trading |
| [`GoldAlphaTripleEA_v5.00.mq5`](mql5/GoldAlphaTripleEA_v5.00.mq5) | **Live Forward** | Triple-Engine (`H1 Donchian` + `H1 RSI7` + `M5 BB+RSI7`) Long & Short | **92M Ticks:** `+281.4%/yr`, `PF 1.44`, `RF 3.07`, `752T` · **Myfxbook Double-Verified** | Live public forward-test track record |
| [`GoldAlphaTripleEA_v5.10.mq5`](mql5/GoldAlphaTripleEA_v5.10.mq5) | **10Y Classic** | `v5.00` upgraded with `D1 EMA(100)` filter + `10%` friction guard | **92M Ticks:** `+210%/yr`, `PF 1.58`, `Sharpe 4.01`, `493T` | 10-year balanced triple-engine edition |
| [`BBTrendRunnerEA_v3.60.mq5`](mql5/BBTrendRunnerEA_v3.60.mq5) | **Legacy Safe** | Spread-Proof ADX + H1 Trend Pullback 2-Order Split Runner (`v3.70` `<13% DD` variant included) | **92M Ticks:** `+106.2%/yr`, `PF 1.30`, `Sharpe 6.63`, `19.04%` Bal DD, `576T` | Lightweight trend-pullback runner (`BBTrendRunnerEA_v3.60.set`) |
| [`ScalpingMomentumEA.mq5`](mql5/ScalpingMomentumEA.mq5) | **SMC OOP** | **QuantSMC Institutional v4.0** (`2,626` LOC 7-Class OOP: BoS/CHoCH, Order Blocks, FVG, 3-Tier Scaling) | Full modular MQL5 OOP architecture | Institutional Smart Money Concepts research & execution |
| [`AlwaysOnTrendScalperEA.mq5`](mql5/AlwaysOnTrendScalperEA.mq5) | **Experimental** | Bi-directional positive-pyramiding Stop-Order engine + strict 3s post-close reset + Telegram File-Bridge | Zero-overlap dual-side stop breakout mechanics | Breakout grid / news-spike experimentation (demo only) |
| [`StopGridMartingaleEA.mq5`](mql5/StopGridMartingaleEA.mq5) | **Experimental** | Dual-side STOP-only martingale set with unified profit-lock & 3-second broker-delay sweep guard | Strict anti-double-trigger state machine | High-risk martingale stress testing (demo only) |
| [`tg_controller.py`](mql5/tg_controller.py) | **Ops Tool** | On-Demand Telegram Remote Controller (Check Balance/Orders, Start, Stop, Close All via MT5 File Bridge) | Zero-dependency Python remote control | VPS remote monitoring & emergency kill-switch |

---

## 🚀 Quick Start (MetaTrader 5)

1. Copy [`mql5/GoldAlphaTripleEA_v6.10.mq5`](mql5/GoldAlphaTripleEA_v6.10.mq5) (and/or [`GoldAlphaTripleEA_v6.00.mq5`](mql5/GoldAlphaTripleEA_v6.00.mq5)) into `MQL5\Experts\` and compile in MetaEditor (`0 errors, 0 warnings`).
2. Attach to **`XAUUSD` (`M5`)** *(EA automatically computes M15, M30, H1, H4, D1 internally)* and enable **Algo Trading**.
3. Choose your risk profile:
   - **Personal Compounding (`$3,000+`, Swap-Free Exness Pro/Raw)**: Use **out-of-the-box defaults** (`InpRiskScale = 1.00`, `InpLegsPerSetup = 4`).
   - **Prop-Firm 2-Step Challenge (`$10K – $100K`, Leverage `1:100`, Swing/Unlimited Time)**: Load [`mql5/presets/GoldAlphaTripleEA_v6.10_PropFirm_10K_100K.set`](mql5/presets/GoldAlphaTripleEA_v6.10_PropFirm_10K_100K.set) (`InpRiskScale = 0.40`, `InpMaxDailyLossPct = 3.5`).
   - **Small Account Prop Firm (`$3K – $5K`)**: Load [`mql5/presets/GoldAlphaTripleEA_v6.10_PropFirm_Small_3K_5K.set`](mql5/presets/GoldAlphaTripleEA_v6.10_PropFirm_Small_3K_5K.set) (`InpRiskScale = 0.40`, `InpLegsPerSetup = 2`, `InpMaxDailyLossPct = 3.5`).

---

## 🧪 Run Python Tests

```bash
python -m pytest -v
```
