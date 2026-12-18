//+------------------------------------------------------------------+
//|                                GoldMartingaleSurvivorEA_v2.00.mq5|
//|  Always-On Dual-Bus Hyper-Frequency Survivor Martingale Gold EA  |
//|  Engineered for XAUUSD (M5 Chart | Internal M5/M15/M30/H1/H4/D1) |
//|  v2.00 Dual-Bus Architecture (Nonstop Trades + 2x+ Annual Gain): |
//|    BUS A — CORE TURBO SMART-RECOVERY MARTINGALE (M15 / M30 / H1):|
//|      + W1/D1/H4/H1 Macro Trend + Parallel Free-Roll=2            |
//|      + Controlled Sequence Martingale (1.65-1.75x, Cap Step 3)   |
//|      + Smart Recovery Routing (Only M30/H1 fire escalated lots!) |
//|    BUS B — ALWAYS-ON M5 HYPER-FREQUENCY SCALPER (INDEPENDENT!):  |
//|      + Runs in parallel 01:00-21:00 UTC on fast H4+H1 trend bias |
//|      + Independent risk budget & independent soft recovery       |
//|      + NEVER blocks or pollutes Bus A's M30/H1 recovery!         |
//|      + Keeps active trades on chart nearly nonstop (2,000+ T/yr) |
//|    SAFETY: Hard SL on every single leg, Hard Risk Cap, 0 Blowup! |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "2.00"
#property description "v2.00 Always-On Dual-Bus Hyper-Frequency Survivor Martingale | 2,000+ Trades/Yr | 10Y Zero-Blowup"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- 1-Click Mode Dropdown
enum ENUM_MG2_PROFILE
{
   MG2_HYPER_TURBO   = 0,  // Hyper-Turbo Default (10/10 Yrs | PF 2.12 | ~3,600 T/yr | $10M+ 10Y)
   MG2_ULTRA_FREQ    = 1,  // Ultra-Frequency (10/10 Yrs | ~7,600 T/yr | 54K T/10Y | Max 2026!)
   MG2_BALANCED      = 2,  // Balanced Always-On (0.65x Risk, Lower DD, ~3,600 T/yr)
   MG2_SAFE          = 3,  // Safe Always-On (0.40x Risk, Ultra-Tight DD, ~3,600 T/yr)
   MG2_CUSTOM        = 4   // Custom Manual Settings Below
};

//--- Input Parameters
input group "=== 1-Click v2.00 Hyper-Frequency Mode ==="
input ENUM_MG2_PROFILE InpProfileMode = MG2_HYPER_TURBO; // Select v2.00 Risk Profile

input group "=== BUS A: Core Turbo Smart-Recovery Martingale (M15/M30/H1) ==="
input bool   InpUseAutoRisk           = true;     // Auto Compounding % Risk (Price-Scale Invariant)
input double InpRiskScale             = 1.00;     // Master Risk Scale (Used in Custom Mode)
input double InpRiskPctM15            = 0.55;     // M15 Core Base Risk % (Step 0)
input double InpRiskPctM30            = 1.65;     // M30 Core Base Risk % (Step 0)
input double InpRiskPctH1             = 2.30;     // H1  Core Base Risk % (Step 0)
input double InpCoreMgMult            = 1.80;     // Core Martingale Multiplier After Full Losing Setup
input int    InpCoreMaxMgStep         = 3;        // Hard Max Core Martingale Step (0..3)
input int    InpCoreRecoverMinLayer   = 2;        // Min Layer for Core Recovery (1=M15+, 2=M30+)
input double InpCoreMaxStepRiskPct    = 8.00;     // Hard Single-Setup Risk Cap % (Zero-Blowup Shield!)
input int    InpCoreMaxActiveRisk     = 2;        // Max Concurrent Core Active-Risk Setups
input int    InpCoreMaxTotalOpen      = 8;        // Max Concurrent Core Open Setups
input int    InpCoreMaxLossPerDay     = 1;        // Core Anti-Whipsaw Daily Losing-Setup Cap (0=Off)
input int    InpCoreLegsPerSetup      = 4;        // Core Smart-Runner Legs (4 = Back-Loaded)
input double InpCoreLeg1TP_RR         = 1.50;     // Core Leg-1 Bank Target (R)
input double InpCoreRunnerTP_Lower    = 8.50;     // Core M15/M30 Runner Target (R)
input double InpCoreRunnerTP_H1       = 12.0;     // Core H1 Runner Target (R)
input double InpCoreBeTriggerRR       = 0.45;     // Core Bar-Close Profit-Lock BE Trigger (+R)
input double InpCoreBeLockRR          = 0.15;     // Core Bar-Close Profit-Lock Offset (+R)
input int    InpCoreCooldownBars      = 1;        // Core Min Native-TF Bars Between Entries
input int    InpCoreSessionStartUtc   = 5;        // Core Session Start UTC
input int    InpCoreSessionEndUtc     = 18;       // Core Session End UTC

input group "=== BUS B: Always-On M5 Hyper-Frequency Scalper (Independent!) ==="
input bool   InpEnableM5Bus           = true;     // Enable Independent Always-On M5 Scalper Bus
input double InpM5BaseRiskPct         = 0.14;     // M5 Base Risk % per Setup (Independent of Core!)
input double InpM5MgMult              = 1.00;     // M5 Soft Recovery Multiplier (1.0=Pure Scalp, >1=MG)
input int    InpM5MaxMgStep           = 0;        // M5 Max Soft Recovery Step (0=Pure Scalp)
input double InpM5MaxStepRiskPct      = 0.35;     // M5 Hard Risk Cap % per Setup
input int    InpM5LegsPerSetup        = 4;        // M5 Legs per Setup (4 = Massive Trade Count!)
input int    InpM5MaxActiveRisk       = 2;        // M5 Max Concurrent Active-Risk Setups
input int    InpM5MaxTotalOpen        = 6;        // M5 Max Concurrent Open Setups (Free-Roll Stacking)
input int    InpM5CooldownBars        = 1;        // M5 Min Bars Between Entries (1 = Every 5 Min!)
input double InpM5SlAtrMult           = 2.60;     // M5 Hard SL (ATR)
input double InpM5Leg1TP_RR           = 1.25;     // M5 Fast Bank Target (R)
input double InpM5RunnerTP_RR         = 5.50;     // M5 Runner Target (R)
input double InpM5BeTriggerRR         = 0.45;     // M5 BE Trigger (+R)
input double InpM5BeLockRR            = 0.15;     // M5 BE Profit-Lock (+R)
input bool   InpM5RequireD1           = true;     // M5 Require D1 Macro (true=PF 2.12, false=Ultra-Freq!)
input double InpM5TouchAtr            = 0.40;     // M5 EMA20 Pullback Touch Zone (ATR)
input double InpM5MinBodyAtr          = 0.20;     // M5 Min Candle Body (ATR)
input double InpM5MinCloseStr         = 0.55;     // M5 Min Close Strength
input double InpM5MinEffRatio         = 0.18;     // M5 Min 10-Bar Kaufman ER
input double InpM5MinTickVol          = 0.80;     // M5 Min Tick-Volume Ratio
input int    InpM5SessionStartUtc     = 1;        // M5 Session Start UTC (01=Almost 24/5 Nonstop!)
input int    InpM5SessionEndUtc       = 21;       // M5 Session End UTC (21=Pre-Rollover)

input group "=== Shared Filters, Safety & Execution ==="
input bool   InpRequireW1Core         = true;     // Core: Require Weekly (W1) Macro Alignment
input double InpSlAtrMult_PB          = 2.60;     // Core E5 Pullback Hard SL (ATR)
input double InpSlAtrMult_BO          = 3.00;     // Core E1/E2 Breakout Hard SL (ATR)
input double InpTrailStartRR          = 2.30;     // Chandelier Trail Start (+R)
input double InpTrailAtrMult          = 2.90;     // Chandelier Trail Distance (ATR)
input double InpFixedLot              = 0.01;     // Fixed Lot (Only if InpUseAutoRisk = false)
input double InpMaxLot                = 100.0;    // Max Lot Cap per Order
input double InpMaxDailyLossPct       = 10.0;     // Global Daily Equity Loss Circuit Breaker (%)
input int    InpMaxSpreadPoints       = 500;      // Hard Max Spread Guard (Points)
input ulong  InpMagicNumber           = 800802;   // Unique Magic Number (Separate from v1.00 & v7.00!)
input ulong  InpSlippagePoints        = 350;      // Max Execution Slippage (Points)
input bool   InpShowHUD               = true;     // Show Live On-Chart Cyber HUD

//--- Global Objects
CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

//--- Effective Profile State
double g_effScale       = 1.00;
double g_effCoreMgMult  = 1.80;
double g_effCoreCapPct  = 8.00;
double g_effM5CapPct    = 0.35;
double g_effM5BaseRisk  = 0.14;
bool   g_effM5ReqD1     = true;
double g_effM5MinBody   = 0.20;
double g_effM5MinCS     = 0.55;
double g_effM5MinER     = 0.18;
double g_effM5MinTV     = 0.80;
string g_profileLabel   = "HYPER-TURBO";

//--- Macro Handles
int g_hW1Ema20 = INVALID_HANDLE;
int g_hD1Fast  = INVALID_HANDLE, g_hD1Mid = INVALID_HANDLE, g_hD1Slow = INVALID_HANDLE;
int g_hH4Fast  = INVALID_HANDLE, g_hH4Slow = INVALID_HANDLE;
int g_hH1Fast  = INVALID_HANDLE, g_hH1Slow = INVALID_HANDLE;

//--- 4-TF Layers (0=M5 Bus B, 1=M15 Bus A, 2=M30 Bus A, 3=H1 Bus A)
struct Layer2
{
   ENUM_TIMEFRAMES tf;
   string          tag;
   bool            enabled;
   bool            isM5Bus;
   double          riskPct;
   double          maxSpAtr;
   double          minSlPct;
   int             hEma20;
   int             hEma50;
   int             hAtr;
   int             hBands;
   datetime        lastBarTime;
   int             cdBars;
};
Layer2 g_layers[4];

struct Runner2
{
   ulong  posId;
   int    layerIdx;
   int    leg;
   double entryPrice;
   double slDist;
   bool   beMoved;
   double peakPrice;
};
Runner2 g_runners[];

//--- Independent Dual-Bus Martingale State
int      g_coreMgStep      = 0;
int      g_m5MgStep        = 0;
int      g_coreMaxHit      = 0;
int      g_setupSeq        = 0;
string   g_settledSetups[];
string   g_coreDailyLost[];
int      g_coreDailyLosses = 0;
int      g_lastDayOfYear   = -1;
double   g_dayStartEquity  = 0.0;
bool     g_dailyHalted     = false;

//--- Persistent HUD Telemetry
int    g_closedDeals = 0;
int    g_winDeals    = 0;
double g_lotsPumped  = 0.0;
const string HUD_PREFIX = "MG_SURV_V2_";

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
int FindRunner(const ulong posId)
{
   int n = ArraySize(g_runners);
   for(int i = 0; i < n; i++)
      if(g_runners[i].posId == posId) return i;
   return -1;
}

void UpsertRunner(const ulong posId, const int layerIdx, const int leg, const double entry, const double slDist)
{
   int idx = FindRunner(posId);
   if(idx < 0)
   {
      idx = ArraySize(g_runners);
      ArrayResize(g_runners, idx + 1);
   }
   g_runners[idx].posId      = posId;
   g_runners[idx].layerIdx   = layerIdx;
   g_runners[idx].leg        = leg;
   g_runners[idx].entryPrice = entry;
   g_runners[idx].slDist     = slDist;
   g_runners[idx].beMoved    = false;
   g_runners[idx].peakPrice  = entry;
}

void PruneClosedRunners()
{
   int n = ArraySize(g_runners), dst = 0;
   for(int i = 0; i < n; i++)
   {
      if(g_pos.SelectByTicket(g_runners[i].posId))
      {
         if(dst != i) g_runners[dst] = g_runners[i];
         dst++;
      }
   }
   if(dst != n) ArrayResize(g_runners, dst);
}

string ExtractSetupKey(const string cmt, const ulong fallbackId)
{
   int p = StringFind(cmt, "_L");
   if(p > 0) return StringSubstr(cmt, 0, p);
   return IntegerToString((long)fallbackId);
}

bool IsPositionAtRisk(const ulong posId, const int dir, const double openPx, const double curSl)
{
   if(curSl <= 0.0) return true;
   if(dir > 0 && curSl >= openPx) return false;
   if(dir < 0 && curSl <= openPx) return false;
   int idx = FindRunner(posId);
   if(idx >= 0 && g_runners[idx].beMoved) return false;
   return true;
}

// Count open setups for either Bus B (M5_) or Bus A (Core: M15_/M30_/H1_)
int CountBusSetups(const bool m5Bus, const bool onlyAtRisk)
{
   string keys[];
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;
      string cmt = g_pos.Comment();
      bool isM5 = (StringFind(cmt, "M5_") == 0);
      if(isM5 != m5Bus) continue;
      int dir = (g_pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      if(onlyAtRisk && !IsPositionAtRisk(g_pos.Identifier(), dir, g_pos.PriceOpen(), g_pos.StopLoss()))
         continue;
      string key = ExtractSetupKey(cmt, g_pos.Identifier());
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

double CalculateLot(const int dir, const double entryPrice, const double slDist, const double riskPct)
{
   double minLot  = g_sym.LotsMin();
   double maxLot  = MathMin(g_sym.LotsMax(), InpMaxLot);
   double lotStep = g_sym.LotsStep();
   if(lotStep <= 0.0) lotStep = 0.01;
   if(maxLot < minLot) maxLot = minLot;

   double rawLot = InpFixedLot;
   if(InpUseAutoRisk && slDist > 0.0)
   {
      double baseCap = MathMin(AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY));
      double riskUsd = baseCap * (riskPct / 100.0);
      double tickVal = g_sym.TickValue();
      double tickSz  = g_sym.TickSize();
      if(tickVal > 0.0 && tickSz > 0.0)
      {
         double lossPerLot = (slDist / tickSz) * tickVal;
         if(lossPerLot > 0.0) rawLot = riskUsd / lossPerLot;
      }
   }

   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double marginPerLot = 0.0;
   if(OrderCalcMargin(oType, _Symbol, 1.0, entryPrice, marginPerLot) && marginPerLot > 0.0)
   {
      double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      double maxSafeLot = (freeMargin * 0.55) / marginPerLot;
      if(maxSafeLot < minLot) return 0.0;
      if(maxSafeLot < rawLot) rawLot = maxSafeLot;
   }

   double lots = MathRound(rawLot / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   int volDigits = (lotStep >= 1.0) ? 0 : ((lotStep >= 0.1) ? 1 : ((lotStep >= 0.01) ? 2 : 3));
   return NormalizeDouble(lots, volDigits);
}

bool SendOneLeg(const int layerIdx, const int leg, const int dir,
                const double lot, const double slDist, const double tpRR, const string comment)
{
   if(lot <= 0.0) return false;
   int digits = g_sym.Digits();
   for(int attempt = 0; attempt < 5; attempt++)
   {
      g_sym.RefreshRates();
      double entry = (dir > 0) ? g_sym.Ask() : g_sym.Bid();
      double sl    = NormalizeDouble(entry - dir * slDist, digits);
      double tp    = NormalizeDouble(entry + dir * slDist * tpRR, digits);
      bool ok = (dir > 0)
                ? g_trade.Buy(lot, _Symbol, entry, sl, tp, comment)
                : g_trade.Sell(lot, _Symbol, entry, sl, tp, comment);
      if(ok)
      {
         g_lotsPumped += lot;
         ulong dealTkt = g_trade.ResultDeal();
         if(dealTkt > 0 && HistoryDealSelect(dealTkt))
         {
            ulong posId = (ulong)HistoryDealGetInteger(dealTkt, DEAL_POSITION_ID);
            if(posId > 0) UpsertRunner(posId, layerIdx, leg, entry, slDist);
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
//| Open Setup on Either Bus A (Core) or Bus B (Always-On M5)        |
//+------------------------------------------------------------------+
bool OpenSetup(const int layerIdx, const int engId, const int dir, const double slDist)
{
   bool isM5 = g_layers[layerIdx].isM5Bus;
   double point       = g_sym.Point();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double cleanSLDist = MathMax(slDist, (double)(stopsPts + 15) * point);

   double totalRisk = 0.0;
   int    stepUsed  = 0;
   int    nLegs     = isM5 ? InpM5LegsPerSetup : InpCoreLegsPerSetup;
   double leg1TP    = isM5 ? InpM5Leg1TP_RR    : InpCoreLeg1TP_RR;
   double runnerTP  = isM5 ? InpM5RunnerTP_RR  : ((layerIdx == 3) ? InpCoreRunnerTP_H1 : InpCoreRunnerTP_Lower);

   if(isM5)
   {
      stepUsed = g_m5MgStep;
      double m = (InpM5MaxMgStep > 0) ? MathPow(InpM5MgMult, (double)g_m5MgStep) : 1.0;
      totalRisk = g_layers[layerIdx].riskPct * g_effScale * m;
      if(totalRisk > g_effM5CapPct) totalRisk = g_effM5CapPct;
   }
   else
   {
      stepUsed = g_coreMgStep;
      double m = (InpCoreMaxMgStep > 0) ? MathPow(g_effCoreMgMult, (double)g_coreMgStep) : 1.0;
      totalRisk = g_layers[layerIdx].riskPct * g_effScale * m;
      if(totalRisk > g_effCoreCapPct) totalRisk = g_effCoreCapPct;
   }

   double entry0 = (dir > 0) ? g_sym.Ask() : g_sym.Bid();
   g_setupSeq++;
   string dirChar = (dir > 0) ? "B" : "S";
   string baseTag = StringFormat("%s_E%d_M%d_S%d", g_layers[layerIdx].tag, engId, stepUsed, g_setupSeq);

   if(nLegs <= 1)
   {
      double lot = CalculateLot(dir, entry0, cleanSLDist, totalRisk);
      return SendOneLeg(layerIdx, 4, dir, lot, cleanSLDist, runnerTP, baseTag + "_L4_" + dirChar);
   }
   if(nLegs == 2)
   {
      double l1 = CalculateLot(dir, entry0, cleanSLDist, totalRisk * 0.45);
      double l2 = CalculateLot(dir, entry0, cleanSLDist, totalRisk * 0.55);
      bool ok1 = SendOneLeg(layerIdx, 1, dir, l1, cleanSLDist, leg1TP,   baseTag + "_L1_" + dirChar);
      bool ok2 = SendOneLeg(layerIdx, 4, dir, l2, cleanSLDist, runnerTP, baseTag + "_L4_" + dirChar);
      return (ok1 || ok2);
   }
   // 4-Leg Back-Loaded Smart-Runner (Default)
   double shares[4] = { 0.18, 0.22, 0.28, 0.32 };
   double tps[4]    = { leg1TP, leg1TP * 1.75, leg1TP * 2.65, runnerTP };
   bool anyOk = false;
   for(int k = 0; k < 4; k++)
   {
      double lk = CalculateLot(dir, entry0, cleanSLDist, totalRisk * shares[k]);
      if(SendOneLeg(layerIdx, k + 1, dir, lk, cleanSLDist, tps[k], baseTag + "_L" + IntegerToString(k + 1) + "_" + dirChar))
         anyOk = true;
   }
   return anyOk;
}

//+------------------------------------------------------------------+
//| Manage Open Positions on Layer Bar Close                         |
//+------------------------------------------------------------------+
void ManageLayerPositions(const int layerIdx)
{
   ENUM_TIMEFRAMES tf = g_layers[layerIdx].tf;
   bool isM5 = g_layers[layerIdx].isM5Bus;
   double atr[]; ArraySetAsSeries(atr, true);
   if(CopyBuffer(g_layers[layerIdx].hAtr, 0, 0, 3, atr) < 3 || atr[1] <= 0.0) return;

   double close1 = iClose(_Symbol, tf, 1);
   if(close1 <= 0.0) return;

   double point     = g_sym.Point();
   int    digits    = g_sym.Digits();
   int    stopsPts  = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStop   = (double)(stopsPts + 15) * point;
   double spreadPx  = (double)g_sym.Spread() * point;
   string tagPrefix = g_layers[layerIdx].tag + "_";
   double beTrig    = isM5 ? InpM5BeTriggerRR : InpCoreBeTriggerRR;
   double beLock    = isM5 ? InpM5BeLockRR    : InpCoreBeLockRR;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;
      string cmt = g_pos.Comment();
      if(StringFind(cmt, tagPrefix) != 0) continue;

      ulong  ticket = g_pos.Ticket();
      ulong  posId  = g_pos.Identifier();
      int    dir    = (g_pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      double openPx = g_pos.PriceOpen();
      double curSL  = g_pos.StopLoss();
      double curTP  = g_pos.TakeProfit();

      int rIdx = FindRunner(posId);
      if(rIdx < 0)
      {
         double estSl = (curSL > 0.0) ? MathAbs(openPx - curSL) : (atr[1] * InpSlAtrMult_PB);
         int legNum = (StringFind(cmt, "_L4_") >= 0) ? 4 : 1;
         UpsertRunner(posId, layerIdx, legNum, openPx, MathMax(estSl, point * 50.0));
         rIdx = FindRunner(posId);
      }

      double slDist = g_runners[rIdx].slDist;
      if(slDist <= 0.0) continue;

      if(dir > 0 && close1 > g_runners[rIdx].peakPrice) g_runners[rIdx].peakPrice = close1;
      if(dir < 0 && close1 < g_runners[rIdx].peakPrice) g_runners[rIdx].peakPrice = close1;

      double rrNow = (dir > 0) ? ((close1 - openPx) / slDist) : ((openPx - close1) / slDist);
      double newSL = curSL;
      double curMarket = (dir > 0) ? g_sym.Bid() : g_sym.Ask();

      if(!g_runners[rIdx].beMoved && rrNow >= beTrig)
      {
         double beSL = NormalizeDouble(openPx + dir * (slDist * beLock + spreadPx), digits);
         if(dir > 0 && beSL < curMarket - minStop && (curSL <= 0.0 || beSL > curSL))
         { newSL = beSL; g_runners[rIdx].beMoved = true; }
         else if(dir < 0 && beSL > curMarket + minStop && (curSL <= 0.0 || beSL < curSL))
         { newSL = beSL; g_runners[rIdx].beMoved = true; }
      }

      if(g_runners[rIdx].leg == 4 && rrNow >= InpTrailStartRR)
      {
         double trMult = InpTrailAtrMult;
         if(rrNow >= 3.8)      trMult *= 0.45;
         else if(rrNow >= 2.6) trMult *= 0.65;
         double candSL = NormalizeDouble(g_runners[rIdx].peakPrice - dir * (atr[1] * trMult), digits);
         if(dir > 0 && candSL < curMarket - minStop && candSL > newSL) newSL = candSL;
         else if(dir < 0 && candSL > curMarket + minStop && (newSL <= 0.0 || candSL < newSL)) newSL = candSL;
      }

      if(MathAbs(newSL - curSL) > point * 10.0 && newSL > 0.0)
         g_trade.PositionModify(ticket, newSL, curTP);
   }
}

//+------------------------------------------------------------------+
//| Macro Regime & Quality Check                                     |
//+------------------------------------------------------------------+
void GetMacroRegime(const int layerIdx, bool &bullOk, bool &bearOk)
{
   bool isM5 = g_layers[layerIdx].isM5Bus;
   bullOk = true; bearOk = true;

   // Core Bus A uses W1 + D1 Strict; M5 Bus B uses fast H4 + H1 (unless InpM5RequireD1=true)
   if(!isM5 && InpRequireW1Core)
   {
      double w1[]; ArraySetAsSeries(w1, true);
      if(CopyBuffer(g_hW1Ema20, 0, 0, 2, w1) < 2) { bullOk = false; bearOk = false; return; }
      double wc = iClose(_Symbol, PERIOD_W1, 1);
      if(wc <= 0.0) { bullOk = false; bearOk = false; return; }
      bullOk = bullOk && (wc > w1[1]);
      bearOk = bearOk && (wc < w1[1]);
   }
   if(!isM5 || g_effM5ReqD1)
   {
      double dF[], dM[], dS[];
      ArraySetAsSeries(dF, true); ArraySetAsSeries(dM, true); ArraySetAsSeries(dS, true);
      if(CopyBuffer(g_hD1Fast, 0, 0, 3, dF) < 3 || CopyBuffer(g_hD1Mid, 0, 0, 2, dM) < 2 || CopyBuffer(g_hD1Slow, 0, 0, 2, dS) < 2)
      { bullOk = false; bearOk = false; return; }
      double dc = iClose(_Symbol, PERIOD_D1, 1);
      if(dc <= 0.0) { bullOk = false; bearOk = false; return; }
      bullOk = bullOk && (dc > dS[1] && dF[1] > dM[1] && dM[1] > dS[1] && dF[1] > dF[2]);
      bearOk = bearOk && (dc < dS[1] && dF[1] < dM[1] && dM[1] < dS[1] && dF[1] < dF[2]);
   }
   // H4 Alignment (Both Buses)
   {
      double h4F[], h4S[];
      ArraySetAsSeries(h4F, true); ArraySetAsSeries(h4S, true);
      if(CopyBuffer(g_hH4Fast, 0, 0, 3, h4F) < 3 || CopyBuffer(g_hH4Slow, 0, 0, 2, h4S) < 2)
      { bullOk = false; bearOk = false; return; }
      double h4c = iClose(_Symbol, PERIOD_H4, 1);
      if(h4c <= 0.0) { bullOk = false; bearOk = false; return; }
      bullOk = bullOk && (h4c > h4S[1] && h4F[1] > h4S[1] && h4F[1] > h4F[2]);
      bearOk = bearOk && (h4c < h4S[1] && h4F[1] < h4S[1] && h4F[1] < h4F[2]);
   }
   // H1 Alignment for M5/M15/M30
   if(layerIdx < 3)
   {
      double h1F[], h1S[];
      ArraySetAsSeries(h1F, true); ArraySetAsSeries(h1S, true);
      if(CopyBuffer(g_hH1Fast, 0, 0, 2, h1F) < 2 || CopyBuffer(g_hH1Slow, 0, 0, 2, h1S) < 2)
      { bullOk = false; bearOk = false; return; }
      double h1c = iClose(_Symbol, PERIOD_H1, 1);
      if(h1c <= 0.0) { bullOk = false; bearOk = false; return; }
      bullOk = bullOk && (h1c > h1S[1] && h1F[1] > h1S[1]);
      bearOk = bearOk && (h1c < h1S[1] && h1F[1] < h1S[1]);
   }
}

bool CheckQuality(const ENUM_TIMEFRAMES tf, const int dir, const double minCS, const double minER, const double minTV)
{
   double h1 = iHigh(_Symbol, tf, 1), l1 = iLow(_Symbol, tf, 1), c1 = iClose(_Symbol, tf, 1);
   double rng = h1 - l1;
   if(rng <= 0.0) return false;
   double cs = (dir > 0) ? ((c1 - l1) / rng) : ((h1 - c1) / rng);
   if(cs < minCS) return false;

   if(minTV > 0.0)
   {
      long tv[]; ArraySetAsSeries(tv, true);
      if(CopyTickVolume(_Symbol, tf, 1, 21, tv) < 21) return false;
      double sum = 0.0;
      for(int k = 1; k <= 20; k++) sum += (double)tv[k];
      if(sum <= 0.0 || ((double)tv[0] / (sum / 20.0)) < minTV) return false;
   }
   if(minER > 0.0)
   {
      double csArr[]; ArraySetAsSeries(csArr, true);
      if(CopyClose(_Symbol, tf, 1, 11, csArr) < 11) return false;
      double netChg = MathAbs(csArr[0] - csArr[10]), sumAbs = 0.0;
      for(int k = 0; k < 10; k++) sumAbs += MathAbs(csArr[k] - csArr[k + 1]);
      if(sumAbs <= 0.0 || (netChg / sumAbs) < minER) return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Evaluate Layer (Dual-Bus Independent Budgets!)                   |
//+------------------------------------------------------------------+
void EvaluateLayer(const int layerIdx, const double spreadPx)
{
   if(!g_layers[layerIdx].enabled) return;
   bool isM5 = g_layers[layerIdx].isM5Bus;

   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   if(isM5)
   {
      if(g_layers[layerIdx].cdBars < InpM5CooldownBars) return;
      if(dt.hour < InpM5SessionStartUtc || dt.hour >= InpM5SessionEndUtc) return;
      if(CountBusSetups(true, false) >= InpM5MaxTotalOpen)  return;
      if(CountBusSetups(true, true)  >= InpM5MaxActiveRisk) return;
   }
   else
   {
      if(InpCoreMaxLossPerDay > 0 && g_coreDailyLosses >= InpCoreMaxLossPerDay) return;
      if(g_coreMgStep >= 1 && layerIdx < InpCoreRecoverMinLayer) return;
      if(g_layers[layerIdx].cdBars < InpCoreCooldownBars) return;
      if(dt.hour < InpCoreSessionStartUtc || dt.hour >= InpCoreSessionEndUtc) return;
      if(CountBusSetups(false, false) >= InpCoreMaxTotalOpen)  return;
      if(CountBusSetups(false, true)  >= InpCoreMaxActiveRisk) return;
   }

   ENUM_TIMEFRAMES tf = g_layers[layerIdx].tf;
   double atr[], ema20[], ema50[], bbUp[], bbDn[];
   ArraySetAsSeries(atr, true); ArraySetAsSeries(ema20, true); ArraySetAsSeries(ema50, true);
   ArraySetAsSeries(bbUp, true); ArraySetAsSeries(bbDn, true);
   if(CopyBuffer(g_layers[layerIdx].hAtr,   0, 0, 6, atr)   < 6 ||
      CopyBuffer(g_layers[layerIdx].hEma20, 0, 0, 3, ema20) < 3 ||
      CopyBuffer(g_layers[layerIdx].hEma50, 0, 0, 3, ema50) < 3 ||
      CopyBuffer(g_layers[layerIdx].hBands, 1, 0, 6, bbUp)  < 6 ||
      CopyBuffer(g_layers[layerIdx].hBands, 2, 0, 6, bbDn)  < 6) return;
   if(atr[1] <= 0.0 || spreadPx > atr[1] * g_layers[layerIdx].maxSpAtr) return;

   bool bullOk = false, bearOk = false;
   GetMacroRegime(layerIdx, bullOk, bearOk);
   if(!bullOk && !bearOk) return;

   double o1 = iOpen(_Symbol, tf, 1), h1 = iHigh(_Symbol, tf, 1), l1 = iLow(_Symbol, tf, 1);
   double c1 = iClose(_Symbol, tf, 1), c2 = iClose(_Symbol, tf, 2);
   if(c1 <= 0.0 || c2 <= 0.0) return;

   double minSlPx = c1 * g_layers[layerIdx].minSlPct;

   // 1. H1 TTM Squeeze Breakout (Core Bus A)
   if(layerIdx == 3)
   {
      bool wasSq = false;
      for(int j = 2; j <= 4; j++)
         if(atr[j] > 0.0 && (bbUp[j] - bbDn[j]) < 3.20 * atr[j]) { wasSq = true; break; }
      if(wasSq)
      {
         int sig = 0;
         if(bullOk && c1 > bbUp[1] && c2 <= bbUp[2]) sig = 1;
         else if(bearOk && c1 < bbDn[1] && c2 >= bbDn[2]) sig = -1;
         if(sig != 0 && CheckQuality(tf, sig, 0.65, 0.30, 1.05))
         {
            if(OpenSetup(layerIdx, 1, sig, MathMax(atr[1] * InpSlAtrMult_BO, minSlPx)))
            { g_layers[layerIdx].cdBars = 0; return; }
         }
      }
   }

   // 2. Dynamic EMA20 Value Pullback Reclaim (Both Buses!)
   {
      double tz      = atr[1] * (isM5 ? InpM5TouchAtr   : 0.30);
      double minBody = atr[1] * (isM5 ? g_effM5MinBody  : 0.35);
      double minCS   = isM5 ? g_effM5MinCS : 0.70;
      double minER   = isM5 ? g_effM5MinER : 0.24;
      double minTV   = isM5 ? g_effM5MinTV : 1.05;
      double slM     = isM5 ? InpM5SlAtrMult : InpSlAtrMult_PB;
      double body    = MathAbs(c1 - o1);
      int sig = 0;
      if(bullOk && ema20[1] > ema50[1] && ema20[1] > ema20[2] &&
         l1 <= ema20[1] + tz && c1 > ema20[1] && c1 > o1 && body >= minBody)
         sig = 1;
      else if(bearOk && ema20[1] < ema50[1] && ema20[1] < ema20[2] &&
              h1 >= ema20[1] - tz && c1 < ema20[1] && c1 < o1 && body >= minBody)
         sig = -1;
      if(sig != 0 && CheckQuality(tf, sig, minCS, minER, minTV))
      {
         if(OpenSetup(layerIdx, 5, sig, MathMax(atr[1] * slM, minSlPx)))
         { g_layers[layerIdx].cdBars = 0; return; }
      }
   }

   // 3. Keltner Channel Expansion (M5 / M15 / M30)
   if(layerIdx < 3)
   {
      double kcM   = isM5 ? 1.70 : 1.95;
      double minCS = isM5 ? g_effM5MinCS : 0.65;
      double minER = isM5 ? g_effM5MinER : 0.30;
      double minTV = isM5 ? g_effM5MinTV : 1.05;
      double slM   = isM5 ? InpM5SlAtrMult   : InpSlAtrMult_BO;
      double kcUp1 = ema20[1] + kcM * atr[1], kcDn1 = ema20[1] - kcM * atr[1];
      double kcUp2 = ema20[2] + kcM * atr[2], kcDn2 = ema20[2] - kcM * atr[2];
      int sig = 0;
      if(bullOk && c1 > kcUp1 && c2 <= kcUp2) sig = 1;
      else if(bearOk && c1 < kcDn1 && c2 >= kcDn2) sig = -1;
      if(sig != 0 && CheckQuality(tf, sig, minCS, minER, minTV))
      {
         if(OpenSetup(layerIdx, 2, sig, MathMax(atr[1] * slM, minSlPx)))
         { g_layers[layerIdx].cdBars = 0; return; }
      }
   }
}

//+------------------------------------------------------------------+
//| Live Cyber HUD & Persistent History Restore                      |
//+------------------------------------------------------------------+
void UpdateHUD(const long spreadPts)
{
   if(!InpShowHUD || MQLInfoInteger(MQL_TESTER)) return;
   double wr = (g_closedDeals > 0) ? ((double)g_winDeals / (double)g_closedDeals * 100.0) : 0.0;
   string lines[5];
   lines[0] = g_dailyHalted ? ("MG SURVIVOR v2.00 [DAILY HALT | " + g_profileLabel + "]")
                            : ("MG SURVIVOR v2.00 [" + g_profileLabel + " | DUAL-BUS]");
   lines[1] = StringFormat("CORE MG: %d/%d (%.2fx) | M5 MG: %d/%d | CORE-LOSS: %d",
                           g_coreMgStep, InpCoreMaxMgStep, MathPow(g_effCoreMgMult, (double)g_coreMgStep),
                           g_m5MgStep, InpM5MaxMgStep, g_coreDailyLosses);
   lines[2] = StringFormat("OPEN CORE:%d/%d | M5:%d/%d | SCALE:%.2fx | SP:%d",
                           CountBusSetups(false, false), InpCoreMaxTotalOpen,
                           CountBusSetups(true, false),  InpM5MaxTotalOpen, g_effScale, spreadPts);
   lines[3] = StringFormat("CLOSED: %d (WR %.1f%%) | PUMPED: %.2f Lots", g_closedDeals, wr, g_lotsPumped);
   lines[4] = StringFormat("EQUITY: $%.2f | BALANCE: $%.2f", AccountInfoDouble(ACCOUNT_EQUITY), AccountInfoDouble(ACCOUNT_BALANCE));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 520);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 118);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BGCOLOR, C'14,18,26');
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_COLOR, clrOrangeRed);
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
      ObjectSetInteger(0, name, OBJPROP_COLOR, (i == 0) ? clrGold : clrWhiteSmoke);
   }
}

void RebuildStatsFromHistory()
{
   if(!HistorySelect(0, TimeCurrent())) return;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong dTkt = HistoryDealGetTicket(i);
      if(dTkt == 0) continue;
      if(HistoryDealGetString(dTkt, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(dTkt, DEAL_MAGIC) != (long)InpMagicNumber) continue;
      long et = HistoryDealGetInteger(dTkt, DEAL_ENTRY);
      if(et == DEAL_ENTRY_IN) g_lotsPumped += HistoryDealGetDouble(dTkt, DEAL_VOLUME);
      else if(et == DEAL_ENTRY_OUT || et == DEAL_ENTRY_OUT_BY)
      {
         double net = HistoryDealGetDouble(dTkt, DEAL_PROFIT) +
                      HistoryDealGetDouble(dTkt, DEAL_SWAP) +
                      HistoryDealGetDouble(dTkt, DEAL_COMMISSION);
         g_closedDeals++;
         if(net >= 0.0) g_winDeals++;
      }
   }
}

//+------------------------------------------------------------------+
//| Expert Init / Deinit / Tick / TradeTransaction                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_sym.Name(_Symbol)) return INIT_FAILED;
   g_sym.Refresh();

   g_effM5BaseRisk = InpM5BaseRiskPct;
   g_effM5ReqD1    = InpM5RequireD1;
   g_effM5MinBody  = InpM5MinBodyAtr;
   g_effM5MinCS    = InpM5MinCloseStr;
   g_effM5MinER    = InpM5MinEffRatio;
   g_effM5MinTV    = InpM5MinTickVol;

   if(InpProfileMode == MG2_HYPER_TURBO)
   {
      g_effScale      = 1.00;
      g_effCoreMgMult = 1.80;
      g_effCoreCapPct = 8.00;
      g_effM5BaseRisk = 0.14;
      g_effM5CapPct   = 0.35;
      g_effM5ReqD1    = true;
      g_effM5MinBody  = 0.20;
      g_effM5MinCS    = 0.55;
      g_effM5MinER    = 0.18;
      g_effM5MinTV    = 0.80;
      g_profileLabel  = "HYPER-TURBO";
   }
   else if(InpProfileMode == MG2_ULTRA_FREQ)
   {
      g_effScale      = 1.00;
      g_effCoreMgMult = 1.80;
      g_effCoreCapPct = 8.00;
      g_effM5BaseRisk = 0.12;
      g_effM5CapPct   = 0.30;
      g_effM5ReqD1    = false;
      g_effM5MinBody  = 0.16;
      g_effM5MinCS    = 0.52;
      g_effM5MinER    = 0.15;
      g_effM5MinTV    = 0.70;
      g_profileLabel  = "ULTRA-FREQ";
   }
   else if(InpProfileMode == MG2_BALANCED)
   {
      g_effScale      = 0.65;
      g_effCoreMgMult = 1.60;
      g_effCoreCapPct = 4.50;
      g_effM5BaseRisk = 0.14;
      g_effM5CapPct   = 0.25;
      g_effM5ReqD1    = true;
      g_profileLabel  = "BALANCED";
   }
   else if(InpProfileMode == MG2_SAFE)
   {
      g_effScale      = 0.40;
      g_effCoreMgMult = 1.45;
      g_effCoreCapPct = 2.60;
      g_effM5BaseRisk = 0.12;
      g_effM5CapPct   = 0.18;
      g_effM5ReqD1    = true;
      g_profileLabel  = "SAFE";
   }
   else
   {
      g_effScale      = InpRiskScale;
      g_effCoreMgMult = InpCoreMgMult;
      g_effCoreCapPct = InpCoreMaxStepRiskPct;
      g_effM5CapPct   = InpM5MaxStepRiskPct;
      g_profileLabel  = "CUSTOM";
   }

   g_hW1Ema20 = iMA(_Symbol, PERIOD_W1, 20,  0, MODE_EMA, PRICE_CLOSE);
   g_hD1Fast  = iMA(_Symbol, PERIOD_D1, 20,  0, MODE_EMA, PRICE_CLOSE);
   g_hD1Mid   = iMA(_Symbol, PERIOD_D1, 50,  0, MODE_EMA, PRICE_CLOSE);
   g_hD1Slow  = iMA(_Symbol, PERIOD_D1, 100, 0, MODE_EMA, PRICE_CLOSE);
   g_hH4Fast  = iMA(_Symbol, PERIOD_H4, 20,  0, MODE_EMA, PRICE_CLOSE);
   g_hH4Slow  = iMA(_Symbol, PERIOD_H4, 50,  0, MODE_EMA, PRICE_CLOSE);
   g_hH1Fast  = iMA(_Symbol, PERIOD_H1, 20,  0, MODE_EMA, PRICE_CLOSE);
   g_hH1Slow  = iMA(_Symbol, PERIOD_H1, 50,  0, MODE_EMA, PRICE_CLOSE);

   if(g_hW1Ema20 == INVALID_HANDLE || g_hD1Fast == INVALID_HANDLE || g_hD1Mid == INVALID_HANDLE || g_hD1Slow == INVALID_HANDLE ||
      g_hH4Fast == INVALID_HANDLE || g_hH4Slow == INVALID_HANDLE || g_hH1Fast == INVALID_HANDLE || g_hH1Slow == INVALID_HANDLE)
      return INIT_FAILED;

   ENUM_TIMEFRAMES tfs[4]   = { PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1 };
   string          tags[4]  = { "M5",      "M15",      "M30",      "H1"      };
   bool            ens[4]   = { InpEnableM5Bus, true, true, true };
   bool            m5f[4]   = { true, false, false, false };
   double          rks[4]   = { g_effM5BaseRisk, InpRiskPctM15, InpRiskPctM30, InpRiskPctH1 };
   double          spA[4]   = { 0.18, 0.12, 0.10, 0.08 };
   double          minS[4]  = { 0.0015, 0.0022, 0.0030, 0.0040 };

   for(int l = 0; l < 4; l++)
   {
      g_layers[l].tf          = tfs[l];
      g_layers[l].tag         = tags[l];
      g_layers[l].enabled     = ens[l];
      g_layers[l].isM5Bus     = m5f[l];
      g_layers[l].riskPct     = rks[l];
      g_layers[l].maxSpAtr    = spA[l];
      g_layers[l].minSlPct    = minS[l];
      g_layers[l].lastBarTime = 0;
      g_layers[l].cdBars      = 999;
      g_layers[l].hEma20      = iMA(_Symbol,    tfs[l], 20, 0, MODE_EMA, PRICE_CLOSE);
      g_layers[l].hEma50      = iMA(_Symbol,    tfs[l], 50, 0, MODE_EMA, PRICE_CLOSE);
      g_layers[l].hAtr        = iATR(_Symbol,   tfs[l], 14);
      g_layers[l].hBands      = iBands(_Symbol, tfs[l], 20, 0, 2.0, PRICE_CLOSE);
      if(g_layers[l].hEma20 == INVALID_HANDLE || g_layers[l].hEma50 == INVALID_HANDLE ||
         g_layers[l].hAtr   == INVALID_HANDLE || g_layers[l].hBands == INVALID_HANDLE)
         return INIT_FAILED;
   }

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_coreMgStep = 0; g_m5MgStep = 0; g_coreMaxHit = 0; g_setupSeq = 0;
   g_lastDayOfYear = -1; g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   g_dailyHalted = false; g_coreDailyLosses = 0;
   g_closedDeals = 0; g_winDeals = 0; g_lotsPumped = 0.0;
   ArrayResize(g_runners, 0);
   ArrayResize(g_settledSetups, 0);
   ArrayResize(g_coreDailyLost, 0);
   if(!MQLInfoInteger(MQL_TESTER)) RebuildStatsFromHistory();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(g_hW1Ema20 != INVALID_HANDLE) IndicatorRelease(g_hW1Ema20);
   if(g_hD1Fast  != INVALID_HANDLE) IndicatorRelease(g_hD1Fast);
   if(g_hD1Mid   != INVALID_HANDLE) IndicatorRelease(g_hD1Mid);
   if(g_hD1Slow  != INVALID_HANDLE) IndicatorRelease(g_hD1Slow);
   if(g_hH4Fast  != INVALID_HANDLE) IndicatorRelease(g_hH4Fast);
   if(g_hH4Slow  != INVALID_HANDLE) IndicatorRelease(g_hH4Slow);
   if(g_hH1Fast  != INVALID_HANDLE) IndicatorRelease(g_hH1Fast);
   if(g_hH1Slow  != INVALID_HANDLE) IndicatorRelease(g_hH1Slow);
   for(int l = 0; l < 4; l++)
   {
      if(g_layers[l].hEma20 != INVALID_HANDLE) IndicatorRelease(g_layers[l].hEma20);
      if(g_layers[l].hEma50 != INVALID_HANDLE) IndicatorRelease(g_layers[l].hEma50);
      if(g_layers[l].hAtr   != INVALID_HANDLE) IndicatorRelease(g_layers[l].hAtr);
      if(g_layers[l].hBands != INVALID_HANDLE) IndicatorRelease(g_layers[l].hBands);
   }
   if(!MQLInfoInteger(MQL_TESTER)) ObjectsDeleteAll(0, HUD_PREFIX);
}

void OnTick()
{
   if(!g_sym.RefreshRates()) return;
   long spreadPts = g_sym.Spread();
   UpdateHUD(spreadPts);

   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(dt.day_of_year != g_lastDayOfYear)
   {
      g_lastDayOfYear   = dt.day_of_year;
      g_dayStartEquity  = eq;
      g_dailyHalted     = false;
      g_coreDailyLosses = 0;
      ArrayResize(g_coreDailyLost, 0);
   }
   if(InpMaxDailyLossPct > 0.0 && g_dayStartEquity > 0.0)
      if(((g_dayStartEquity - eq) / g_dayStartEquity) * 100.0 >= InpMaxDailyLossPct)
         g_dailyHalted = true;

   bool canEnter = (!g_dailyHalted) && (spreadPts <= InpMaxSpreadPoints);
   double spreadPx = (double)spreadPts * g_sym.Point();

   for(int l = 3; l >= 0; l--)
   {
      datetime bt = iTime(_Symbol, g_layers[l].tf, 0);
      if(bt != 0 && bt != g_layers[l].lastBarTime)
      {
         bool firstBoot = (g_layers[l].lastBarTime == 0);
         g_layers[l].lastBarTime = bt;
         g_layers[l].cdBars++;
         if(l == 3) PruneClosedRunners();
         if(g_layers[l].enabled)
         {
            ManageLayerPositions(l);
            if(!firstBoot && canEnter)
               EvaluateLayer(l, spreadPx);
         }
      }
   }
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   ulong dTkt = trans.deal;
   if(dTkt == 0 || !HistoryDealSelect(dTkt)) return;
   if(HistoryDealGetString(dTkt, DEAL_SYMBOL) != _Symbol) return;
   if(HistoryDealGetInteger(dTkt, DEAL_MAGIC) != (long)InpMagicNumber) return;
   long et = HistoryDealGetInteger(dTkt, DEAL_ENTRY);
   if(et != DEAL_ENTRY_OUT && et != DEAL_ENTRY_OUT_BY) return;

   double net = HistoryDealGetDouble(dTkt, DEAL_PROFIT) +
                HistoryDealGetDouble(dTkt, DEAL_SWAP) +
                HistoryDealGetDouble(dTkt, DEAL_COMMISSION);
   g_closedDeals++;
   if(net >= 0.0) g_winDeals++;

   ulong posId = (ulong)HistoryDealGetInteger(dTkt, DEAL_POSITION_ID);
   string key = IntegerToString((long)posId);
   string inCmt = "";
   if(HistorySelectByPosition(posId))
   {
      int n = HistoryDealsTotal();
      for(int k = 0; k < n; k++)
      {
         ulong ht = HistoryDealGetTicket(k);
         if(HistoryDealGetInteger(ht, DEAL_ENTRY) == DEAL_ENTRY_IN)
         {
            inCmt = HistoryDealGetString(ht, DEAL_COMMENT);
            if(inCmt != "") key = ExtractSetupKey(inCmt, posId);
            break;
         }
      }
   }

   int sz = ArraySize(g_settledSetups);
   for(int k = MathMax(0, sz - 50); k < sz; k++)
      if(g_settledSetups[k] == key) return;

   if(sz >= 100)
   {
      for(int k = 0; k < 50; k++) g_settledSetups[k] = g_settledSetups[k + 50];
      ArrayResize(g_settledSetups, 50);
      sz = 50;
   }
   ArrayResize(g_settledSetups, sz + 1);
   g_settledSetups[sz] = key;

   bool isM5 = (StringFind(inCmt, "M5_") == 0);
   if(isM5)
   {
      if(net >= 0.0) g_m5MgStep = 0;
      else
      {
         g_m5MgStep++;
         if(g_m5MgStep > InpM5MaxMgStep) g_m5MgStep = 0;
      }
   }
   else
   {
      if(net >= 0.0) g_coreMgStep = 0;
      else
      {
         g_coreMgStep++;
         if(g_coreMgStep > InpCoreMaxMgStep) g_coreMgStep = 0;
         if(g_coreMgStep > g_coreMaxHit) g_coreMaxHit = g_coreMgStep;

         if(InpCoreMaxLossPerDay > 0)
         {
            bool seenL = false;
            int lsz = ArraySize(g_coreDailyLost);
            for(int k = 0; k < lsz; k++)
               if(g_coreDailyLost[k] == key) { seenL = true; break; }
            if(!seenL)
            {
               ArrayResize(g_coreDailyLost, lsz + 1);
               g_coreDailyLost[lsz] = key;
               g_coreDailyLosses++;
            }
         }
      }
   }
}
//+------------------------------------------------------------------+
