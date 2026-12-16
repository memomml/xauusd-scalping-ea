# Changelog

## v7.00 (2026-12-16)
- Added **`GoldAlphaTripleEA_v7.00.mq5`** — Institutional Multi-TF (`M15 + M30 + H1`) **Hybrid Expansion + E5 Dynamic EMA20 Value Pullback Reclaim** Gold EA with Weekly (`W1`) Macro Alignment, Anti-Whipsaw Daily Losing-Setup Cap (`InpMaxLossSetupsPerDay = 1`), always-on position management, hardened real-tick execution (`InpSlippagePoints = 350`, 5 retries), optional `InpHigherTFPriority` turbo switch, and 1-knob **`InpRiskScale`** Prop-Firm mode.
  - **10Y Default (`$3,000`, `1:500`, Swap=0)**: **`+$413,363 (+13,779%)`**, **`10/10` winning years**, **`PF 3.00`**, **`Sharpe 5.29`**, **`RF 9.22`**, **`WR 72.64%`**, **`3,640` trades** (`7,280` deals), **Avg Win `+$234.56` > Avg Loss `-$207.63`**, **`Bal DD Abs $0.00 / Max 4.44% / Rel 16.90%`**, **`Eq DD Max 12.36% / Rel 22.19%`**.
  - **2025 H2 OOS (`$3,000`)**: `+$3,937 (+131.2%)`, `PF 3.30`, `Sharpe 7.49`, `WR 82.42%`, `364` trades, `Bal DD 6.41%`.
  - **2026 92M Real Ticks Default (`$3,000`, `33 ms`)**: `+$4,016 (+133.9%)`, `PF 2.39`, `Sharpe 6.24`, `WR 76.19%`, `Bal DD 9.29%`, `Eq DD 13.86%`.
  - **Prop-Firm `$100K` (`1:100`, `InpRiskScale=0.40`)**: `10Y` **`+$715,271 (+715.3%)`**, **`PF 2.63`**, **`Sharpe 5.47`**, **`RF 17.87`**, **all 4 DDs `<10%`** (`Bal 7.06%`, `Eq Max 5.20%`, `Eq Rel 9.70%`), worst day **`-1.63%`**, **`87/87 (100%)`** rolling FTMO pass rate · `2026 92M Real Ticks`: **`+$34,183 (+34.18%)`**, **`PF 3.36`**, **`Sharpe 7.79`**, **`Bal DD 2.82%`**, **`Eq DD 5.60%`**.
  - **Prop-Firm Small `$3,000` (`InpRiskScale=0.40`, `1-Leg`)**: `10Y` `+$18,523 (+617.4%)`, **`PF 2.62`**, **`Sharpe 6.01`**, **`RF 20.60`**, **all 4 DDs `<10%`** (`Bal 7.56%`, `Eq Rel 9.84%`), **`90/90 (100%)`** rolling FTMO pass rate.
  - **4-Pillar Anti-Overfitting Torture Test PASSED**: `±18%` parameter perturbation (`PF 2.17–2.20`, `9–10/10` yrs), equal-weight zero-tuning (`PF 2.26`, `Sharpe 4.49`), `150 ms` 92M Real Ticks (`PF 2.08`), Real Overnight Swap ON (`10Y +$641,303`, `PF 2.56`, `10/10` yrs; `2026 150ms + Swap`: `PF 3.25`, `Eq DD 4.94%`), Top-30 outlier removal (`PF 1.47`), and 10,000-run setup-level Monte Carlo.
- Added verified `v7.00` MT5 equity curves in `assets/` and 4 ready-to-load `.set` presets in `mql5/presets/`.

## v6.10 (2026-12-16)
- Added **`GoldAlphaTripleEA_v6.10.mq5`** — High-Frequency Multi-TF (`M15 + M30 + H1`) 4-Leg Smart-Runner Gold EA with Kaufman Efficiency Ratio (`>= 0.35`), D1/H4 EMA20 slope alignment, strict Free-Roll Global Risk Gate (`MaxActiveRiskSetups = 1`), and 1-knob **`InpRiskScale`** Prop-Firm mode (`0.40`).
  - **10Y Default (`$3,000`)**: `+$332,796 (+11,093%)`, `3,240` trades (`623.2` lots), `PF 2.07`, `WR 71.60%`, `Sharpe 3.57`, `Bal DD Max 9.57% / Rel 19.42%`, `Bal DD Abs $0.00`.
  - **2026 92M Real Ticks Default (`$3,000`)**: `+$3,039 (+101.3%)`, `PF 2.30`, `WR 78.74%`, `Sharpe 4.30`, `Eq DD 17.46%`.
  - **Prop-Firm Mode (`InpRiskScale=0.40`, `$100K`, `1:100`)**: `2026 92M Real Ticks`: `+29.43%`, `PF 2.79`, `WR 78.99%`, `Sharpe 5.61`, **`Bal DD 3.41%`**, **`Eq DD 5.32%`** | `10Y`: `+673.0%`, `3,248` trades, `Eq DD Max 9.41%`, `91/91 (100%)` rolling FTMO 2-Step Phase 1 pass rate.
- Added **`GoldAlphaTripleEA_v6.00.mq5`** — H1 Institutional Sniper Flagship (`10/10` winning years `2017–2026`, `+$325,584 (+10,853%)`, `PF 2.40`, `WR 62.84%`, `Sharpe 3.99`, `Bal DD Abs $0.00`, `Bal DD Max 10.63% / Rel 18.92%`; `2026 92M Real Ticks`: `+132.2%`, `PF 3.35`, `WR 71.88%`, `Sharpe 6.36`).
- Added official MT5 equity curve charts in `assets/` and ready-to-load `.set` presets in `mql5/presets/`.

## v5.10 / v5.00 (2026-12-16)
- Released `GoldAlphaTripleEA_v5.00` (Double-Verified Myfxbook Live Forward Test, `+281.4%/yr` on 92M Real Ticks) and `v5.10` (D1 EMA100 macro filter).

## v1.0.0 (2026-11-28)
- Initial production release & CI verification.
