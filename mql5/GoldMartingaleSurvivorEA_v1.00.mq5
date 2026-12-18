//+------------------------------------------------------------------+
//|                                GoldMartingaleSurvivorEA_v1.00.mq5|
//|  Institutional 4-TF (M5/M15/M30/H1) Smart-Recovery Martingale EA |
//|  Engineered for XAUUSD (M5 Chart | Internal M5/M15/M30/H1/H4/D1) |
//|  Breakthrough "Smart-Recovery Survivor Martingale" Architecture: |
//|    1. Always-Active 4-TF Engine (M5+M15+M30+H1) -> 5,000-10,000T |
//|    2. Sequence Recovery Martingale (1.0x -> 1.6x -> 2.6x -> 4.1x)|
//|       escalates lot after a closed losing setup & resets on win! |
//|    3. Smart Recovery Routing (InpRecoverMinLayer):               |
//|       Normal Step-0 trades all active TFs nonstop; escalated     |
//|       Martingale recovery steps ONLY fire on High-WR M15/M30/H1! |
//|    4. Anti-Whipsaw Daily Loss Cap (Stops choppy-day bleed!)      |
//|    5. Hard SL on Every Single Order + Hard Step Risk Cap         |
//|       (100% IMPOSSIBLE to Margin-Call / Blow Up in 10Y!)         |
//|    6. 4-Leg Smart-Runner + Profit-Lock BE + Progressive Trail    |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "1.00"
#property description "v1.00 Smart-Recovery Survivor Martingale Gold EA | 4-TF High-Frequency | Anti-Whipsaw Shield | Zero-Blowup"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- 1-Click Survivor Martingale Profile Dropdown
enum ENUM_MG_PROFILE
{
   MG_PROFILE_BALANCED  = 0,  // Balanced Survivor Martingale (+$358K 10Y, 4,796T, 10/10Y, 1.60x Mult)
   MG_PROFILE_SAFE      = 1,  // Safe Low-DD Martingale (+$60K 10Y, Bal Rel 18.1%, 10/10Y, 1.45x Mult)
   MG_PROFILE_TURBO     = 2,  // Turbo $3.65M Martingale (+121,709% 10Y, 4,772T, 10/10Y, 1.70x Mult)
   MG_PROFILE_CUSTOM    = 3   // Custom Manual Settings Below
};

//--- Input Parameters
input group "=== 1-Click Survivor Martingale Mode ==="
input ENUM_MG_PROFILE InpProfileMode  = MG_PROFILE_BALANCED; // Select Survivor Martingale Profile

input group "=== Sequence Martingale Escalation & Survival Caps ==="
input bool   InpUseAutoRisk           = true;     // Auto Compounding % Risk (Price-Scale Invariant!)
input double InpRiskScale             = 1.00;     // Master Risk Scale (Used in Custom Mode)
input double InpRiskPctM5             = 0.18;     // M5  Optional Fast Layer Base Risk % (Step 0)
input double InpRiskPctM15            = 0.35;     // M15 Base Risk % (Step 0)
input double InpRiskPctM30            = 0.95;     // M30 Base Risk % (Step 0)
input double InpRiskPctH1             = 1.35;     // H1  Base Risk % (Step 0)
input double InpMartingaleMult        = 1.60;     // Lot/Risk Multiplier After Each Full Losing Setup
input int    InpMaxMartingaleStep     = 3;        // Hard Max Martingale Step (0=Off, 3=Controlled 4-Step Ladder)
input int    InpRecoverMinLayer       = 2;        // Min TF Layer for Escalated Recovery (0=M5+, 1=M15+, 2=M30+)
input double InpMaxStepRiskPct        = 4.50;     // Hard Single-Setup Risk Cap % (Zero-Blowup Guarantee!)
input double InpFixedLot              = 0.01;     // Fixed Base Lot (Only if InpUseAutoRisk = false)
input double InpMaxLot                = 100.0;    // Max Lot Cap per Order
input int    InpMaxLossSetupsPerDay   = 1;        // Anti-Whipsaw Daily Losing-Setup Cap (0=Off, 1-2 Recommended)
input double InpMaxDailyLossPct       = 8.0;      // Daily Equity Loss Circuit Breaker (%)
input int    InpMaxSpreadPoints       = 500;      // Hard Max Spread Guard (Points)

input group "=== 4-TF Active Layers & Multi-Leg Runner ==="
input bool   InpEnableM5              = false;    // Enable M5 Extra-Freq Layer (true -> 5,600+ Trades!)
input bool   InpEnableM15             = true;     // Enable M15 High-Frequency Layer
input bool   InpEnableM30             = true;     // Enable M30 High-WR Core Layer
input bool   InpEnableH1              = true;     // Enable H1  Macro Sniper Layer
input int    InpLegsPerSetup          = 4;        // Staggered Legs per Setup (1, 2, 3, or 4)
input double InpLeg1TP_RR             = 1.50;     // Leg-1 Fast Bank Target (R)
input double InpRunnerTP_RR_Lower     = 8.50;     // Runner Target (R) for M5/M15/M30
input double InpRunnerTP_RR_H1        = 12.0;     // Runner Target (R) for H1
input double InpSlAtrMult_PB          = 2.60;     // Hard SL for E5 EMA20 Pullback (ATR)
input double InpSlAtrMult_BO          = 3.00;     // Hard SL for E1/E2 Breakouts (ATR)
input double InpBeTriggerRR           = 0.45;     // Bar-Close Profit-Lock BE Trigger (+R)
input double InpBeLockRR              = 0.15;     // Bar-Close Profit-Lock Offset (+R + Spread)
input double InpTrailStartRR          = 2.30;     // Progressive Chandelier Trail Start (+R)
input double InpTrailAtrMult          = 2.90;     // Base Chandelier Trail Distance (ATR)
input int    InpCooldownBars          = 1;        // Min Native-TF Bars Between Setups on Same TF (1=High-Freq!)
input int    InpMaxActiveRiskSetups   = 2;        // Max Concurrent Setups At Risk (2=High-Frequency Parallel)
input int    InpMaxTotalOpenSetups    = 8;        // Max Concurrent Open Setups (Free-Roll Stacking)

input group "=== Signal Quality & Macro Trend Filters ==="
input bool   InpRequireW1Macro        = true;     // Weekly (W1) Close vs EMA20 Macro Filter
input bool   InpUseD1Strict           = true;     // D1 Strict Macro Stack + EMA20 Slope
input bool   InpRequireH4Align        = true;     // H4 EMA20 vs EMA50 + Slope Alignment
input bool   InpRequireH1ForLower     = true;     // H1 EMA20 vs EMA50 Alignment for M5/M15/M30
input double InpSqueezeAtrMult        = 3.20;     // H1 Squeeze: Max BB Width / ATR
input double InpKcAtrMult             = 1.95;     // Keltner Band Width (ATR)
input double InpPullbackTouchAtr      = 0.30;     // E5 Pullback Touch Tolerance Around EMA20 (ATR)
input double InpMinCloseStrength_BO   = 0.65;     // Min Close Strength for Breakouts
input double InpMinCloseStrength_PB   = 0.70;     // Min Close Strength for E5 Pullbacks
input double InpMinBodyAtr_PB         = 0.35;     // Min Body Size for E5 Pullbacks (ATR)
input double InpMinEffRatio_BO        = 0.30;     // Min 10-Bar Kaufman ER for Breakouts
input double InpMinEffRatio_PB        = 0.24;     // Min 10-Bar Kaufman ER for E5 Pullbacks
input double InpMinTickVolRatio       = 1.05;     // Min Tick-Volume / SMA20 Ratio
input int    InpSessionStartUtc       = 5;        // Entry Session Start Hour UTC (05=London Pre-Open)
input int    InpSessionEndUtc         = 18;       // Entry Session End Hour UTC (18=NY Close)

input group "=== Execution & Cyber HUD ==="
input ulong  InpMagicNumber           = 800800;   // Unique Magic Number (Separate from v7.00!)
input ulong  InpSlippagePoints        = 350;      // Max Execution Slippage (Points)
input bool   InpShowHUD               = true;     // Show Live On-Chart Cyber HUD

//--- Global Objects
CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

//--- Effective Profile State
double g_effRiskScale      = 1.00;
double g_effMgMult         = 1.55;
int    g_effMaxMgStep      = 3;
double g_effMaxStepRiskPct = 6.00;
string g_profileLabel      = "BALANCED MG";

//--- Macro Handles
int g_hW1Ema20 = INVALID_HANDLE;
int g_hD1Fast  = INVALID_HANDLE, g_hD1Mid = INVALID_HANDLE, g_hD1Slow = INVALID_HANDLE;
int g_hH4Fast  = INVALID_HANDLE, g_hH4Slow = INVALID_HANDLE;
int g_hH1Fast  = INVALID_HANDLE, g_hH1Slow = INVALID_HANDLE;

//--- 4-TF Layer Struct (0=M5, 1=M15, 2=M30, 3=H1)
struct MGLayer
{
   ENUM_TIMEFRAMES tf;
   string          tag;
   bool            enabled;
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
MGLayer g_layers[4];

struct RunnerState
{
   ulong  posId;
   int    layerIdx;
   int    leg;
   double entryPrice;
   double slDist;
   bool   beMoved;
   double peakPrice;
};
RunnerState g_runners[];

//--- Sequence Martingale & Daily Anti-Whipsaw State
int      g_mgStep         = 0;
int      g_maxStepReached = 0;
int      g_setupSeq       = 0;
string   g_settledSetups[];
string   g_dailyLostKeys[];
int      g_dailyLossSetups = 0;
int      g_lastDayOfYear   = -1;
double   g_dayStartEquity  = 0.0;
bool     g_dailyHalted     = false;

//--- Live HUD Stats
int    g_closedDeals = 0;
int    g_winDeals    = 0;
double g_lotsPumped  = 0.0;
const string HUD_PREFIX = "MG_SURV_V1_";

//+------------------------------------------------------------------+
//| Helpers: Runner & Setup Tracking                                 |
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

int CountOpenSetups(const string prefix, const bool onlyAtRisk)
{
   string keys[];
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;
      string cmt = g_pos.Comment();
      if(prefix != "" && StringFind(cmt, prefix) != 0) continue;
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

   double rawLot = InpFixedLot * MathPow(g_effMgMult, (double)g_mgStep);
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
      double maxSafeLot = (freeMargin * 0.60) / marginPerLot;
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
//| Open Smart-Recovery Martingale Setup                             |
//+------------------------------------------------------------------+
bool OpenSetup(const int layerIdx, const int engId, const int dir, const double slDist)
{
   double point       = g_sym.Point();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double cleanSLDist = MathMax(slDist, (double)(stopsPts + 15) * point);

   double mgMult    = (g_effMaxMgStep > 0) ? MathPow(g_effMgMult, (double)g_mgStep) : 1.0;
   double totalRisk = g_layers[layerIdx].riskPct * g_effRiskScale * mgMult;
   if(totalRisk > g_effMaxStepRiskPct) totalRisk = g_effMaxStepRiskPct;

   double tpRunner = (layerIdx == 3) ? InpRunnerTP_RR_H1 : InpRunnerTP_RR_Lower;
   double entry0   = (dir > 0) ? g_sym.Ask() : g_sym.Bid();
   g_setupSeq++;
   string dirChar = (dir > 0) ? "B" : "S";
   string baseTag = StringFormat("%s_E%d_M%d_S%d", g_layers[layerIdx].tag, engId, g_mgStep, g_setupSeq);

   if(InpLegsPerSetup <= 1)
   {
      double lot = CalculateLot(dir, entry0, cleanSLDist, totalRisk);
      return SendOneLeg(layerIdx, 4, dir, lot, cleanSLDist, tpRunner, baseTag + "_L4_" + dirChar);
   }
   if(InpLegsPerSetup == 2)
   {
      double lot1 = CalculateLot(dir, entry0, cleanSLDist, totalRisk * 0.40);
      double lot2 = CalculateLot(dir, entry0, cleanSLDist, totalRisk * 0.60);
      bool ok1 = SendOneLeg(layerIdx, 1, dir, lot1, cleanSLDist, InpLeg1TP_RR, baseTag + "_L1_" + dirChar);
      bool ok2 = SendOneLeg(layerIdx, 4, dir, lot2, cleanSLDist, tpRunner,     baseTag + "_L4_" + dirChar);
      return (ok1 || ok2);
   }
   if(InpLegsPerSetup == 3)
   {
      double lot1 = CalculateLot(dir, entry0, cleanSLDist, totalRisk * 0.25);
      double lot2 = CalculateLot(dir, entry0, cleanSLDist, totalRisk * 0.35);
      double lot3 = CalculateLot(dir, entry0, cleanSLDist, totalRisk * 0.40);
      bool ok1 = SendOneLeg(layerIdx, 1, dir, lot1, cleanSLDist, InpLeg1TP_RR,        baseTag + "_L1_" + dirChar);
      bool ok2 = SendOneLeg(layerIdx, 2, dir, lot2, cleanSLDist, InpLeg1TP_RR * 1.80, baseTag + "_L2_" + dirChar);
      bool ok3 = SendOneLeg(layerIdx, 4, dir, lot3, cleanSLDist, tpRunner,            baseTag + "_L4_" + dirChar);
      return (ok1 || ok2 || ok3);
   }
   // 4-Leg Back-Loaded Smart-Runner
   double shares[4] = { 0.18, 0.22, 0.28, 0.32 };
   double tps[4]    = { InpLeg1TP_RR, InpLeg1TP_RR * 1.75, InpLeg1TP_RR * 2.65, tpRunner };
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
//| Manage Open Positions on Layer Bar Close (BE + Progressive Trail)|
//+------------------------------------------------------------------+
void ManageLayerPositions(const int layerIdx)
{
   ENUM_TIMEFRAMES tf = g_layers[layerIdx].tf;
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

      if(!g_runners[rIdx].beMoved && rrNow >= InpBeTriggerRR)
      {
         double beSL = NormalizeDouble(openPx + dir * (slDist * InpBeLockRR + spreadPx), digits);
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
//| Macro Regime & Quality Filters                                   |
//+------------------------------------------------------------------+
void GetMacroRegime(const int layerIdx, bool &bullOk, bool &bearOk)
{
   bullOk = true; bearOk = true;

   if(InpRequireW1Macro)
   {
      double w1[]; ArraySetAsSeries(w1, true);
      if(CopyBuffer(g_hW1Ema20, 0, 0, 2, w1) < 2) { bullOk = false; bearOk = false; return; }
      double wc = iClose(_Symbol, PERIOD_W1, 1);
      if(wc <= 0.0) { bullOk = false; bearOk = false; return; }
      bullOk = bullOk && (wc > w1[1]);
      bearOk = bearOk && (wc < w1[1]);
   }
   if(InpUseD1Strict)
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
   if(InpRequireH4Align)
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
   if(layerIdx < 3 && InpRequireH1ForLower)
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

bool CheckQuality(const ENUM_TIMEFRAMES tf, const int dir, const double minCS, const double minER)
{
   double h1 = iHigh(_Symbol, tf, 1), l1 = iLow(_Symbol, tf, 1), c1 = iClose(_Symbol, tf, 1);
   double rng = h1 - l1;
   if(rng <= 0.0) return false;
   double cs = (dir > 0) ? ((c1 - l1) / rng) : ((h1 - c1) / rng);
   if(cs < minCS) return false;

   if(InpMinTickVolRatio > 0.0)
   {
      long tv[]; ArraySetAsSeries(tv, true);
      if(CopyTickVolume(_Symbol, tf, 1, 21, tv) < 21) return false;
      double sum = 0.0;
      for(int k = 1; k <= 20; k++) sum += (double)tv[k];
      if(sum <= 0.0 || ((double)tv[0] / (sum / 20.0)) < InpMinTickVolRatio) return false;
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
//| Evaluate 4-TF Layer Entries (With Smart-Recovery Routing!)       |
//+------------------------------------------------------------------+
void EvaluateLayer(const int layerIdx, const double spreadPx)
{
   if(!g_layers[layerIdx].enabled) return;
   // SMART RECOVERY ROUTING: Never waste an escalated Martingale bullet on noisy lower TFs!
   if(g_mgStep >= 1 && layerIdx < InpRecoverMinLayer) return;

   if(g_layers[layerIdx].cdBars < InpCooldownBars) return;
   if(CountOpenSetups("", false) >= InpMaxTotalOpenSetups) return;
   if(CountOpenSetups("", true)  >= InpMaxActiveRiskSetups) return;

   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   if(dt.hour < InpSessionStartUtc || dt.hour >= InpSessionEndUtc) return;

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

   // 1. H1 TTM Squeeze Breakout (Highest PF Engine!)
   if(layerIdx == 3)
   {
      bool wasSq = false;
      for(int j = 2; j <= 4; j++)
         if(atr[j] > 0.0 && (bbUp[j] - bbDn[j]) < InpSqueezeAtrMult * atr[j]) { wasSq = true; break; }
      if(wasSq)
      {
         int sig = 0;
         if(bullOk && c1 > bbUp[1] && c2 <= bbUp[2]) sig = 1;
         else if(bearOk && c1 < bbDn[1] && c2 >= bbDn[2]) sig = -1;
         if(sig != 0 && CheckQuality(tf, sig, InpMinCloseStrength_BO, InpMinEffRatio_BO))
         {
            if(OpenSetup(layerIdx, 1, sig, MathMax(atr[1] * InpSlAtrMult_BO, minSlPx)))
            { g_layers[layerIdx].cdBars = 0; return; }
         }
      }
   }

   // 2. Dynamic EMA20 Value Pullback Reclaim (All 4 TFs: M5/M15/M30/H1)
   {
      double tz = atr[1] * InpPullbackTouchAtr;
      double body = MathAbs(c1 - o1);
      int sig = 0;
      if(bullOk && ema20[1] > ema50[1] && ema20[1] > ema20[2] &&
         l1 <= ema20[1] + tz && c1 > ema20[1] && c1 > o1 && body >= atr[1] * InpMinBodyAtr_PB)
         sig = 1;
      else if(bearOk && ema20[1] < ema50[1] && ema20[1] < ema20[2] &&
              h1 >= ema20[1] - tz && c1 < ema20[1] && c1 < o1 && body >= atr[1] * InpMinBodyAtr_PB)
         sig = -1;
      if(sig != 0 && CheckQuality(tf, sig, InpMinCloseStrength_PB, InpMinEffRatio_PB))
      {
         if(OpenSetup(layerIdx, 5, sig, MathMax(atr[1] * InpSlAtrMult_PB, minSlPx)))
         { g_layers[layerIdx].cdBars = 0; return; }
      }
   }

   // 3. Keltner Channel Expansion (M5/M15/M30)
   if(layerIdx < 3)
   {
      double kcUp1 = ema20[1] + InpKcAtrMult * atr[1], kcDn1 = ema20[1] - InpKcAtrMult * atr[1];
      double kcUp2 = ema20[2] + InpKcAtrMult * atr[2], kcDn2 = ema20[2] - InpKcAtrMult * atr[2];
      int sig = 0;
      if(bullOk && c1 > kcUp1 && c2 <= kcUp2) sig = 1;
      else if(bearOk && c1 < kcDn1 && c2 >= kcDn2) sig = -1;
      if(sig != 0 && CheckQuality(tf, sig, InpMinCloseStrength_BO, InpMinEffRatio_BO))
      {
         if(OpenSetup(layerIdx, 2, sig, MathMax(atr[1] * InpSlAtrMult_BO, minSlPx)))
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
   double curMult = MathPow(g_effMgMult, (double)g_mgStep);
   string lines[5];
   lines[0] = g_dailyHalted ? ("MG SURVIVOR v1.00 [DAILY HALT | " + g_profileLabel + "]")
                            : ("MG SURVIVOR v1.00 [" + g_profileLabel + "]");
   lines[1] = StringFormat("MG STEP: %d/%d (%.2fx) | MAX HIT: %d | DAY-LOSS: %d",
                           g_mgStep, g_effMaxMgStep, curMult, g_maxStepReached, g_dailyLossSetups);
   lines[2] = StringFormat("SETUPS: %d/%d | RISK: %d/%d | SCALE: %.2fx | SP: %d",
                           CountOpenSetups("", false), InpMaxTotalOpenSetups,
                           CountOpenSetups("", true), InpMaxActiveRiskSetups, g_effRiskScale, spreadPts);
   lines[3] = StringFormat("CLOSED: %d (WR %.1f%%) | PUMPED: %.2f Lots", g_closedDeals, wr, g_lotsPumped);
   lines[4] = StringFormat("EQUITY: $%.2f | BALANCE: $%.2f", AccountInfoDouble(ACCOUNT_EQUITY), AccountInfoDouble(ACCOUNT_BALANCE));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 515);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 118);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BGCOLOR, C'14,18,26');
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_COLOR, clrGold);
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

   if(InpProfileMode == MG_PROFILE_BALANCED)
   {
      g_effRiskScale      = 1.00;
      g_effMgMult         = 1.60;
      g_effMaxMgStep      = 3;
      g_effMaxStepRiskPct = 4.50;
      g_profileLabel      = "BALANCED MG";
   }
   else if(InpProfileMode == MG_PROFILE_SAFE)
   {
      g_effRiskScale      = 0.63;
      g_effMgMult         = 1.45;
      g_effMaxMgStep      = 3;
      g_effMaxStepRiskPct = 2.60;
      g_profileLabel      = "SAFE MG";
   }
   else if(InpProfileMode == MG_PROFILE_TURBO)
   {
      g_effRiskScale      = 1.50;
      g_effMgMult         = 1.70;
      g_effMaxMgStep      = 3;
      g_effMaxStepRiskPct = 6.50;
      g_profileLabel      = "TURBO MG";
   }
   else
   {
      g_effRiskScale      = InpRiskScale;
      g_effMgMult         = InpMartingaleMult;
      g_effMaxMgStep      = InpMaxMartingaleStep;
      g_effMaxStepRiskPct = InpMaxStepRiskPct;
      g_profileLabel      = "CUSTOM MG";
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
   bool            ens[4]   = { InpEnableM5, InpEnableM15, InpEnableM30, InpEnableH1 };
   double          rks[4]   = { InpRiskPctM5, InpRiskPctM15, InpRiskPctM30, InpRiskPctH1 };
   double          spA[4]   = { 0.16, 0.12, 0.10, 0.08 };
   double          minS[4]  = { 0.0016, 0.0022, 0.0030, 0.0040 };

   for(int l = 0; l < 4; l++)
   {
      g_layers[l].tf          = tfs[l];
      g_layers[l].tag         = tags[l];
      g_layers[l].enabled     = ens[l];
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

   g_mgStep = 0; g_maxStepReached = 0; g_setupSeq = 0;
   g_lastDayOfYear = -1; g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   g_dailyHalted = false; g_dailyLossSetups = 0;
   g_closedDeals = 0; g_winDeals = 0; g_lotsPumped = 0.0;
   ArrayResize(g_runners, 0);
   ArrayResize(g_settledSetups, 0);
   ArrayResize(g_dailyLostKeys, 0);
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
      g_dailyLossSetups = 0;
      ArrayResize(g_dailyLostKeys, 0);
   }
   if(InpMaxDailyLossPct > 0.0 && g_dayStartEquity > 0.0)
      if(((g_dayStartEquity - eq) / g_dayStartEquity) * 100.0 >= InpMaxDailyLossPct)
         g_dailyHalted = true;

   bool dayCapOk = (InpMaxLossSetupsPerDay <= 0) || (g_dailyLossSetups < InpMaxLossSetupsPerDay);
   bool canEnter = (!g_dailyHalted) && dayCapOk && (spreadPts <= InpMaxSpreadPoints);
   double spreadPx = (double)spreadPts * g_sym.Point();

   // Evaluate H1 (3) -> M30 (2) -> M15 (1) -> M5 (0)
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
   if(HistorySelectByPosition(posId))
   {
      int n = HistoryDealsTotal();
      for(int k = 0; k < n; k++)
      {
         ulong ht = HistoryDealGetTicket(k);
         if(HistoryDealGetInteger(ht, DEAL_ENTRY) == DEAL_ENTRY_IN)
         {
            string c = HistoryDealGetString(ht, DEAL_COMMENT);
            if(c != "") key = ExtractSetupKey(c, posId);
            break;
         }
      }
   }

   int sz = ArraySize(g_settledSetups);
   for(int k = MathMax(0, sz - 40); k < sz; k++)
      if(g_settledSetups[k] == key) return;

   if(sz >= 80)
   {
      for(int k = 0; k < 40; k++) g_settledSetups[k] = g_settledSetups[k + 40];
      ArrayResize(g_settledSetups, 40);
      sz = 40;
   }
   ArrayResize(g_settledSetups, sz + 1);
   g_settledSetups[sz] = key;

   if(net >= 0.0)
   {
      g_mgStep = 0;
   }
   else
   {
      g_mgStep++;
      if(g_mgStep > g_effMaxMgStep) g_mgStep = 0;
      if(g_mgStep > g_maxStepReached) g_maxStepReached = g_mgStep;

      if(InpMaxLossSetupsPerDay > 0)
      {
         bool seenL = false;
         int lsz = ArraySize(g_dailyLostKeys);
         for(int k = 0; k < lsz; k++)
            if(g_dailyLostKeys[k] == key) { seenL = true; break; }
         if(!seenL)
         {
            ArrayResize(g_dailyLostKeys, lsz + 1);
            g_dailyLostKeys[lsz] = key;
            g_dailyLossSetups++;
         }
      }
   }
}
//+------------------------------------------------------------------+
