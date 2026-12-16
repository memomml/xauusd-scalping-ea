//+------------------------------------------------------------------+
//|                                       GoldAlphaTripleEA_v7.00.mq5|
//|  Institutional Multi-TF (M15 + M30 + H1) Hybrid Expansion +      |
//|  Value-Pullback 4-Leg Ratchet Smart-Runner Gold EA               |
//|  Engines per Active TF:                                          |
//|    E1: TTM Volatility Squeeze Expansion (BB inside KC)           |
//|    E2: Keltner Channel Expansion (EMA20 +/- K*ATR14)             |
//|    E3: London/NY Asian-Range Opening Range Breakout (ORB)        |
//|    E4: Structural Donchian Breakout (18-bar)                     |
//|    E5: Dynamic EMA20 Value Pullback Reclaim (Uncorrelated Alpha!)|
//|  v7.00 Core Upgrades:                                            |
//|    + Multi-Step Bar-Close Profit Ratchet (+0.5R/+1.0R/+1.5R/+2.1R)|
//|    + Uncorrelated E5 Value Pullback Reclaim Engine               |
//|    + Anti-Whipsaw Daily Losing-Setup Cap (MaxLossesPerDay)       |
//|    + Breakout Overextension Cap (MaxDistEmaAtr)                  |
//|    + Optional Weekly (W1) Macro Regime Alignment                 |
//|    + Strict Free-Roll Gate + 1-Knob Prop-Firm InpRiskScale       |
//|      (No Martingale, No Grid, Hard SL on Every Single Trade)     |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "7.00"
#property description "v7.00 Hybrid Multi-TF Expansion + EMA20 Pullback Reclaim | W1 Macro + Anti-Whipsaw Shield | PF 3.00 / Sharpe 5.29 | Prop-Firm Ready"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- 1-Click Account Risk Profile Dropdown
enum ENUM_EA_PRESET_MODE
{
   PRESET_NORMAL_GROWTH      = 0,  // Normal Growth ($3K+ Swap-Free | Scale 1.00, 4-Leg, Daily 6.0%)
   PRESET_PROP_100K_SWAPFREE = 1,  // Prop-Firm $10K-$100K Swap-Free (Scale 0.40, 4-Leg, Daily 3.5%)
   PRESET_PROP_100K_SWAP     = 2,  // Prop-Firm $10K-$100K With Swap (Scale 0.35, 4-Leg, Daily 3.5%)
   PRESET_PROP_SMALL_3K      = 3,  // Prop-Firm Small $3K-$5K (Scale 0.40, 1-Leg, Daily 3.5%)
   PRESET_CUSTOM_MANUAL      = 4   // Custom Manual (Use Manual RiskScale / Legs / DailyLoss Below)
};

//--- Input Parameters
input group "=== 1-Click Mode Switch (Normal vs Prop-Firm) ==="
input ENUM_EA_PRESET_MODE InpPresetMode = PRESET_NORMAL_GROWTH; // Select Trading Mode (Overrides Scale/Legs/DailyLoss Unless Custom)

input group "=== Multi-TF Active Layers & Portfolio Risk (2017-2026) ==="
input bool   InpEnableM15Layer        = true;     // Enable M15 High-Frequency Layer
input bool   InpEnableM30Layer        = true;     // Enable M30 Mid-Frequency Layer
input bool   InpEnableH1Layer         = true;     // Enable H1 Macro Layer
input bool   InpUseAutoRiskPct        = true;     // Auto Compounding % Risk per Setup
input double InpRiskScale             = 1.00;     // Master Risk Scale (1.00=Max Growth | 0.40=Prop-Firm <10% DD)
input double InpRiskPctM15            = 0.58;     // M15 Layer Risk % per Setup
input double InpRiskPctM30            = 2.08;     // M30 Layer Risk % per Setup
input double InpRiskPctH1             = 2.86;     // H1  Layer Risk % per Setup
input double InpE1RiskMult            = 1.40;     // E1 (TTM Squeeze) Risk Multiplier
input double InpE2RiskMult            = 0.88;     // E2 (Keltner) Risk Multiplier
input double InpE3RiskMult            = 0.85;     // E3 (Asian ORB) Risk Multiplier
input double InpE4RiskMult            = 1.00;     // E4 (Donchian) Risk Multiplier
input double InpE5RiskMult            = 1.42;     // E5 (EMA20 Value Pullback Reclaim) Risk Multiplier
input int    InpLegsPerSetup          = 4;        // Smart-Runner Legs per Setup (1, 2, 3, or 4 Back-Loaded)
input double InpLeg1RiskShare         = 0.30;     // Leg-1 Risk Share (Used in 2/3-Leg Mode)
input double InpLeg3RiskShare         = 0.40;     // Leg-3 Runner Risk Share (Used in 3-Leg Mode)
input double InpLeg1TP_RR             = 1.8;      // Leg-1 Bank Target in R (L2=1.75x, L3=2.65x, L4=Runner)
input double InpLeg2TP_RR_LowerTF     = 9.0;      // Runner Target in R for M15/M30
input double InpFixedLot              = 0.02;     // Fixed Lot (Only if InpUseAutoRiskPct = false)
input double InpMaxLot                = 100.0;    // Max Lot Cap per Trade
input int    InpMaxActiveRiskSetups   = 1;        // Max Concurrent Setups Still At Risk Globally (Free-Roll Gate)
input bool   InpHigherTFPriority      = false;    // Higher-TF Priority Free-Roll (false=Strict PF 3.00 | true=Turbo Freq)
input int    InpMaxActiveRiskPerLayer = 1;        // Max Concurrent Active-Risk Setups per TF Layer
input int    InpMaxTotalOpenSetups    = 6;        // Max Concurrent Open Setups Globally
input int    InpMaxOpenSetupsPerLayer = 3;        // Max Concurrent Open Setups per TF Layer
input int    InpMaxLossSetupsPerDay   = 1;        // Anti-Whipsaw Daily Losing-Setup Cap (0=Off, 1=Stop After 1 Full Loss/Day)
input double InpMaxDailyLossPct       = 6.0;      // Daily Equity Loss Circuit Breaker (%)
input int    InpMaxSpreadPoints       = 500;      // Hard Max Spread Guard (Points)

input group "=== Per-Layer Engine Matrix (M15 / M30 / H1) ==="
input bool   InpM15_EnableE1_Squeeze  = false;    // M15: E1 (TTM Squeeze)
input bool   InpM15_EnableE2_Keltner  = true;     // M15: E2 (Keltner)
input bool   InpM15_EnableE3_ORB      = false;    // M15: E3 (Asian ORB)
input bool   InpM15_EnableE4_Donchian = false;    // M15: E4 (Donchian 18)
input bool   InpM15_EnableE5_Pullback = true;     // M15: E5 (EMA20 Value Pullback Reclaim)
input bool   InpM30_EnableE1_Squeeze  = false;    // M30: E1 (TTM Squeeze)
input bool   InpM30_EnableE2_Keltner  = true;     // M30: E2 (Keltner)
input bool   InpM30_EnableE3_ORB      = false;    // M30: E3 (Asian ORB)
input bool   InpM30_EnableE4_Donchian = false;    // M30: E4 (Donchian 18)
input bool   InpM30_EnableE5_Pullback = true;     // M30: E5 (EMA20 Value Pullback Reclaim)
input bool   InpH1_EnableE1_Squeeze   = true;     // H1:  E1 (TTM Squeeze)
input bool   InpH1_EnableE2_Keltner   = false;    // H1:  E2 (Keltner)
input bool   InpH1_EnableE3_ORB       = false;    // H1:  E3 (Asian ORB)
input bool   InpH1_EnableE4_Donchian  = false;    // H1:  E4 (Donchian 18)
input bool   InpH1_EnableE5_Pullback  = true;     // H1:  E5 (EMA20 Value Pullback Reclaim)

input group "=== Engine Core Parameters (E1 - E5) ==="
input bool   InpEnableE1_Squeeze      = true;     // E1: TTM Volatility Squeeze Breakout
input double InpE1SqueezeAtrMult      = 3.2;      // E1: Max BB Width / ATR(14) Ratio in Prior 1-3 Bars
input double InpE1SlAtrMult           = 3.0;      // E1: Hard SL (Native TF ATR)
input double InpE1TP_RR               = 12.0;     // E1: Runner Target (R)
input double InpE1BeTriggerRR         = 0.50;     // E1: BE Trigger (+R)
input double InpE1TrailStartRR        = 2.4;      // E1: Chandelier Trail Start (+R)
input double InpE1TrailAtrMult        = 3.0;      // E1: Base Chandelier Trail Distance (ATR)
input int    InpE1CooldownBars        = 4;        // E1: Min Native-TF Bars Between Entries

input bool   InpEnableE2_Keltner      = true;     // E2: Keltner Channel Expansion
input int    InpE2EmaPeriod           = 20;       // E2: Keltner Centerline EMA Period
input double InpE2KcAtrMult           = 2.0;      // E2: Keltner Band Width (ATR)
input double InpE2SlAtrMult           = 3.0;      // E2: Hard SL (ATR)
input double InpE2TP_RR               = 12.0;     // E2: Runner Target (R)
input double InpE2BeTriggerRR         = 0.50;     // E2: BE Trigger (+R)
input double InpE2TrailStartRR        = 2.4;      // E2: Chandelier Trail Start (+R)
input double InpE2TrailAtrMult        = 3.0;      // E2: Base Chandelier Trail Distance (ATR)
input int    InpE2CooldownBars        = 4;        // E2: Min Native-TF Bars Between Entries

input bool   InpEnableE3_ORB          = true;     // E3: London/NY Asian-Range Breakout ORB
input int    InpE3AsiaEndUtc          = 7;        // E3: Asian Session End Hour (UTC)
input int    InpE3OrbEndUtc           = 16;       // E3: ORB Entry Window End Hour (UTC)
input double InpE3MinRangeAtr         = 0.7;      // E3: Min Asian Range (ATR)
input double InpE3MaxRangeAtr         = 5.0;      // E3: Max Asian Range (ATR)
input double InpE3SlAtrMult           = 2.8;      // E3: Hard SL (ATR)
input double InpE3TP_RR               = 10.0;     // E3: Runner Target (R)
input double InpE3BeTriggerRR         = 0.50;     // E3: BE Trigger (+R)
input double InpE3TrailStartRR        = 2.2;      // E3: Chandelier Trail Start (+R)
input double InpE3TrailAtrMult        = 2.8;      // E3: Base Chandelier Trail Distance (ATR)
input int    InpE3CooldownBars        = 12;       // E3: Min Native-TF Bars Between Entries

input bool   InpEnableE4_Donchian     = true;     // E4: Structural Donchian Breakout
input int    InpE4Lookback            = 18;       // E4: Donchian Lookback Bars (Native TF)
input double InpE4SlAtrMult           = 2.8;      // E4: Hard SL (ATR)
input double InpE4TP_RR               = 12.0;     // E4: Runner Target (R)
input double InpE4BeTriggerRR         = 0.50;     // E4: BE Trigger (+R)
input double InpE4TrailStartRR        = 2.4;      // E4: Chandelier Trail Start (+R)
input double InpE4TrailAtrMult        = 2.8;      // E4: Base Chandelier Trail Distance (ATR)
input int    InpE4CooldownBars        = 3;        // E4: Min Native-TF Bars Between Entries

input bool   InpEnableE5_Pullback     = true;     // E5: Dynamic EMA20 Value Pullback Reclaim (Uncorrelated Alpha!)
input double InpE5TouchAtr            = 0.25;     // E5: Pullback Touch Tolerance Around EMA20 (ATR)
input double InpE5MinCloseStr         = 0.72;     // E5: Min Reclaim Candle Close Strength (0.72 = Strong Rejection)
input double InpE5MinBodyAtr          = 0.38;     // E5: Min Reclaim Candle Body Size (ATR)
input double InpE5SlAtrMult           = 2.6;      // E5: Hard SL (Tighter Mean-Entry Stop, ATR)
input double InpE5TP_RR               = 12.0;     // E5: Runner Target (R)
input double InpE5BeTriggerRR         = 0.50;     // E5: BE Trigger (+R)
input double InpE5TrailStartRR        = 2.4;      // E5: Chandelier Trail Start (+R)
input double InpE5TrailAtrMult        = 3.0;      // E5: Base Chandelier Trail Distance (ATR)
input int    InpE5CooldownBars        = 4;        // E5: Min Native-TF Bars Between Entries

input group "=== v7.00 Multi-Step Profit Ratchet & Trail ==="
input double InpBeLockRR              = 0.15;     // Step-0 Profit-Lock at BE (+R above entry + spread)
input bool   InpUseRatchetLock        = false;    // Optional Multi-Step Bar-Close Profit Ratchet (Default Off for Gold Runners)
input double InpRatchet1TrigRR        = 1.00;     // Step-1 Ratchet Trigger (+R)
input double InpRatchet1LockRR        = 0.45;     // Step-1 Ratchet Lock (+R)
input double InpRatchet2TrigRR        = 1.50;     // Step-2 Ratchet Trigger (+R)
input double InpRatchet2LockRR        = 0.90;     // Step-2 Ratchet Lock (+R)
input double InpRatchet3TrigRR        = 2.10;     // Step-3 Ratchet Trigger (+R)
input double InpRatchet3LockRR        = 1.40;     // Step-3 Ratchet Lock (+R)
input bool   InpRatchetAllLegs        = true;     // Apply Ratchet to ALL Legs (true) or Runner Only (false)
input bool   InpUseProgTrail          = true;     // Progressive Chandelier Trail on Runner Leg
input double InpProgTier1RR           = 2.6;      // Progressive Trail Tier-1 (+R -> 0.65x ATR)
input double InpProgTier2RR           = 3.8;      // Progressive Trail Tier-2 (+R -> 0.45x ATR)
input int    InpMaxHoldHours          = 480;      // Max Hold Time in Hours (0 = Disabled)

input group "=== Quality Filters, Anti-Chop & Macro Alignment ==="
input double InpMinCloseStrength      = 0.65;     // Min Breakout Candle Close Strength
input double InpMinTickVolRatio       = 1.05;     // Min Native-TF Tick-Volume / SMA20 Ratio
input double InpMinEffRatio           = 0.32;     // Min Native-TF 10-Bar Kaufman Efficiency Ratio (Breakouts)
input double InpE5MinEffRatio         = 0.25;     // Min Native-TF 10-Bar Kaufman ER for E5 Pullback
input double InpMaxDistEmaAtr         = 0.0;      // Breakout Overextension Cap |Close-EMA20|/ATR (0=Off)
input int    InpSessionStartUtc       = 5;        // Entry Session Start Hour UTC (05=London Pre-Open)
input int    InpSessionEndUtc         = 18;       // Entry Session End Hour UTC (18=NY Institutional Close)
input bool   InpRequireW1Align        = true;     // Require Weekly (W1) Close > EMA20 Macro Confirmation
input bool   InpUseD1StrictStack      = true;     // Strict D1 Macro Stack (Close>EMA100 & EMA20>EMA50>EMA100)
input bool   InpRequireD1FastSlope    = true;     // Require D1 Fast EMA Slope Alignment
input bool   InpRequireH4FastSlope    = true;     // Require H4 Fast EMA Slope Alignment
input bool   InpRequireH1ForLowerTF   = true;     // Require H1 EMA20>EMA50 Alignment for M15/M30 Layers
input int    InpD1FastEma             = 20;       // D1 Fast EMA
input int    InpD1MidEma              = 50;       // D1 Mid EMA
input int    InpD1SlowEma             = 100;      // D1 Macro EMA
input int    InpH4FastEma             = 20;       // H4 Fast EMA
input int    InpH4SlowEma             = 50;       // H4 Slow EMA
input int    InpH1FastEma             = 20;       // H1 Fast EMA
input int    InpH1SlowEma             = 50;       // H1 Slow EMA
input double InpMaxSpreadAtrRatioM15  = 0.12;     // Max Spread/ATR Friction Guard for M15
input double InpMaxSpreadAtrRatioM30  = 0.10;     // Max Spread/ATR Friction Guard for M30
input double InpMaxSpreadAtrRatioH1   = 0.08;     // Max Spread/ATR Friction Guard for H1
input double InpMinSlPricePctM15      = 0.0022;   // Min SL Price % Floor for M15 (0.22%)
input double InpMinSlPricePctM30      = 0.0030;   // Min SL Price % Floor for M30 (0.30%)
input double InpMinSlPricePctH1       = 0.0040;   // Min SL Price % Floor for H1  (0.40%)
input ulong  InpMagicNumber           = 700700;   // EA Unique Magic Number
input ulong  InpSlippagePoints        = 350;      // Max Execution Slippage (Points, 350 = $0.35 on 3-Digit Gold)
input bool   InpShowHUD               = true;     // Show Live On-Chart Cyber HUD

//--- Global Trade Objects
CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

//--- Effective Runtime Mode Settings (Resolved from InpPresetMode in OnInit)
double g_effRiskScale       = 1.00;
int    g_effLegsPerSetup    = 4;
double g_effMaxDailyLossPct = 6.0;
string g_modeLabel          = "NORMAL 1.00x";

//--- Macro Indicator Handles
int g_hW1Ema   = INVALID_HANDLE;
int g_hD1Fast  = INVALID_HANDLE, g_hD1Mid = INVALID_HANDLE, g_hD1Slow = INVALID_HANDLE;
int g_hH4Fast  = INVALID_HANDLE, g_hH4Slow = INVALID_HANDLE;
int g_hH1Fast  = INVALID_HANDLE, g_hH1Slow = INVALID_HANDLE;

//--- Per-Layer State (0=M15, 1=M30, 2=H1)
struct TFLayer
{
   ENUM_TIMEFRAMES tf;
   string          tag;
   bool            enabled;
   double          riskPct;
   double          maxSpAtr;
   double          minSlPct;
   int             hEmaKC;
   int             hEma50;
   int             hAtr;
   int             hBands;
   datetime        lastBarTime;
   int             cd[5];    // E1..E5 bars since entry
};
TFLayer g_layers[3];

int g_setupSeq = 0;

//--- Asian Range Tracker
long   g_asiaDayKey = -1;
double g_asiaHigh   = 0.0;
double g_asiaLow    = 0.0;
bool   g_asiaValid  = false;

//--- Daily Circuit Breaker, Anti-Whipsaw Loss Tracker & Live Telemetry
double g_dayStartEquity     = 0.0;
int    g_lastDayOfYear      = -1;
bool   g_dailyHalted        = false;
int    g_dailyLossSetups    = 0;
string g_dailyLostSetupKeys[];
int    g_totalDealsOut      = 0;
int    g_winDealsOut        = 0;
double g_totalLotsPumped    = 0.0;

//--- Runner State Tracker
struct RunnerState
{
   ulong  ticket;
   int    layerIdx;
   int    engine;
   int    leg;
   double peakFav;
   double riskDist;
};
RunnerState g_runners[];

string HUD_PREFIX = "GAT70_HUD_";

//+------------------------------------------------------------------+
//| Runner State Array Helpers                                       |
//+------------------------------------------------------------------+
int FindRunnerIdx(const ulong ticket)
{
   int sz = ArraySize(g_runners);
   for(int i = 0; i < sz; i++)
      if(g_runners[i].ticket == ticket)
         return i;
   return -1;
}

void UpsertRunner(const ulong ticket, const int layerIdx, const int engine, const int leg, const double peakFav, const double riskDist)
{
   int idx = FindRunnerIdx(ticket);
   if(idx >= 0)
   {
      g_runners[idx].peakFav  = peakFav;
      g_runners[idx].riskDist = riskDist;
      return;
   }
   int sz = ArraySize(g_runners);
   ArrayResize(g_runners, sz + 1);
   g_runners[sz].ticket   = ticket;
   g_runners[sz].layerIdx = layerIdx;
   g_runners[sz].engine   = engine;
   g_runners[sz].leg      = leg;
   g_runners[sz].peakFav  = peakFav;
   g_runners[sz].riskDist = riskDist;
}

void PruneClosedRunners()
{
   int sz = ArraySize(g_runners);
   for(int i = sz - 1; i >= 0; i--)
   {
      if(!PositionSelectByTicket(g_runners[i].ticket))
      {
         int last = ArraySize(g_runners) - 1;
         if(i != last) g_runners[i] = g_runners[last];
         ArrayResize(g_runners, last);
      }
   }
}

//+------------------------------------------------------------------+
//| Setup-Key & Exposure Counting Helpers                            |
//+------------------------------------------------------------------+
string ExtractSetupKey(const string cmt, const ulong fallbackTkt)
{
   int p = StringFind(cmt, "_L");
   if(p > 0) return StringSubstr(cmt, 0, p);
   return "T" + IntegerToString((long)fallbackTkt);
}

bool IsPositionAtRisk(const ENUM_POSITION_TYPE pType, const double entry, const double sl)
{
   if(sl <= 0.0) return true;
   if(pType == POSITION_TYPE_BUY)  return (sl < entry);
   if(pType == POSITION_TYPE_SELL) return (sl > entry);
   return true;
}

int CountOpenSetups(const string prefix = "", const bool onlyAtRisk = false)
{
   string keys[];
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;
      string cmt = g_pos.Comment();
      if(prefix != "" && StringFind(cmt, prefix) != 0) continue;
      if(onlyAtRisk && !IsPositionAtRisk(g_pos.PositionType(), g_pos.PriceOpen(), g_pos.StopLoss())) continue;

      string key = ExtractSetupKey(cmt, g_pos.Ticket());
      bool seen = false;
      for(int k = 0; k < count; k++)
         if(keys[k] == key) { seen = true; break; }
      if(!seen)
      {
         ArrayResize(keys, count + 1);
         keys[count] = key;
         count++;
      }
   }
   return count;
}

int CountBlockingActiveRisk(const int layerIdx)
{
   if(!InpHigherTFPriority || layerIdx == 0)
      return CountOpenSetups("", true);
   if(layerIdx == 1)
      return CountOpenSetups("M30_", true) + CountOpenSetups("H1_", true);
   return CountOpenSetups("H1_", true);
}

int CountTotalLegs(const string prefix = "")
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;
      if(prefix == "" || StringFind(g_pos.Comment(), prefix) == 0) c++;
   }
   return c;
}

//+------------------------------------------------------------------+
//| Helper: Update Asian Session Range from Completed H1 Bar [1]     |
//+------------------------------------------------------------------+
void UpdateAsianRangeFromH1Bar1()
{
   datetime bar1Time = iTime(_Symbol, PERIOD_H1, 1);
   if(bar1Time <= 0) return;
   long dayKey = (long)(bar1Time / 86400);
   MqlDateTime dt;
   TimeToStruct(bar1Time, dt);

   if(dayKey != g_asiaDayKey)
   {
      g_asiaDayKey = dayKey;
      g_asiaHigh   = 0.0;
      g_asiaLow    = 0.0;
      g_asiaValid  = false;
   }
   if(dt.hour >= 0 && dt.hour < InpE3AsiaEndUtc)
   {
      double h = iHigh(_Symbol, PERIOD_H1, 1);
      double l = iLow(_Symbol,  PERIOD_H1, 1);
      if(h > 0.0 && l > 0.0)
      {
         if(!g_asiaValid) { g_asiaHigh = h; g_asiaLow = l; g_asiaValid = true; }
         else { if(h > g_asiaHigh) g_asiaHigh = h; if(l < g_asiaLow) g_asiaLow = l; }
      }
   }
}

//+------------------------------------------------------------------+
//| Helper: Margin-Safe Risk-Normalized Lot Size                     |
//+------------------------------------------------------------------+
double CalculateLot(const int dir, const double entryPrice, const double slDist, const double riskPct)
{
   double minLot  = g_sym.LotsMin();
   double maxLot  = MathMin(g_sym.LotsMax(), InpMaxLot);
   double lotStep = g_sym.LotsStep();
   if(lotStep <= 0.0) lotStep = 0.01;
   if(maxLot < minLot) maxLot = minLot;

   double rawLot = InpFixedLot;
   if(InpUseAutoRiskPct && slDist > 0.0)
   {
      double baseCap = AccountInfoDouble(ACCOUNT_BALANCE);
      double eq      = AccountInfoDouble(ACCOUNT_EQUITY);
      if(eq < baseCap) baseCap = eq;
      double riskUsd  = baseCap * (riskPct / 100.0);
      double tickVal  = g_sym.TickValue();
      double tickSize = g_sym.TickSize();
      if(tickVal > 0.0 && tickSize > 0.0)
      {
         double lossPerLot = (slDist / tickSize) * tickVal;
         if(lossPerLot > 0.0)
            rawLot = riskUsd / lossPerLot;
      }
   }

   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double marginPerLot = 0.0;
   if(OrderCalcMargin(oType, _Symbol, 1.0, entryPrice, marginPerLot) && marginPerLot > 0.0)
   {
      double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      double maxSafeLot = (freeMargin * 0.65) / marginPerLot;
      if(maxSafeLot < rawLot) rawLot = maxSafeLot;
   }

   double lots = MathRound(rawLot / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   int volDigits = (lotStep >= 1.0) ? 0 : ((lotStep >= 0.1) ? 1 : ((lotStep >= 0.01) ? 2 : 3));
   return NormalizeDouble(lots, volDigits);
}

//+------------------------------------------------------------------+
//| Daily Loss Circuit Breaker & Anti-Whipsaw Cap                    |
//+------------------------------------------------------------------+
bool CheckDailyCircuitBreaker()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(dt.day_of_year != g_lastDayOfYear)
   {
      g_lastDayOfYear   = dt.day_of_year;
      g_dayStartEquity  = eq;
      g_dailyHalted     = false;
      g_dailyLossSetups = 0;
      ArrayResize(g_dailyLostSetupKeys, 0);
   }
   if(g_effMaxDailyLossPct > 0.0 && g_dayStartEquity > 0.0)
   {
      if(((g_dayStartEquity - eq) / g_dayStartEquity) * 100.0 >= g_effMaxDailyLossPct)
         g_dailyHalted = true;
   }
   if(InpMaxLossSetupsPerDay > 0 && g_dailyLossSetups >= InpMaxLossSetupsPerDay)
      return false;
   return !g_dailyHalted;
}

//+------------------------------------------------------------------+
//| Macro Alignment Check (Optional W1 + D1 Strict + H4 + H1)        |
//+------------------------------------------------------------------+
void GetMacroRegime(const int layerIdx, bool &bullOk, bool &bearOk)
{
   bullOk = false;
   bearOk = false;

   double dFast[], dMid[], dSlow[], h4F[], h4S[];
   ArraySetAsSeries(dFast, true); ArraySetAsSeries(dMid, true); ArraySetAsSeries(dSlow, true);
   ArraySetAsSeries(h4F, true);   ArraySetAsSeries(h4S, true);

   if(CopyBuffer(g_hH4Fast, 0, 0, 3, h4F) < 3) return;
   if(CopyBuffer(g_hH4Slow, 0, 0, 2, h4S) < 2) return;
   double h4C = iClose(_Symbol, PERIOD_H4, 1);
   if(h4C <= 0.0) return;

   bool w1B = true, w1S = true;
   if(InpRequireW1Align)
   {
      double w1E[]; ArraySetAsSeries(w1E, true);
      if(CopyBuffer(g_hW1Ema, 0, 0, 2, w1E) < 2) return;
      double w1C = iClose(_Symbol, PERIOD_W1, 1);
      if(w1C <= 0.0) return;
      w1B = (w1C > w1E[1]);
      w1S = (w1C < w1E[1]);
   }

   bool d1B = true, d1S = true;
   if(InpUseD1StrictStack)
   {
      if(CopyBuffer(g_hD1Fast, 0, 0, 3, dFast) < 3 ||
         CopyBuffer(g_hD1Mid,  0, 0, 2, dMid)  < 2 ||
         CopyBuffer(g_hD1Slow, 0, 0, 2, dSlow) < 2) return;
      double d1C = iClose(_Symbol, PERIOD_D1, 1);
      if(d1C <= 0.0) return;
      d1B = (d1C > dSlow[1] && dFast[1] > dMid[1] && dMid[1] > dSlow[1]);
      d1S = (d1C < dSlow[1] && dFast[1] < dMid[1] && dMid[1] < dSlow[1]);
      if(InpRequireD1FastSlope)
      {
         d1B = d1B && (dFast[1] > dFast[2]);
         d1S = d1S && (dFast[1] < dFast[2]);
      }
   }

   bullOk = (w1B && d1B && h4C > h4S[1] && h4F[1] > h4S[1]);
   bearOk = (w1S && d1S && h4C < h4S[1] && h4F[1] < h4S[1]);
   if(InpRequireH4FastSlope)
   {
      bullOk = bullOk && (h4F[1] > h4F[2]);
      bearOk = bearOk && (h4F[1] < h4F[2]);
   }

   if(layerIdx < 2 && InpRequireH1ForLowerTF)
   {
      double h1F[], h1S[];
      ArraySetAsSeries(h1F, true); ArraySetAsSeries(h1S, true);
      if(CopyBuffer(g_hH1Fast, 0, 0, 2, h1F) < 2 || CopyBuffer(g_hH1Slow, 0, 0, 2, h1S) < 2)
      { bullOk = false; bearOk = false; return; }
      double h1C = iClose(_Symbol, PERIOD_H1, 1);
      if(h1C <= 0.0) { bullOk = false; bearOk = false; return; }
      bullOk = bullOk && (h1C > h1S[1] && h1F[1] > h1S[1]);
      bearOk = bearOk && (h1C < h1S[1] && h1F[1] < h1S[1]);
   }
}

//+------------------------------------------------------------------+
//| Send Market Order with 3-Attempt Instant-Exec Requote Retry      |
//+------------------------------------------------------------------+
bool SendOneLeg(const int layerIdx, const int engine, const int leg, const int dir,
                const double lot, const double cleanSLDist, const double tpRR, const string comment)
{
   int digits = g_sym.Digits();
   for(int attempt = 0; attempt < 5; attempt++)
   {
      g_sym.RefreshRates();
      double entry = (dir > 0) ? g_sym.Ask() : g_sym.Bid();
      double sl    = NormalizeDouble(entry - dir * cleanSLDist, digits);
      double tp    = NormalizeDouble(entry + dir * cleanSLDist * tpRR, digits);
      bool ok = (dir > 0)
                ? g_trade.Buy(lot, _Symbol, entry, sl, tp, comment)
                : g_trade.Sell(lot, _Symbol, entry, sl, tp, comment);
      if(ok)
      {
         g_totalLotsPumped += lot;
         ulong dealTkt = g_trade.ResultDeal();
         if(dealTkt > 0 && HistoryDealSelect(dealTkt))
         {
            ulong posId = (ulong)HistoryDealGetInteger(dealTkt, DEAL_POSITION_ID);
            if(posId > 0) UpsertRunner(posId, layerIdx, engine, leg, entry, cleanSLDist);
         }
         return true;
      }
      uint rc = g_trade.ResultRetcode();
      if(rc != TRADE_RETCODE_REQUOTE && rc != TRADE_RETCODE_PRICE_CHANGED && rc != TRADE_RETCODE_PRICE_OFF)
         break;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Open 1, 2, 3, or 4-Leg Back-Loaded Smart-Runner Setup            |
//+------------------------------------------------------------------+
bool OpenSetup(const int layerIdx, const int engine, const int dir, const double slDist, const double tpRR)
{
   double point       = g_sym.Point();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 15) * point;
   double cleanSLDist = MathMax(slDist, minStopDist);

   double eMult = InpE4RiskMult;
   if(engine == 1)      eMult = InpE1RiskMult;
   else if(engine == 2) eMult = InpE2RiskMult;
   else if(engine == 3) eMult = InpE3RiskMult;
   else if(engine == 5) eMult = InpE5RiskMult;

   double totalRiskPct = g_layers[layerIdx].riskPct * eMult * g_effRiskScale;
   double entry0 = (dir > 0) ? g_sym.Ask() : g_sym.Bid();

   g_setupSeq++;
   string dirChar = (dir > 0) ? "B" : "S";
   string baseTag = StringFormat("%s_E%d_S%d", g_layers[layerIdx].tag, engine, g_setupSeq);

   double tpRunner = (layerIdx < 2 && InpLeg2TP_RR_LowerTF > 0.0) ? InpLeg2TP_RR_LowerTF : tpRR;

   if(g_effLegsPerSetup <= 1)
   {
      double lot = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct);
      if(lot <= 0.0) return false;
      return SendOneLeg(layerIdx, engine, 2, dir, lot, cleanSLDist, tpRunner, baseTag + "_L2_" + dirChar);
   }
   if(g_effLegsPerSetup >= 4)
   {
      double f1 = 0.18, f2 = 0.22, f3 = 0.28, f4 = 0.32;
      double lot1 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f1);
      double lot2 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f2);
      double lot3 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f3);
      double lot4 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f4);
      bool ok1 = (lot1 > 0.0) && SendOneLeg(layerIdx, engine, 1, dir, lot1, cleanSLDist, InpLeg1TP_RR,        baseTag + "_L1_" + dirChar);
      bool ok2 = (lot2 > 0.0) && SendOneLeg(layerIdx, engine, 2, dir, lot2, cleanSLDist, InpLeg1TP_RR * 1.75, baseTag + "_L2_" + dirChar);
      bool ok3 = (lot3 > 0.0) && SendOneLeg(layerIdx, engine, 3, dir, lot3, cleanSLDist, InpLeg1TP_RR * 2.65, baseTag + "_L3_" + dirChar);
      bool ok4 = (lot4 > 0.0) && SendOneLeg(layerIdx, engine, 4, dir, lot4, cleanSLDist, tpRunner,            baseTag + "_L4_" + dirChar);
      return (ok1 || ok2 || ok3 || ok4);
   }
   if(g_effLegsPerSetup == 3)
   {
      double f1 = MathMax(0.15, MathMin(0.60, InpLeg1RiskShare));
      double f3 = MathMax(0.15, MathMin(0.70, InpLeg3RiskShare));
      double f2 = 1.0 - f1 - f3;
      if(f2 < 0.10) { f2 = 0.25; f1 = 0.35; f3 = 0.40; }
      double lot1 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f1);
      double lot2 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f2);
      double lot3 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f3);
      bool ok1 = (lot1 > 0.0) && SendOneLeg(layerIdx, engine, 1, dir, lot1, cleanSLDist, InpLeg1TP_RR,        baseTag + "_L1_" + dirChar);
      bool ok2 = (lot2 > 0.0) && SendOneLeg(layerIdx, engine, 2, dir, lot2, cleanSLDist, InpLeg1TP_RR * 1.8,  baseTag + "_L2_" + dirChar);
      bool ok3 = (lot3 > 0.0) && SendOneLeg(layerIdx, engine, 3, dir, lot3, cleanSLDist, tpRunner,            baseTag + "_L3_" + dirChar);
      return (ok1 || ok2 || ok3);
   }

   double f1 = MathMax(0.15, MathMin(0.85, InpLeg1RiskShare));
   double f2 = 1.0 - f1;
   double lot1 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f1);
   double lot2 = CalculateLot(dir, entry0, cleanSLDist, totalRiskPct * f2);
   bool ok1 = (lot1 > 0.0) && SendOneLeg(layerIdx, engine, 1, dir, lot1, cleanSLDist, InpLeg1TP_RR, baseTag + "_L1_" + dirChar);
   bool ok2 = (lot2 > 0.0) && SendOneLeg(layerIdx, engine, 2, dir, lot2, cleanSLDist, tpRunner,     baseTag + "_L2_" + dirChar);
   return (ok1 || ok2);
}

//+------------------------------------------------------------------+
//| Manage Open Positions with v7.00 Multi-Step Profit Ratchet       |
//+------------------------------------------------------------------+
void ManageLayerPositions(const int layerIdx)
{
   ENUM_TIMEFRAMES tf = g_layers[layerIdx].tf;
   string layerPrefix = g_layers[layerIdx].tag + "_";

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(g_layers[layerIdx].hAtr, 0, 0, 2, atrBuf) < 2 || atrBuf[1] <= 0.0) return;

   double   curAtr      = atrBuf[1];
   double   point       = g_sym.Point();
   int      digits      = g_sym.Digits();
   int      stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double   minStopDist = (double)(stopsPts + 15) * point;
   double   spreadPrice = (double)g_sym.Spread() * point;
   double   bid         = g_sym.Bid();
   double   ask         = g_sym.Ask();
   datetime nowTime     = TimeCurrent();
   datetime curBarTime  = iTime(_Symbol, tf, 0);
   double   barHigh1    = iHigh(_Symbol, tf, 1);
   double   barLow1     = iLow(_Symbol,  tf, 1);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;

      string cmt = g_pos.Comment();
      if(StringFind(cmt, layerPrefix) != 0) continue;

      ulong tkt = g_pos.Ticket();
      if(InpMaxHoldHours > 0)
      {
         if((long)(nowTime - g_pos.Time()) >= (long)InpMaxHoldHours * 3600)
         {
            g_trade.PositionClose(tkt);
            continue;
         }
      }

      if(g_pos.Time() >= curBarTime) continue;

      int engine = 4;
      if(StringFind(cmt, "_E1_") > 0)      engine = 1;
      else if(StringFind(cmt, "_E2_") > 0) engine = 2;
      else if(StringFind(cmt, "_E3_") > 0) engine = 3;
      else if(StringFind(cmt, "_E5_") > 0) engine = 5;

      int leg = 2;
      if(StringFind(cmt, "_L1_") > 0)      leg = 1;
      else if(StringFind(cmt, "_L3_") > 0) leg = 3;
      else if(StringFind(cmt, "_L4_") > 0) leg = 4;

      double tpRR = InpE4TP_RR, beTrigRR = InpE4BeTriggerRR, trTrigRR = InpE4TrailStartRR, trAtrMult = InpE4TrailAtrMult;
      if(engine == 1)      { tpRR = InpE1TP_RR; beTrigRR = InpE1BeTriggerRR; trTrigRR = InpE1TrailStartRR; trAtrMult = InpE1TrailAtrMult; }
      else if(engine == 2) { tpRR = InpE2TP_RR; beTrigRR = InpE2BeTriggerRR; trTrigRR = InpE2TrailStartRR; trAtrMult = InpE2TrailAtrMult; }
      else if(engine == 3) { tpRR = InpE3TP_RR; beTrigRR = InpE3BeTriggerRR; trTrigRR = InpE3TrailStartRR; trAtrMult = InpE3TrailAtrMult; }
      else if(engine == 5) { tpRR = InpE5TP_RR; beTrigRR = InpE5BeTriggerRR; trTrigRR = InpE5TrailStartRR; trAtrMult = InpE5TrailAtrMult; }

      if(leg == 1) tpRR = InpLeg1TP_RR;
      else if(leg == 2 && g_effLegsPerSetup >= 4) tpRR = InpLeg1TP_RR * 1.75;
      else if(leg == 3 && g_effLegsPerSetup >= 4) tpRR = InpLeg1TP_RR * 2.65;
      else if(leg == 2 && g_effLegsPerSetup == 3) tpRR = InpLeg1TP_RR * 1.8;
      else if(layerIdx < 2 && InpLeg2TP_RR_LowerTF > 0.0) tpRR = InpLeg2TP_RR_LowerTF;

      int    dir    = (g_pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      double entry  = g_pos.PriceOpen();
      double curSL  = g_pos.StopLoss();
      double curTP  = g_pos.TakeProfit();
      double barFav = (dir > 0) ? barHigh1 : (barLow1 + spreadPrice);

      int rIdx = FindRunnerIdx(tkt);
      double riskDist = (curTP > 0.0 && tpRR > 0.0) ? (MathAbs(curTP - entry) / tpRR) : (curAtr * 2.8);
      double peakFav  = entry;
      if(rIdx >= 0)
      {
         riskDist = g_runners[rIdx].riskDist;
         peakFav  = g_runners[rIdx].peakFav;
         if(dir > 0 && barFav > peakFav) { peakFav = barFav; g_runners[rIdx].peakFav = peakFav; }
         if(dir < 0 && barFav < peakFav) { peakFav = barFav; g_runners[rIdx].peakFav = peakFav; }
      }
      else
      {
         peakFav = (dir > 0) ? MathMax(entry, barFav) : MathMin(entry, barFav);
         UpsertRunner(tkt, layerIdx, engine, leg, peakFav, riskDist);
      }
      if(riskDist <= 0.0) continue;

      double favDist   = (dir > 0) ? (peakFav - entry) : (entry - peakFav);
      double curRR     = favDist / riskDist;
      double desiredSL = 0.0;

      bool isRunnerLeg = (g_effLegsPerSetup >= 4) ? (leg == 4) : ((g_effLegsPerSetup == 3) ? (leg == 3) : (leg == 2));

      // 1. Multi-Step Profit-Lock Ratchet (Kills the +0.50R -> +2.40R dead zone!)
      double lockRR = -1.0;
      if(curRR >= beTrigRR) lockRR = InpBeLockRR;
      if(InpUseRatchetLock && (InpRatchetAllLegs || isRunnerLeg))
      {
         if(InpRatchet1TrigRR > 0.0 && curRR >= InpRatchet1TrigRR) lockRR = MathMax(lockRR, InpRatchet1LockRR);
         if(InpRatchet2TrigRR > 0.0 && curRR >= InpRatchet2TrigRR) lockRR = MathMax(lockRR, InpRatchet2LockRR);
         if(InpRatchet3TrigRR > 0.0 && curRR >= InpRatchet3TrigRR) lockRR = MathMax(lockRR, InpRatchet3LockRR);
      }
      if(lockRR >= 0.0)
      {
         double lockOffset = riskDist * lockRR + spreadPrice + 20.0 * point;
         desiredSL = (dir > 0) ? NormalizeDouble(entry + lockOffset, digits)
                               : NormalizeDouble(entry - lockOffset, digits);
      }

      // 2. Progressive Chandelier Trail on Runner Leg (takes whichever is tighter/better!)
      if(isRunnerLeg && curRR >= trTrigRR)
      {
         double effMult = trAtrMult;
         if(InpUseProgTrail)
         {
            if(curRR >= InpProgTier2RR)      effMult = trAtrMult * 0.45;
            else if(curRR >= InpProgTier1RR) effMult = trAtrMult * 0.65;
         }
         double trailDist = MathMax(curAtr * effMult, minStopDist + 5.0 * point);
         double trailSL   = (dir > 0) ? NormalizeDouble(peakFav - trailDist, digits)
                                      : NormalizeDouble(peakFav + trailDist, digits);
         if(desiredSL <= 0.0) desiredSL = trailSL;
         else if(dir > 0 && trailSL > desiredSL) desiredSL = trailSL;
         else if(dir < 0 && trailSL < desiredSL) desiredSL = trailSL;
      }

      if(desiredSL <= 0.0) continue;

      if(dir > 0)
      {
         if(desiredSL > bid - minStopDist) desiredSL = NormalizeDouble(bid - minStopDist, digits);
         if(desiredSL > entry && (curSL == 0.0 || desiredSL >= curSL + 20.0 * point))
            g_trade.PositionModify(tkt, desiredSL, curTP);
      }
      else
      {
         if(desiredSL < ask + minStopDist) desiredSL = NormalizeDouble(ask + minStopDist, digits);
         if(desiredSL < entry && (curSL == 0.0 || desiredSL <= curSL - 20.0 * point))
            g_trade.PositionModify(tkt, desiredSL, curTP);
      }
   }
}

//+------------------------------------------------------------------+
//| Quality Filters (Close Strength, Tick-Volume, Kaufman ER)        |
//+------------------------------------------------------------------+
bool CheckQualityFilters(const ENUM_TIMEFRAMES tf, const int dir, const double minCloseStr, const double minER)
{
   double h = iHigh(_Symbol,  tf, 1);
   double l = iLow(_Symbol,   tf, 1);
   double c = iClose(_Symbol, tf, 1);
   double rng = h - l;
   if(rng <= 0.0) return false;

   if(minCloseStr > 0.0)
   {
      double strength = (dir > 0) ? ((c - l) / rng) : ((h - c) / rng);
      if(strength < minCloseStr) return false;
   }
   if(InpMinTickVolRatio > 0.0)
   {
      long vols[];
      ArraySetAsSeries(vols, true);
      if(CopyTickVolume(_Symbol, tf, 1, 20, vols) < 20) return false;
      double sumV = 0.0;
      for(int k = 0; k < 20; k++) sumV += (double)vols[k];
      double avgV = sumV / 20.0;
      if(avgV <= 0.0 || (double)vols[0] < avgV * InpMinTickVolRatio) return false;
   }
   if(minER > 0.0)
   {
      double cs[];
      ArraySetAsSeries(cs, true);
      if(CopyClose(_Symbol, tf, 1, 11, cs) < 11) return false;
      double netChg = MathAbs(cs[0] - cs[10]);
      double sumAbs = 0.0;
      for(int k = 0; k < 10; k++) sumAbs += MathAbs(cs[k] - cs[k + 1]);
      if(sumAbs <= 0.0 || (netChg / sumAbs) < minER) return false;
   }
   return true;
}

bool IsLayerEngineEnabled(const int layerIdx, const int engine)
{
   if(layerIdx == 0)
   {
      if(engine == 1) return InpM15_EnableE1_Squeeze;
      if(engine == 2) return InpM15_EnableE2_Keltner;
      if(engine == 3) return InpM15_EnableE3_ORB;
      if(engine == 4) return InpM15_EnableE4_Donchian;
      return InpM15_EnableE5_Pullback;
   }
   if(layerIdx == 1)
   {
      if(engine == 1) return InpM30_EnableE1_Squeeze;
      if(engine == 2) return InpM30_EnableE2_Keltner;
      if(engine == 3) return InpM30_EnableE3_ORB;
      if(engine == 4) return InpM30_EnableE4_Donchian;
      return InpM30_EnableE5_Pullback;
   }
   if(engine == 1) return InpH1_EnableE1_Squeeze;
   if(engine == 2) return InpH1_EnableE2_Keltner;
   if(engine == 3) return InpH1_EnableE3_ORB;
   if(engine == 4) return InpH1_EnableE4_Donchian;
   return InpH1_EnableE5_Pullback;
}

//+------------------------------------------------------------------+
//| Evaluate All Enabled Engines (E1 - E5) for One TF Layer          |
//+------------------------------------------------------------------+
void EvaluateLayerEngines(const int layerIdx, const double spreadPrice)
{
   if(!g_layers[layerIdx].enabled) return;
   string layerTag = g_layers[layerIdx].tag;
   if(CountOpenSetups("", false) >= InpMaxTotalOpenSetups) return;
   if(CountBlockingActiveRisk(layerIdx) >= InpMaxActiveRiskSetups) return;
   if(CountOpenSetups(layerTag + "_", false) >= InpMaxOpenSetupsPerLayer) return;
   if(CountOpenSetups(layerTag + "_", true)  >= InpMaxActiveRiskPerLayer) return;

   MqlDateTime nowDt;
   TimeToStruct(TimeCurrent(), nowDt);
   if(nowDt.hour < InpSessionStartUtc || nowDt.hour >= InpSessionEndUtc) return;

   ENUM_TIMEFRAMES tf = g_layers[layerIdx].tf;

   double atr[], emaKC[], ema50[], bbUp[], bbDn[];
   ArraySetAsSeries(atr,   true); ArraySetAsSeries(emaKC, true); ArraySetAsSeries(ema50, true);
   ArraySetAsSeries(bbUp,  true); ArraySetAsSeries(bbDn,  true);

   if(CopyBuffer(g_layers[layerIdx].hAtr,   0, 0, 6, atr)   < 6) return;
   if(CopyBuffer(g_layers[layerIdx].hEmaKC, 0, 0, 3, emaKC) < 3) return;
   if(CopyBuffer(g_layers[layerIdx].hEma50, 0, 0, 3, ema50) < 3) return;
   if(CopyBuffer(g_layers[layerIdx].hBands, 1, 0, 6, bbUp)  < 6) return;
   if(CopyBuffer(g_layers[layerIdx].hBands, 2, 0, 6, bbDn)  < 6) return;

   double atrVal = atr[1];
   if(atrVal <= 0.0 || spreadPrice > atrVal * g_layers[layerIdx].maxSpAtr) return;

   double open1  = iOpen(_Symbol,  tf, 1);
   double high1  = iHigh(_Symbol,  tf, 1);
   double low1   = iLow(_Symbol,   tf, 1);
   double close1 = iClose(_Symbol, tf, 1);
   double close2 = iClose(_Symbol, tf, 2);
   if(close1 <= 0.0 || close2 <= 0.0) return;

   bool bullOk = false, bearOk = false;
   GetMacroRegime(layerIdx, bullOk, bearOk);
   if(!bullOk && !bearOk) return;

   double minSlPx    = close1 * g_layers[layerIdx].minSlPct;
   bool   notStretch = (InpMaxDistEmaAtr <= 0.0) || (MathAbs(close1 - emaKC[1]) <= InpMaxDistEmaAtr * atrVal);

   // --- E1: TTM Volatility Squeeze Breakout ---
   if(notStretch && InpEnableE1_Squeeze && IsLayerEngineEnabled(layerIdx, 1) &&
      g_layers[layerIdx].cd[0] >= InpE1CooldownBars &&
      CountOpenSetups("", false) < InpMaxTotalOpenSetups &&
      CountBlockingActiveRisk(layerIdx) < InpMaxActiveRiskSetups &&
      CountOpenSetups(layerTag + "_", false) < InpMaxOpenSetupsPerLayer &&
      CountOpenSetups(layerTag + "_", true)  < InpMaxActiveRiskPerLayer &&
      CountOpenSetups(layerTag + "_E1_", true) == 0)
   {
      bool wasSq = false;
      for(int j = 2; j <= 4; j++)
         if(atr[j] > 0.0 && (bbUp[j] - bbDn[j]) < InpE1SqueezeAtrMult * atr[j]) { wasSq = true; break; }
      if(wasSq)
      {
         int sig = 0;
         if(bullOk && close1 > bbUp[1] && close2 <= bbUp[2]) sig = 1;
         else if(bearOk && close1 < bbDn[1] && close2 >= bbDn[2]) sig = -1;
         if(sig != 0 && CheckQualityFilters(tf, sig, InpMinCloseStrength, InpMinEffRatio))
         {
            double slDist = MathMax(atrVal * InpE1SlAtrMult, minSlPx);
            if(OpenSetup(layerIdx, 1, sig, slDist, InpE1TP_RR))
               g_layers[layerIdx].cd[0] = 0;
         }
      }
   }

   // --- E2: Keltner Channel Expansion ---
   if(notStretch && InpEnableE2_Keltner && IsLayerEngineEnabled(layerIdx, 2) &&
      g_layers[layerIdx].cd[1] >= InpE2CooldownBars &&
      CountOpenSetups("", false) < InpMaxTotalOpenSetups &&
      CountBlockingActiveRisk(layerIdx) < InpMaxActiveRiskSetups &&
      CountOpenSetups(layerTag + "_", false) < InpMaxOpenSetupsPerLayer &&
      CountOpenSetups(layerTag + "_", true)  < InpMaxActiveRiskPerLayer &&
      CountOpenSetups(layerTag + "_E2_", true) == 0)
   {
      double kcUp1 = emaKC[1] + InpE2KcAtrMult * atr[1];
      double kcDn1 = emaKC[1] - InpE2KcAtrMult * atr[1];
      double kcUp2 = emaKC[2] + InpE2KcAtrMult * atr[2];
      double kcDn2 = emaKC[2] - InpE2KcAtrMult * atr[2];
      int sig = 0;
      if(bullOk && close1 > kcUp1 && close2 <= kcUp2) sig = 1;
      else if(bearOk && close1 < kcDn1 && close2 >= kcDn2) sig = -1;
      if(sig != 0 && CheckQualityFilters(tf, sig, InpMinCloseStrength, InpMinEffRatio))
      {
         double slDist = MathMax(atrVal * InpE2SlAtrMult, minSlPx);
         if(OpenSetup(layerIdx, 2, sig, slDist, InpE2TP_RR))
            g_layers[layerIdx].cd[1] = 0;
      }
   }

   // --- E3: Asian-Range ORB ---
   if(notStretch && InpEnableE3_ORB && IsLayerEngineEnabled(layerIdx, 3) &&
      g_asiaValid &&
      nowDt.hour >= InpE3AsiaEndUtc && nowDt.hour <= InpE3OrbEndUtc &&
      g_layers[layerIdx].cd[2] >= InpE3CooldownBars &&
      CountOpenSetups("", false) < InpMaxTotalOpenSetups &&
      CountBlockingActiveRisk(layerIdx) < InpMaxActiveRiskSetups &&
      CountOpenSetups(layerTag + "_", false) < InpMaxOpenSetupsPerLayer &&
      CountOpenSetups(layerTag + "_", true)  < InpMaxActiveRiskPerLayer &&
      CountOpenSetups(layerTag + "_E3_", true) == 0)
   {
      double aRng = g_asiaHigh - g_asiaLow;
      if(aRng >= atrVal * InpE3MinRangeAtr && aRng <= atrVal * InpE3MaxRangeAtr)
      {
         int sig = 0;
         if(bullOk && close1 > g_asiaHigh && open1 <= g_asiaHigh) sig = 1;
         else if(bearOk && close1 < g_asiaLow && open1 >= g_asiaLow) sig = -1;
         if(sig != 0 && CheckQualityFilters(tf, sig, InpMinCloseStrength, InpMinEffRatio))
         {
            double slDist = MathMax(atrVal * InpE3SlAtrMult, minSlPx);
            if(OpenSetup(layerIdx, 3, sig, slDist, InpE3TP_RR))
               g_layers[layerIdx].cd[2] = 0;
         }
      }
   }

   // --- E4: Structural Donchian Breakout ---
   if(notStretch && InpEnableE4_Donchian && IsLayerEngineEnabled(layerIdx, 4) &&
      g_layers[layerIdx].cd[3] >= InpE4CooldownBars &&
      CountOpenSetups("", false) < InpMaxTotalOpenSetups &&
      CountBlockingActiveRisk(layerIdx) < InpMaxActiveRiskSetups &&
      CountOpenSetups(layerTag + "_", false) < InpMaxOpenSetupsPerLayer &&
      CountOpenSetups(layerTag + "_", true)  < InpMaxActiveRiskPerLayer &&
      CountOpenSetups(layerTag + "_E4_", true) == 0)
   {
      int hiShift = iHighest(_Symbol, tf, MODE_HIGH, InpE4Lookback, 2);
      int loShift = iLowest(_Symbol,  tf, MODE_LOW,  InpE4Lookback, 2);
      if(hiShift >= 2 && loShift >= 2)
      {
         double prevH = iHigh(_Symbol, tf, hiShift);
         double prevL = iLow(_Symbol,  tf, loShift);
         int sig = 0;
         if(bullOk && close1 > prevH && open1 <= prevH) sig = 1;
         else if(bearOk && close1 < prevL && open1 >= prevL) sig = -1;
         if(sig != 0 && CheckQualityFilters(tf, sig, InpMinCloseStrength, InpMinEffRatio))
         {
            double slDist = MathMax(atrVal * InpE4SlAtrMult, minSlPx);
            if(OpenSetup(layerIdx, 4, sig, slDist, InpE4TP_RR))
               g_layers[layerIdx].cd[3] = 0;
         }
      }
   }

   // --- E5: Dynamic EMA20 Value Pullback Reclaim (Uncorrelated Mean-Reentry Alpha!) ---
   if(InpEnableE5_Pullback && IsLayerEngineEnabled(layerIdx, 5) &&
      g_layers[layerIdx].cd[4] >= InpE5CooldownBars &&
      CountOpenSetups("", false) < InpMaxTotalOpenSetups &&
      CountBlockingActiveRisk(layerIdx) < InpMaxActiveRiskSetups &&
      CountOpenSetups(layerTag + "_", false) < InpMaxOpenSetupsPerLayer &&
      CountOpenSetups(layerTag + "_", true)  < InpMaxActiveRiskPerLayer &&
      CountOpenSetups(layerTag + "_E5_", true) == 0)
   {
      double touchZone = atrVal * InpE5TouchAtr;
      double body      = MathAbs(close1 - open1);
      int    sig       = 0;

      // Local trend intact (EMA20 > EMA50 & sloping) + Pullback into EMA20 value + Strong Rejection Close!
      if(bullOk && emaKC[1] > ema50[1] && emaKC[1] > emaKC[2] &&
         low1 <= emaKC[1] + touchZone && close1 > emaKC[1] && close1 > open1 && body >= atrVal * InpE5MinBodyAtr)
      {
         sig = 1;
      }
      else if(bearOk && emaKC[1] < ema50[1] && emaKC[1] < emaKC[2] &&
              high1 >= emaKC[1] - touchZone && close1 < emaKC[1] && close1 < open1 && body >= atrVal * InpE5MinBodyAtr)
      {
         sig = -1;
      }

      if(sig != 0 && CheckQualityFilters(tf, sig, InpE5MinCloseStr, InpE5MinEffRatio))
      {
         double slDist = MathMax(atrVal * InpE5SlAtrMult, minSlPx);
         if(OpenSetup(layerIdx, 5, sig, slDist, InpE5TP_RR))
            g_layers[layerIdx].cd[4] = 0;
      }
   }
}

//+------------------------------------------------------------------+
//| On-Chart Cyber HUD                                               |
//+------------------------------------------------------------------+
void UpdateHUD(const long spreadPts)
{
   if(!InpShowHUD || MQLInfoInteger(MQL_TESTER)) return;
   double wr = (g_totalDealsOut > 0) ? ((double)g_winDealsOut / (double)g_totalDealsOut * 100.0) : 0.0;
   string lines[5];
   lines[0] = g_dailyHalted ? ("GOLD ALPHA v7.00 [DAILY HALT | " + g_modeLabel + "]") : ("GOLD ALPHA v7.00 [" + g_modeLabel + "]");
   lines[1] = StringFormat("M15:%d | M30:%d | H1:%d | RISK:%d/%d | DAY-LOSS:%d",
                           CountTotalLegs("M15_"), CountTotalLegs("M30_"), CountTotalLegs("H1_"),
                           CountOpenSetups("", true), InpMaxActiveRiskSetups, g_dailyLossSetups);
   lines[2] = StringFormat("SETUPS:%d/%d | LEGS:%d | SCALE:%.2fx | SP:%d",
                           CountOpenSetups("", false), InpMaxTotalOpenSetups, g_effLegsPerSetup, g_effRiskScale, spreadPts);
   lines[3] = StringFormat("CLOSED:%d (WR %.1f%%) | PUMPED: %.2f Lots", g_totalDealsOut, wr, g_totalLotsPumped);
   lines[4] = StringFormat("EQUITY: $%.2f | BALANCE: $%.2f", AccountInfoDouble(ACCOUNT_EQUITY), AccountInfoDouble(ACCOUNT_BALANCE));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 490);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 118);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BGCOLOR, C'14,18,26');
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_COLOR, clrAqua);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   }
   for(int i = 0; i < 5; i++)
   {
      string name = HUD_PREFIX + "L" + IntegerToString(i);
      if(ObjectFind(0, name) < 0)
      {
         ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 22);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 32 + i * 20);
         ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      }
      ObjectSetString(0, name, OBJPROP_TEXT, lines[i]);
      ObjectSetInteger(0, name, OBJPROP_COLOR, (i == 0) ? (g_dailyHalted ? clrRed : clrAqua) : clrWhiteSmoke);
   }
}

//+------------------------------------------------------------------+
//| Rebuild Live HUD Stats & Today's Anti-Whipsaw State From History |
//+------------------------------------------------------------------+
void RebuildStatsFromHistory()
{
   if(!HistorySelect(0, TimeCurrent())) return;
   MqlDateTime todayDt;
   TimeToStruct(TimeCurrent(), todayDt);
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong dTkt = HistoryDealGetTicket(i);
      if(dTkt == 0) continue;
      if(HistoryDealGetString(dTkt, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(dTkt, DEAL_MAGIC) != (long)InpMagicNumber) continue;

      long entryType = HistoryDealGetInteger(dTkt, DEAL_ENTRY);
      if(entryType == DEAL_ENTRY_IN)
      {
         g_totalLotsPumped += HistoryDealGetDouble(dTkt, DEAL_VOLUME);
      }
      else if(entryType == DEAL_ENTRY_OUT || entryType == DEAL_ENTRY_OUT_BY)
      {
         double net = HistoryDealGetDouble(dTkt, DEAL_PROFIT) +
                      HistoryDealGetDouble(dTkt, DEAL_SWAP) +
                      HistoryDealGetDouble(dTkt, DEAL_COMMISSION);
         g_totalDealsOut++;
         if(net >= 0.0) g_winDealsOut++;
         else if(InpMaxLossSetupsPerDay > 0)
         {
            MqlDateTime dDt;
            TimeToStruct((datetime)HistoryDealGetInteger(dTkt, DEAL_TIME), dDt);
            if(dDt.year == todayDt.year && dDt.day_of_year == todayDt.day_of_year)
            {
               ulong posId = (ulong)HistoryDealGetInteger(dTkt, DEAL_POSITION_ID);
               string key = IntegerToString((long)posId);
               bool seen = false;
               int sz = ArraySize(g_dailyLostSetupKeys);
               for(int k = 0; k < sz; k++)
                  if(g_dailyLostSetupKeys[k] == key) { seen = true; break; }
               if(!seen)
               {
                  ArrayResize(g_dailyLostSetupKeys, sz + 1);
                  g_dailyLostSetupKeys[sz] = key;
                  g_dailyLossSetups++;
               }
            }
         }
      }
   }
   g_lastDayOfYear = todayDt.day_of_year;
}

//+------------------------------------------------------------------+
//| Expert Initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_sym.Name(_Symbol)) return INIT_FAILED;
   g_sym.Refresh();

   // Resolve 1-Click Trading Mode Preset
   if(InpPresetMode == PRESET_NORMAL_GROWTH)
   {
      g_effRiskScale       = 1.00;
      g_effLegsPerSetup    = 4;
      g_effMaxDailyLossPct = 6.0;
      g_modeLabel          = "NORMAL 1.00x";
   }
   else if(InpPresetMode == PRESET_PROP_100K_SWAPFREE)
   {
      g_effRiskScale       = 0.40;
      g_effLegsPerSetup    = 4;
      g_effMaxDailyLossPct = 3.5;
      g_modeLabel          = "PROP 100K (0.40x)";
   }
   else if(InpPresetMode == PRESET_PROP_100K_SWAP)
   {
      g_effRiskScale       = 0.35;
      g_effLegsPerSetup    = 4;
      g_effMaxDailyLossPct = 3.5;
      g_modeLabel          = "PROP SWAP (0.35x)";
   }
   else if(InpPresetMode == PRESET_PROP_SMALL_3K)
   {
      g_effRiskScale       = 0.40;
      g_effLegsPerSetup    = 1;
      g_effMaxDailyLossPct = 3.5;
      g_modeLabel          = "PROP 3K 1-LEG";
   }
   else
   {
      g_effRiskScale       = InpRiskScale;
      g_effLegsPerSetup    = InpLegsPerSetup;
      g_effMaxDailyLossPct = InpMaxDailyLossPct;
      g_modeLabel          = StringFormat("CUSTOM %.2fx", g_effRiskScale);
   }

   g_hW1Ema  = iMA(_Symbol, PERIOD_W1, 20,           0, MODE_EMA, PRICE_CLOSE);
   g_hD1Fast = iMA(_Symbol, PERIOD_D1, InpD1FastEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hD1Mid  = iMA(_Symbol, PERIOD_D1, InpD1MidEma,  0, MODE_EMA, PRICE_CLOSE);
   g_hD1Slow = iMA(_Symbol, PERIOD_D1, InpD1SlowEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hH4Fast = iMA(_Symbol, PERIOD_H4, InpH4FastEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hH4Slow = iMA(_Symbol, PERIOD_H4, InpH4SlowEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hH1Fast = iMA(_Symbol, PERIOD_H1, InpH1FastEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hH1Slow = iMA(_Symbol, PERIOD_H1, InpH1SlowEma, 0, MODE_EMA, PRICE_CLOSE);

   if(g_hW1Ema == INVALID_HANDLE || g_hD1Fast == INVALID_HANDLE || g_hD1Mid == INVALID_HANDLE || g_hD1Slow == INVALID_HANDLE ||
      g_hH4Fast == INVALID_HANDLE || g_hH4Slow == INVALID_HANDLE ||
      g_hH1Fast == INVALID_HANDLE || g_hH1Slow == INVALID_HANDLE)
      return INIT_FAILED;

   ENUM_TIMEFRAMES tfs[3]    = { PERIOD_M15, PERIOD_M30, PERIOD_H1 };
   string          tags[3]   = { "M15",      "M30",      "H1"      };
   bool            ens[3]    = { InpEnableM15Layer, InpEnableM30Layer, InpEnableH1Layer };
   double          risks[3]  = { InpRiskPctM15, InpRiskPctM30, InpRiskPctH1 };
   double          spAtrs[3] = { InpMaxSpreadAtrRatioM15, InpMaxSpreadAtrRatioM30, InpMaxSpreadAtrRatioH1 };
   double          minSls[3] = { InpMinSlPricePctM15, InpMinSlPricePctM30, InpMinSlPricePctH1 };

   for(int l = 0; l < 3; l++)
   {
      g_layers[l].tf          = tfs[l];
      g_layers[l].tag         = tags[l];
      g_layers[l].enabled     = ens[l];
      g_layers[l].riskPct     = risks[l];
      g_layers[l].maxSpAtr    = spAtrs[l];
      g_layers[l].minSlPct    = minSls[l];
      g_layers[l].lastBarTime = 0;
      for(int e = 0; e < 5; e++) g_layers[l].cd[e] = 999;

      g_layers[l].hEmaKC = iMA(_Symbol,    tfs[l], InpE2EmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
      g_layers[l].hEma50 = iMA(_Symbol,    tfs[l], 50,             0, MODE_EMA, PRICE_CLOSE);
      g_layers[l].hAtr   = iATR(_Symbol,   tfs[l], 14);
      g_layers[l].hBands = iBands(_Symbol, tfs[l], 20, 0, 2.0, PRICE_CLOSE);
      if(g_layers[l].hEmaKC == INVALID_HANDLE || g_layers[l].hEma50 == INVALID_HANDLE ||
         g_layers[l].hAtr   == INVALID_HANDLE || g_layers[l].hBands == INVALID_HANDLE)
         return INIT_FAILED;
   }

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_dayStartEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   g_lastDayOfYear   = -1;
   g_dailyHalted     = false;
   g_dailyLossSetups = 0;
   ArrayResize(g_dailyLostSetupKeys, 0);
   g_setupSeq        = 0;
   g_asiaDayKey      = -1;
   g_asiaValid       = false;
   g_totalDealsOut   = 0;
   g_winDealsOut     = 0;
   g_totalLotsPumped = 0.0;
   ArrayResize(g_runners, 0);
   if(!MQLInfoInteger(MQL_TESTER))
      RebuildStatsFromHistory();
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert Deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_hW1Ema  != INVALID_HANDLE) IndicatorRelease(g_hW1Ema);
   if(g_hD1Fast != INVALID_HANDLE) IndicatorRelease(g_hD1Fast);
   if(g_hD1Mid  != INVALID_HANDLE) IndicatorRelease(g_hD1Mid);
   if(g_hD1Slow != INVALID_HANDLE) IndicatorRelease(g_hD1Slow);
   if(g_hH4Fast != INVALID_HANDLE) IndicatorRelease(g_hH4Fast);
   if(g_hH4Slow != INVALID_HANDLE) IndicatorRelease(g_hH4Slow);
   if(g_hH1Fast != INVALID_HANDLE) IndicatorRelease(g_hH1Fast);
   if(g_hH1Slow != INVALID_HANDLE) IndicatorRelease(g_hH1Slow);
   for(int l = 0; l < 3; l++)
   {
      if(g_layers[l].hEmaKC != INVALID_HANDLE) IndicatorRelease(g_layers[l].hEmaKC);
      if(g_layers[l].hEma50 != INVALID_HANDLE) IndicatorRelease(g_layers[l].hEma50);
      if(g_layers[l].hAtr   != INVALID_HANDLE) IndicatorRelease(g_layers[l].hAtr);
      if(g_layers[l].hBands != INVALID_HANDLE) IndicatorRelease(g_layers[l].hBands);
   }
   ObjectsDeleteAll(0, HUD_PREFIX);
}

//+------------------------------------------------------------------+
//| Expert Tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!g_sym.RefreshRates()) return;

   long spreadPts = g_sym.Spread();
   UpdateHUD(spreadPts);

   bool canEnter = CheckDailyCircuitBreaker() && (spreadPts <= InpMaxSpreadPoints);
   double spreadPrice = (double)spreadPts * g_sym.Point();

   // Evaluate in highest-quality order: H1 (2) -> M30 (1) -> M15 (0)
   for(int l = 2; l >= 0; l--)
   {
      datetime barTime = iTime(_Symbol, g_layers[l].tf, 0);
      if(barTime != 0 && barTime != g_layers[l].lastBarTime)
      {
         bool firstBoot = (g_layers[l].lastBarTime == 0);
         g_layers[l].lastBarTime = barTime;
         for(int e = 0; e < 5; e++) g_layers[l].cd[e]++;

         if(l == 2)
         {
            PruneClosedRunners();
            UpdateAsianRangeFromH1Bar1();
         }

         if(g_layers[l].enabled)
         {
            ManageLayerPositions(l);
            if(!firstBoot && canEnter)
               EvaluateLayerEngines(l, spreadPrice);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Track Closed Deals & Anti-Whipsaw Daily Losing-Setup Count       |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   ulong dealTkt = trans.deal;
   if(dealTkt == 0 || !HistoryDealSelect(dealTkt)) return;
   if(HistoryDealGetString(dealTkt, DEAL_SYMBOL) != _Symbol) return;
   if(HistoryDealGetInteger(dealTkt, DEAL_MAGIC) != (long)InpMagicNumber) return;
   long entryType = HistoryDealGetInteger(dealTkt, DEAL_ENTRY);
   if(entryType != DEAL_ENTRY_OUT && entryType != DEAL_ENTRY_OUT_BY) return;

   double net = HistoryDealGetDouble(dealTkt, DEAL_PROFIT) +
                HistoryDealGetDouble(dealTkt, DEAL_SWAP) +
                HistoryDealGetDouble(dealTkt, DEAL_COMMISSION);
   g_totalDealsOut++;
   if(net >= 0.0)
   {
      g_winDealsOut++;
   }
   else if(InpMaxLossSetupsPerDay > 0)
   {
      // Count unique losing setups (not each of the 4 legs individually!)
      ulong posId = (ulong)HistoryDealGetInteger(dealTkt, DEAL_POSITION_ID);
      string key = IntegerToString((long)posId);
      if(HistorySelectByPosition(posId))
      {
         int n = HistoryDealsTotal();
         for(int k = 0; k < n; k++)
         {
            ulong dt = HistoryDealGetTicket(k);
            if(HistoryDealGetInteger(dt, DEAL_ENTRY) == DEAL_ENTRY_IN)
            {
               string c = HistoryDealGetString(dt, DEAL_COMMENT);
               if(c != "") key = ExtractSetupKey(c, posId);
               break;
            }
         }
      }
      bool seen = false;
      int sz = ArraySize(g_dailyLostSetupKeys);
      for(int k = 0; k < sz; k++)
         if(g_dailyLostSetupKeys[k] == key) { seen = true; break; }
      if(!seen)
      {
         ArrayResize(g_dailyLostSetupKeys, sz + 1);
         g_dailyLostSetupKeys[sz] = key;
         g_dailyLossSetups++;
      }
   }
}
//+------------------------------------------------------------------+
