# Changelog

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
