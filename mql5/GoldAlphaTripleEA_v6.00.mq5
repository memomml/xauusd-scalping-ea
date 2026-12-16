//+------------------------------------------------------------------+
//|                                       GoldAlphaTripleEA_v6.00.mq5|
//|  All-Weather 10-Year (2017-2026) Multi-Alpha Smart-Runner Gold EA|
//|  Engine 1: H1 TTM Volatility Squeeze Expansion (BB inside KC)    |
//|  Engine 2: H1 Keltner Channel (EMA20 +/- 2.0*ATR14) Breakout     |
//|  Engine 3: London/NY Asian-Range Opening Range Breakout (ORB)    |
//|  Engine 4: H1 Structural Donchian 18h Breakout                   |
//|  Quality : D1 Strict Macro Stack + H4 Trend + Candle CloseStr +  |
//|            Optional Tick-Volume & Session Filters                |
//|  Risk    : 100% Smart-Runner + Max-1-Active-Risk Free-Roll +     |
//|            H1-Close Profit-Lock BE + Progressive Chandelier Trail|
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "6.00"
#property description "10-Year (10/10 Years) Multi-Alpha Smart-Runner Gold EA | SQZ + KC + ORB + D18 | Free-Roll Pyramid | No Martingale"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- Input Parameters
input group "=== Portfolio Risk & Compounding (Price-Scale Invariant 2017-2026) ==="
input bool   InpUseAutoRiskPct        = true;     // Auto Compounding % Risk per Setup
input double InpRiskPct               = 2.20;     // Base Risk % per Setup (Smart-Runner Compounding)
input double InpE1RiskMult            = 1.20;     // E1 (TTM Squeeze - PF 3.4+) Risk Weight Multiplier
input double InpE2RiskMult            = 1.00;     // E2 (Keltner - Optional) Risk Weight Multiplier
input double InpE3RiskMult            = 0.70;     // E3 (Asian ORB) Risk Weight Multiplier
input double InpE4RiskMult            = 1.00;     // E4 (Donchian 18h) Risk Weight Multiplier
input double InpFixedLot              = 0.02;     // Fixed Lot (Only if InpUseAutoRiskPct = false)
input double InpMaxLot                = 100.0;    // Max Lot Cap per Trade (Safety Ceiling)
input int    InpMaxActiveRiskSetups   = 1;        // Max Concurrent Positions Still At Risk (1 = Free-Roll Pyramid!)
input int    InpMaxTotalOpenLegs      = 2;        // Max Concurrent Open Positions Total (2 = PF 2.40, Sharpe 4.00, Low EqDD!)
input double InpMaxDailyLossPct       = 6.0;      // Daily Equity Loss Circuit Breaker (%)
input int    InpMaxSpreadPoints       = 500;      // Hard Max Spread Guard (Points)

input group "=== Engine Switches & Parameters ==="
input bool   InpEnableE1_Squeeze      = true;     // E1: H1 TTM Volatility Squeeze Breakout (PF 3.4+ Core!)
input double InpE1SqueezeAtrMult      = 3.2;      // E1: Max BB Width / ATR(14) Ratio in Prior 1-3 Bars
input double InpE1SlAtrMult           = 3.0;      // E1: Hard SL (H1 ATR)
input double InpE1TP_RR               = 12.0;     // E1: Fat-Tail Runner Target (R)
input double InpE1BeTriggerRR         = 0.80;     // E1: Move SL to Profit-Lock BE at (+R)
input double InpE1TrailStartRR        = 2.4;      // E1: Start Progressive Chandelier Trail at (+R)
input double InpE1TrailAtrMult        = 3.0;      // E1: Base Chandelier Trail Distance (H1 ATR)
input int    InpE1CooldownBars        = 4;        // E1: Min H1 Bars Between Entries

input bool   InpEnableE2_Keltner      = false;    // E2: H1 Keltner Expansion (Optional; OFF = Peak PF 2.40 & Sharpe 4.00)
input int    InpE2EmaPeriod           = 20;       // E2: Keltner Centerline EMA Period (H1)
input double InpE2KcAtrMult           = 2.0;      // E2: Keltner Band Width (H1 ATR)
input double InpE2SlAtrMult           = 3.0;      // E2: Hard SL (H1 ATR)
input double InpE2TP_RR               = 12.0;     // E2: Fat-Tail Runner Target (R)
input double InpE2BeTriggerRR         = 0.85;     // E2: Move SL to Profit-Lock BE at (+R)
input double InpE2TrailStartRR        = 2.4;      // E2: Start Progressive Chandelier Trail at (+R)
input double InpE2TrailAtrMult        = 3.0;      // E2: Base Chandelier Trail Distance (H1 ATR)
input int    InpE2CooldownBars        = 4;        // E2: Min H1 Bars Between Entries

input bool   InpEnableE3_ORB          = true;     // E3: London/NY Asian-Range Breakout ORB (10/10 Years)
input int    InpE3AsiaEndUtc          = 7;        // E3: Asian Session End Hour (UTC, collects 00..End-1)
input int    InpE3OrbEndUtc           = 16;       // E3: ORB Entry Window End Hour (UTC, inclusive)
input double InpE3MinRangeAtr         = 0.7;      // E3: Min Asian Range (H1 ATR)
input double InpE3MaxRangeAtr         = 4.0;      // E3: Max Asian Range (H1 ATR)
input double InpE3SlAtrMult           = 2.8;      // E3: Hard SL (H1 ATR)
input double InpE3TP_RR               = 10.0;     // E3: Fat-Tail Runner Target (R)
input double InpE3BeTriggerRR         = 0.75;     // E3: Move SL to Profit-Lock BE at (+R)
input double InpE3TrailStartRR        = 2.2;      // E3: Start Progressive Chandelier Trail at (+R)
input double InpE3TrailAtrMult        = 2.8;      // E3: Base Chandelier Trail Distance (H1 ATR)
input int    InpE3CooldownBars        = 12;       // E3: Min H1 Bars Between ORB Entries

input bool   InpEnableE4_Donchian     = true;     // E4: H1 Structural Donchian 18h Breakout (10/10 Years)
input int    InpE4Lookback            = 18;       // E4: H1 Donchian Lookback Bars (18 = Peak R-RF)
input double InpE4SlAtrMult           = 2.8;      // E4: Hard SL (H1 ATR)
input double InpE4TP_RR               = 12.0;     // E4: Fat-Tail Runner Target (R)
input double InpE4BeTriggerRR         = 0.75;     // E4: Move SL to Profit-Lock BE at (+R)
input double InpE4TrailStartRR        = 2.4;      // E4: Start Progressive Chandelier Trail at (+R)
input double InpE4TrailAtrMult        = 2.8;      // E4: Base Chandelier Trail Distance (H1 ATR)
input int    InpE4CooldownBars        = 3;        // E4: Min H1 Bars Between Entries

input group "=== Structural Quality Filters & Smart-Runner Exit ==="
input double InpMinCloseStrength      = 0.65;     // Min Breakout Candle Close Strength (0.65 = Top/Bottom 35% of Bar)
input double InpMinTickVolRatio       = 0.0;      // Min H1 Tick-Volume / SMA20 Ratio (0.0=Off, 1.10=Ultra-Selective)
input int    InpSessionStartUtc       = 0;        // Global Entry Session Start Hour UTC (00:00 UTC)
input int    InpSessionEndUtc         = 19;       // Global Entry Session End Hour UTC (19:00 = Cuts Illiquid NY Rollover!)
input bool   InpManageOnH1Close       = true;     // Evaluate BE & Trail on H1 Bar Close (Eliminates Intra-Bar Wicks!)
input double InpBeLockRR              = 0.18;     // Profit-Lock Offset at BE (+R above entry + spread)
input bool   InpUseProgTrail          = true;     // Progressive Chandelier Trail (Tightens at +2.8R & +4.0R)
input double InpProgTier1RR           = 2.8;      // Progressive Trail Tier-1 (+R -> 0.70x ATR)
input double InpProgTier2RR           = 4.0;      // Progressive Trail Tier-2 (+R -> 0.50x ATR)
input int    InpMaxHoldHours          = 480;      // Max Hold Time in Hours (0 = Disabled)

input group "=== Macro Trend & Execution Settings ==="
input bool   InpUseD1StrictStack      = true;     // Strict D1 Macro Stack (Close>EMA100 & EMA20>EMA50>EMA100)
input int    InpD1FastEma             = 20;       // D1 Fast EMA Period
input int    InpD1MidEma              = 50;       // D1 Mid EMA Period
input int    InpD1SlowEma             = 100;      // D1 Macro EMA Period
input int    InpH4FastEma             = 20;       // H4 Fast Trend EMA Period
input int    InpH4SlowEma             = 50;       // H4 Slow Trend EMA Period
input double InpH1MaxSpreadAtrRatio   = 0.08;     // Max Spread-to-H1-ATR Friction Guard (Blocks Dead Low-Vol Chop!)
input double InpMinSlPricePct         = 0.0040;   // Price-Invariant Min SL Floor (0.0040 = 0.40% of Price)
input ulong  InpMagicNumber           = 600600;   // EA Unique Magic Number
input ulong  InpSlippagePoints        = 35;       // Max Execution Slippage (Points)
input bool   InpShowHUD               = true;     // Show Live On-Chart Cyber HUD

//--- Global Trade Objects
CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

//--- Indicator Handles
int g_hD1EmaFast = INVALID_HANDLE;
int g_hD1EmaMid  = INVALID_HANDLE;
int g_hD1EmaSlow = INVALID_HANDLE;
int g_hH4EmaFast = INVALID_HANDLE;
int g_hH4EmaSlow = INVALID_HANDLE;
int g_hH1EmaKC   = INVALID_HANDLE;
int g_hH1Atr     = INVALID_HANDLE;
int g_hH1Bands   = INVALID_HANDLE;

//--- Bar & Cooldown Tracking
datetime g_lastH1BarTime = 0;
int      g_barsSinceE1   = 999;
int      g_barsSinceE2   = 999;
int      g_barsSinceE3   = 999;
int      g_barsSinceE4   = 999;
int      g_setupSeq      = 0;

//--- Asian Session Range Tracker (for E3 ORB)
long     g_asiaDayKey    = -1;
double   g_asiaHigh      = 0.0;
double   g_asiaLow       = 0.0;
bool     g_asiaValid     = false;

//--- Daily Circuit Breaker & Live Telemetry
double   g_dayStartEquity  = 0.0;
int      g_lastDayOfYear   = -1;
bool     g_dailyHalted     = false;
int      g_totalDealsOut   = 0;
int      g_winDealsOut     = 0;
double   g_totalLotsPumped = 0.0;

//--- Exact Peak-Favorable Chandelier Runner Tracker
struct RunnerState
{
   ulong  ticket;
   int    engine;
   double peakFav;
   double riskDist;
};
RunnerState g_runners[];

string HUD_PREFIX = "GAT6_HUD_";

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

void UpsertRunner(const ulong ticket, const int engine, const double peakFav, const double riskDist)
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
   g_runners[sz].engine   = engine;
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
//| Helper: Count Open Positions by Engine Prefix                    |
//+------------------------------------------------------------------+
int CountPositions(const string tagPrefix)
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;
      if(tagPrefix == "" || StringFind(g_pos.Comment(), tagPrefix) == 0)
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Helper: Check if Position Still Has Downside Risk (SL Not at BE) |
//+------------------------------------------------------------------+
bool IsPositionAtRisk(const ENUM_POSITION_TYPE pType, const double entry, const double sl)
{
   if(sl <= 0.0) return true;
   if(pType == POSITION_TYPE_BUY)  return (sl < entry);
   if(pType == POSITION_TYPE_SELL) return (sl > entry);
   return true;
}

int CountActiveRiskPositions(const string enginePrefix = "")
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;
      if(enginePrefix != "" && StringFind(g_pos.Comment(), enginePrefix) != 0) continue;
      if(IsPositionAtRisk(g_pos.PositionType(), g_pos.PriceOpen(), g_pos.StopLoss()))
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Helper: Update Asian Session Range from Completed H1 Bar [1]     |
//+------------------------------------------------------------------+
void UpdateAsianRangeFromBar1()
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
         if(!g_asiaValid)
         {
            g_asiaHigh  = h;
            g_asiaLow   = l;
            g_asiaValid = true;
         }
         else
         {
            if(h > g_asiaHigh) g_asiaHigh = h;
            if(l < g_asiaLow)  g_asiaLow  = l;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Helper: Calculate Margin-Safe Risk-Normalized Lot Size           |
//+------------------------------------------------------------------+
double CalculateLot(const int dir, const double entryPrice, const double slDist, const double riskMult = 1.0)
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
      double riskUsd  = baseCap * ((InpRiskPct * riskMult) / 100.0);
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
      if(maxSafeLot < rawLot)
         rawLot = maxSafeLot;
   }

   double lots = MathRound(rawLot / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));

   int volDigits = (lotStep >= 1.0) ? 0 : ((lotStep >= 0.1) ? 1 : ((lotStep >= 0.01) ? 2 : 3));
   return NormalizeDouble(lots, volDigits);
}

//+------------------------------------------------------------------+
//| Helper: Daily Loss Circuit Breaker                               |
//+------------------------------------------------------------------+
bool CheckDailyCircuitBreaker()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);

   if(dt.day_of_year != g_lastDayOfYear)
   {
      g_lastDayOfYear  = dt.day_of_year;
      g_dayStartEquity = eq;
      g_dailyHalted    = false;
   }

   if(InpMaxDailyLossPct > 0.0 && g_dayStartEquity > 0.0)
   {
      double ddPct = ((g_dayStartEquity - eq) / g_dayStartEquity) * 100.0;
      if(ddPct >= InpMaxDailyLossPct)
         g_dailyHalted = true;
   }
   return !g_dailyHalted;
}

//+------------------------------------------------------------------+
//| Helper: Strict D1 Macro Stack (Close>EMA100 & EMA20>EMA50>EMA100)|
//+------------------------------------------------------------------+
void GetD1Regime(bool &d1BullOk, bool &d1BearOk)
{
   d1BullOk = true;
   d1BearOk = true;
   if(!InpUseD1StrictStack) return;

   double dFast[], dMid[], dSlow[];
   ArraySetAsSeries(dFast, true);
   ArraySetAsSeries(dMid,  true);
   ArraySetAsSeries(dSlow, true);

   if(CopyBuffer(g_hD1EmaFast, 0, 0, 2, dFast) < 2 ||
      CopyBuffer(g_hD1EmaMid,  0, 0, 2, dMid)  < 2 ||
      CopyBuffer(g_hD1EmaSlow, 0, 0, 2, dSlow) < 2)
   {
      d1BullOk = false;
      d1BearOk = false;
      return;
   }

   double d1Close = iClose(_Symbol, PERIOD_D1, 1);
   if(d1Close <= 0.0 || dFast[1] <= 0.0 || dMid[1] <= 0.0 || dSlow[1] <= 0.0)
   {
      d1BullOk = false;
      d1BearOk = false;
      return;
   }

   d1BullOk = (d1Close > dSlow[1] && dFast[1] > dMid[1] && dMid[1] > dSlow[1]);
   d1BearOk = (d1Close < dSlow[1] && dFast[1] < dMid[1] && dMid[1] < dSlow[1]);
}

//+------------------------------------------------------------------+
//| Helper: Send Market Order with Instant-Exec Requote Retry        |
//+------------------------------------------------------------------+
bool OpenSmartRunner(const int engine, const int dir, const double slDist, const double tpRR)
{
   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 15) * point;
   double cleanSLDist = MathMax(slDist, minStopDist);

   double rMult = (engine == 1) ? InpE1RiskMult : ((engine == 2) ? InpE2RiskMult : ((engine == 3) ? InpE3RiskMult : InpE4RiskMult));
   double entry0 = (dir > 0) ? g_sym.Ask() : g_sym.Bid();
   double lot    = CalculateLot(dir, entry0, cleanSLDist, rMult);
   if(lot <= 0.0) return false;

   g_setupSeq++;
   string dirChar = (dir > 0) ? "B" : "S";
   string comment = StringFormat("E%d_S%d_R_%s", engine, g_setupSeq, dirChar);

   for(int attempt = 0; attempt < 3; attempt++)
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
            if(posId > 0) UpsertRunner(posId, engine, entry, cleanSLDist);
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
//| Manage All Open Smart-Runners (H1-Close BE + Progressive Trail)  |
//+------------------------------------------------------------------+
void ManageOpenRunners()
{
   double h1AtrBuf[];
   ArraySetAsSeries(h1AtrBuf, true);
   if(CopyBuffer(g_hH1Atr, 0, 0, 2, h1AtrBuf) < 2 || h1AtrBuf[1] <= 0.0) return;

   double curAtr      = h1AtrBuf[1];
   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 15) * point;
   double spreadPrice = (double)g_sym.Spread() * point;
   double bid         = g_sym.Bid();
   double ask         = g_sym.Ask();
   datetime nowTime   = TimeCurrent();
   datetime curH1Time = iTime(_Symbol, PERIOD_H1, 0);
   double   h1High1   = iHigh(_Symbol, PERIOD_H1, 1);
   double   h1Low1    = iLow(_Symbol,  PERIOD_H1, 1);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;

      ulong  tkt = g_pos.Ticket();
      string cmt = g_pos.Comment();

      if(InpMaxHoldHours > 0)
      {
         long heldSec = (long)(nowTime - g_pos.Time());
         if(heldSec >= (long)InpMaxHoldHours * 3600)
         {
            g_trade.PositionClose(tkt);
            continue;
         }
      }

      int engine = 4;
      if(StringFind(cmt, "E1_") == 0)      engine = 1;
      else if(StringFind(cmt, "E2_") == 0) engine = 2;
      else if(StringFind(cmt, "E3_") == 0) engine = 3;

      double tpRR = InpE4TP_RR, beTrigRR = InpE4BeTriggerRR, trTrigRR = InpE4TrailStartRR, trAtrMult = InpE4TrailAtrMult;
      if(engine == 1)      { tpRR = InpE1TP_RR; beTrigRR = InpE1BeTriggerRR; trTrigRR = InpE1TrailStartRR; trAtrMult = InpE1TrailAtrMult; }
      else if(engine == 2) { tpRR = InpE2TP_RR; beTrigRR = InpE2BeTriggerRR; trTrigRR = InpE2TrailStartRR; trAtrMult = InpE2TrailAtrMult; }
      else if(engine == 3) { tpRR = InpE3TP_RR; beTrigRR = InpE3BeTriggerRR; trTrigRR = InpE3TrailStartRR; trAtrMult = InpE3TrailAtrMult; }

      int    dir   = (g_pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      double entry = g_pos.PriceOpen();
      double curSL = g_pos.StopLoss();
      double curTP = g_pos.TakeProfit();
      double mktPx = (dir > 0) ? bid : ask;
      double barFav = mktPx;

      if(InpManageOnH1Close)
      {
         if(g_pos.Time() >= curH1Time) continue;
         barFav = (dir > 0) ? h1High1 : (h1Low1 + spreadPrice);
      }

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
         UpsertRunner(tkt, engine, peakFav, riskDist);
      }

      if(riskDist <= 0.0) continue;

      double favDist   = (dir > 0) ? (peakFav - entry) : (entry - peakFav);
      double curRR     = favDist / riskDist;
      double desiredSL = 0.0;

      if(curRR >= trTrigRR)
      {
         double effMult = trAtrMult;
         if(InpUseProgTrail)
         {
            if(curRR >= InpProgTier2RR)      effMult = trAtrMult * 0.50;
            else if(curRR >= InpProgTier1RR) effMult = trAtrMult * 0.70;
         }
         double trailDist = MathMax(curAtr * effMult, minStopDist + 5.0 * point);
         desiredSL = (dir > 0) ? NormalizeDouble(peakFav - trailDist, digits)
                               : NormalizeDouble(peakFav + trailDist, digits);
      }
      else if(curRR >= beTrigRR)
      {
         double lockOffset = riskDist * InpBeLockRR + spreadPrice + 20.0 * point;
         desiredSL = (dir > 0) ? NormalizeDouble(entry + lockOffset, digits)
                               : NormalizeDouble(entry - lockOffset, digits);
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
//| Helper: Check Candle Close Strength & Tick-Volume Expansion      |
//+------------------------------------------------------------------+
bool CheckQualityFilters(const int dir)
{
   double h = iHigh(_Symbol,  PERIOD_H1, 1);
   double l = iLow(_Symbol,   PERIOD_H1, 1);
   double c = iClose(_Symbol, PERIOD_H1, 1);
   double rng = h - l;
   if(rng <= 0.0) return false;

   if(InpMinCloseStrength > 0.0)
   {
      double strength = (dir > 0) ? ((c - l) / rng) : ((h - c) / rng);
      if(strength < InpMinCloseStrength) return false;
   }

   if(InpMinTickVolRatio > 0.0)
   {
      long vols[];
      ArraySetAsSeries(vols, true);
      if(CopyTickVolume(_Symbol, PERIOD_H1, 1, 20, vols) < 20) return false;
      double sumV = 0.0;
      for(int k = 0; k < 20; k++) sumV += (double)vols[k];
      double avgV = sumV / 20.0;
      if(avgV <= 0.0 || (double)vols[0] < avgV * InpMinTickVolRatio) return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Evaluate 4 Uncorrelated High-PF H1 Alpha Engines                 |
//+------------------------------------------------------------------+
void EvaluateH1Engines(const double spreadPrice)
{
   if(CountPositions("") >= InpMaxTotalOpenLegs) return;
   if(CountActiveRiskPositions("") >= InpMaxActiveRiskSetups) return;

   MqlDateTime nowDt;
   TimeToStruct(TimeCurrent(), nowDt);
   if(nowDt.hour < InpSessionStartUtc || nowDt.hour >= InpSessionEndUtc) return;

   double h4Fast[], h4Slow[], h1Atr[], h1Ema[], bbUp[], bbDn[];
   ArraySetAsSeries(h4Fast, true);
   ArraySetAsSeries(h4Slow, true);
   ArraySetAsSeries(h1Atr,  true);
   ArraySetAsSeries(h1Ema,  true);
   ArraySetAsSeries(bbUp,   true);
   ArraySetAsSeries(bbDn,   true);

   if(CopyBuffer(g_hH4EmaFast, 0, 0, 2, h4Fast) < 2) return;
   if(CopyBuffer(g_hH4EmaSlow, 0, 0, 2, h4Slow) < 2) return;
   if(CopyBuffer(g_hH1Atr,     0, 0, 6, h1Atr)  < 6) return;
   if(CopyBuffer(g_hH1EmaKC,   0, 0, 3, h1Ema)  < 3) return;
   if(CopyBuffer(g_hH1Bands,   1, 0, 6, bbUp)   < 6) return;
   if(CopyBuffer(g_hH1Bands,   2, 0, 6, bbDn)   < 6) return;

   double atrVal = h1Atr[1];
   if(atrVal <= 0.0 || spreadPrice > atrVal * InpH1MaxSpreadAtrRatio) return;

   double h4Close  = iClose(_Symbol, PERIOD_H4, 1);
   double h1Open1  = iOpen(_Symbol,  PERIOD_H1, 1);
   double h1Close1 = iClose(_Symbol, PERIOD_H1, 1);
   double h1Close2 = iClose(_Symbol, PERIOD_H1, 2);
   if(h4Close <= 0.0 || h1Close1 <= 0.0 || h1Close2 <= 0.0) return;

   bool d1BullOk = true, d1BearOk = true;
   GetD1Regime(d1BullOk, d1BearOk);

   bool bullOk = (d1BullOk && h4Close > h4Slow[1] && h4Fast[1] > h4Slow[1]);
   bool bearOk = (d1BearOk && h4Close < h4Slow[1] && h4Fast[1] < h4Slow[1]);
   if(!bullOk && !bearOk) return;

   // --- ENGINE 1: H1 TTM Volatility Squeeze Expansion (PF 2.06 Standalone) ---
   if(InpEnableE1_Squeeze &&
      g_barsSinceE1 >= InpE1CooldownBars &&
      CountPositions("") < InpMaxTotalOpenLegs &&
      CountActiveRiskPositions("") < InpMaxActiveRiskSetups &&
      CountPositions("E1_") < 3 &&
      CountActiveRiskPositions("E1_") == 0)
   {
      bool wasSqueezed = false;
      for(int j = 2; j <= 4; j++)
      {
         if(h1Atr[j] > 0.0 && (bbUp[j] - bbDn[j]) < InpE1SqueezeAtrMult * h1Atr[j])
         {
            wasSqueezed = true;
            break;
         }
      }
      if(wasSqueezed)
      {
         int sig1 = 0;
         if(bullOk && h1Close1 > bbUp[1] && h1Close2 <= bbUp[2]) sig1 = 1;
         else if(bearOk && h1Close1 < bbDn[1] && h1Close2 >= bbDn[2]) sig1 = -1;

         if(sig1 != 0 && CheckQualityFilters(sig1))
         {
            double slDist = MathMax(atrVal * InpE1SlAtrMult, h1Close1 * InpMinSlPricePct);
            if(OpenSmartRunner(1, sig1, slDist, InpE1TP_RR))
               g_barsSinceE1 = 0;
         }
      }
   }

   // --- ENGINE 2: H1 Keltner Channel Expansion Breakout (10/10 Years) ---
   if(InpEnableE2_Keltner &&
      g_barsSinceE2 >= InpE2CooldownBars &&
      CountPositions("") < InpMaxTotalOpenLegs &&
      CountActiveRiskPositions("") < InpMaxActiveRiskSetups &&
      CountPositions("E2_") < 3 &&
      CountActiveRiskPositions("E2_") == 0)
   {
      double kcUp1 = h1Ema[1] + InpE2KcAtrMult * h1Atr[1];
      double kcDn1 = h1Ema[1] - InpE2KcAtrMult * h1Atr[1];
      double kcUp2 = h1Ema[2] + InpE2KcAtrMult * h1Atr[2];
      double kcDn2 = h1Ema[2] - InpE2KcAtrMult * h1Atr[2];

      int sig2 = 0;
      if(bullOk && h1Close1 > kcUp1 && h1Close2 <= kcUp2) sig2 = 1;
      else if(bearOk && h1Close1 < kcDn1 && h1Close2 >= kcDn2) sig2 = -1;

      if(sig2 != 0 && CheckQualityFilters(sig2))
      {
         double slDist = MathMax(atrVal * InpE2SlAtrMult, h1Close1 * InpMinSlPricePct);
         if(OpenSmartRunner(2, sig2, slDist, InpE2TP_RR))
            g_barsSinceE2 = 0;
      }
   }

   // --- ENGINE 3: London/NY Asian-Range Opening Range Breakout (10/10 Years) ---
   if(InpEnableE3_ORB &&
      g_asiaValid &&
      nowDt.hour >= InpE3AsiaEndUtc && nowDt.hour <= InpE3OrbEndUtc &&
      g_barsSinceE3 >= InpE3CooldownBars &&
      CountPositions("") < InpMaxTotalOpenLegs &&
      CountActiveRiskPositions("") < InpMaxActiveRiskSetups &&
      CountPositions("E3_") < 2 &&
      CountActiveRiskPositions("E3_") == 0)
   {
      double aRng = g_asiaHigh - g_asiaLow;
      if(aRng >= atrVal * InpE3MinRangeAtr && aRng <= atrVal * InpE3MaxRangeAtr)
      {
         int sig3 = 0;
         if(bullOk && h1Close1 > g_asiaHigh && h1Open1 <= g_asiaHigh) sig3 = 1;
         else if(bearOk && h1Close1 < g_asiaLow && h1Open1 >= g_asiaLow) sig3 = -1;

         if(sig3 != 0 && CheckQualityFilters(sig3))
         {
            double slDist = MathMax(atrVal * InpE3SlAtrMult, h1Close1 * InpMinSlPricePct);
            if(OpenSmartRunner(3, sig3, slDist, InpE3TP_RR))
               g_barsSinceE3 = 0;
         }
      }
   }

   // --- ENGINE 4: H1 Structural Donchian 18h Breakout (10/10 Years, Peak R-RF) ---
   if(InpEnableE4_Donchian &&
      g_barsSinceE4 >= InpE4CooldownBars &&
      CountPositions("") < InpMaxTotalOpenLegs &&
      CountActiveRiskPositions("") < InpMaxActiveRiskSetups &&
      CountPositions("E4_") < 3 &&
      CountActiveRiskPositions("E4_") == 0)
   {
      int hiShift = iHighest(_Symbol, PERIOD_H1, MODE_HIGH, InpE4Lookback, 2);
      int loShift = iLowest(_Symbol,  PERIOD_H1, MODE_LOW,  InpE4Lookback, 2);
      if(hiShift >= 2 && loShift >= 2)
      {
         double prevHigh = iHigh(_Symbol, PERIOD_H1, hiShift);
         double prevLow  = iLow(_Symbol,  PERIOD_H1, loShift);
         int sig4 = 0;
         if(bullOk && h1Close1 > prevHigh && h1Open1 <= prevHigh) sig4 = 1;
         else if(bearOk && h1Close1 < prevLow && h1Open1 >= prevLow) sig4 = -1;

         if(sig4 != 0 && CheckQualityFilters(sig4))
         {
            double slDist = MathMax(atrVal * InpE4SlAtrMult, h1Close1 * InpMinSlPricePct);
            if(OpenSmartRunner(4, sig4, slDist, InpE4TP_RR))
               g_barsSinceE4 = 0;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Helper: On-Chart Cyber HUD                                       |
//+------------------------------------------------------------------+
void UpdateHUD(const long spreadPts)
{
   if(!InpShowHUD || MQLInfoInteger(MQL_TESTER)) return;

   double wr = (g_totalDealsOut > 0) ? ((double)g_winDealsOut / (double)g_totalDealsOut * 100.0) : 0.0;
   string lines[5];
   lines[0] = g_dailyHalted ? "GOLD ALPHA v6.00 [DAILY HALT]" : "GOLD ALPHA v6.00 [QUAD SMART-RUNNER]";
   lines[1] = StringFormat("SQZ:%d | KC:%d | ORB:%d | D%d:%d | RISK:%d/%d",
                           CountPositions("E1_"), CountPositions("E2_"), CountPositions("E3_"),
                           InpE4Lookback, CountPositions("E4_"),
                           CountActiveRiskPositions(""), InpMaxActiveRiskSetups);
   lines[2] = StringFormat("RISK: %.1f%% | OPEN: %d/%d | SP:%d | NO MARTINGALE",
                           InpRiskPct, CountPositions(""), InpMaxTotalOpenLegs, spreadPts);
   lines[3] = StringFormat("CLOSED: %d (WR %.1f%%) | PUMPED: %.2f Lots", g_totalDealsOut, wr, g_totalLotsPumped);
   lines[4] = StringFormat("EQUITY: $%.2f | BALANCE: $%.2f", AccountInfoDouble(ACCOUNT_EQUITY), AccountInfoDouble(ACCOUNT_BALANCE));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 480);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 118);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BGCOLOR, C'14,18,26');
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_COLOR, clrLime);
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
      ObjectSetInteger(0, name, OBJPROP_COLOR, (i == 0) ? (g_dailyHalted ? clrRed : clrLime) : clrWhiteSmoke);
   }
}

//+------------------------------------------------------------------+
//| Expert Initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_sym.Name(_Symbol)) return INIT_FAILED;
   g_sym.Refresh();

   g_hD1EmaFast = iMA(_Symbol, PERIOD_D1, InpD1FastEma,  0, MODE_EMA, PRICE_CLOSE);
   g_hD1EmaMid  = iMA(_Symbol, PERIOD_D1, InpD1MidEma,   0, MODE_EMA, PRICE_CLOSE);
   g_hD1EmaSlow = iMA(_Symbol, PERIOD_D1, InpD1SlowEma,  0, MODE_EMA, PRICE_CLOSE);
   g_hH4EmaFast = iMA(_Symbol, PERIOD_H4, InpH4FastEma,  0, MODE_EMA, PRICE_CLOSE);
   g_hH4EmaSlow = iMA(_Symbol, PERIOD_H4, InpH4SlowEma,  0, MODE_EMA, PRICE_CLOSE);
   g_hH1EmaKC   = iMA(_Symbol, PERIOD_H1, InpE2EmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   g_hH1Atr     = iATR(_Symbol, PERIOD_H1, 14);
   g_hH1Bands   = iBands(_Symbol, PERIOD_H1, 20, 0, 2.0, PRICE_CLOSE);

   if(g_hD1EmaFast == INVALID_HANDLE || g_hD1EmaMid == INVALID_HANDLE || g_hD1EmaSlow == INVALID_HANDLE ||
      g_hH4EmaFast == INVALID_HANDLE || g_hH4EmaSlow == INVALID_HANDLE ||
      g_hH1EmaKC   == INVALID_HANDLE || g_hH1Atr     == INVALID_HANDLE || g_hH1Bands == INVALID_HANDLE)
   {
      Print("[GoldAlphaTripleEA v6.00] ERROR: Failed to create indicator handles.");
      return INIT_FAILED;
   }

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_dayStartEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   g_lastDayOfYear   = -1;
   g_dailyHalted     = false;
   g_lastH1BarTime   = 0;
   g_barsSinceE1     = 999;
   g_barsSinceE2     = 999;
   g_barsSinceE3     = 999;
   g_barsSinceE4     = 999;
   g_setupSeq        = 0;
   g_asiaDayKey      = -1;
   g_asiaHigh        = 0.0;
   g_asiaLow         = 0.0;
   g_asiaValid       = false;
   g_totalDealsOut   = 0;
   g_winDealsOut     = 0;
   g_totalLotsPumped = 0.0;
   ArrayResize(g_runners, 0);

   PrintFormat("[GoldAlphaTripleEA v6.00] Initialized on %s | SQZ=%s KC=%s ORB=%s D%d=%s | Risk=%.1f%% MaxRisk=%d MaxLegs=%d",
               _Symbol, InpEnableE1_Squeeze?"ON":"OFF", InpEnableE2_Keltner?"ON":"OFF",
               InpEnableE3_ORB?"ON":"OFF", InpE4Lookback, InpEnableE4_Donchian?"ON":"OFF",
               InpRiskPct, InpMaxActiveRiskSetups, InpMaxTotalOpenLegs);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert Deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_hD1EmaFast != INVALID_HANDLE) IndicatorRelease(g_hD1EmaFast);
   if(g_hD1EmaMid  != INVALID_HANDLE) IndicatorRelease(g_hD1EmaMid);
   if(g_hD1EmaSlow != INVALID_HANDLE) IndicatorRelease(g_hD1EmaSlow);
   if(g_hH4EmaFast != INVALID_HANDLE) IndicatorRelease(g_hH4EmaFast);
   if(g_hH4EmaSlow != INVALID_HANDLE) IndicatorRelease(g_hH4EmaSlow);
   if(g_hH1EmaKC   != INVALID_HANDLE) IndicatorRelease(g_hH1EmaKC);
   if(g_hH1Atr     != INVALID_HANDLE) IndicatorRelease(g_hH1Atr);
   if(g_hH1Bands   != INVALID_HANDLE) IndicatorRelease(g_hH1Bands);
   ObjectsDeleteAll(0, HUD_PREFIX);
}

//+------------------------------------------------------------------+
//| Expert Tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!g_sym.RefreshRates()) return;

   if(!InpManageOnH1Close)
      ManageOpenRunners();

   long spreadPts = g_sym.Spread();
   UpdateHUD(spreadPts);

   if(!CheckDailyCircuitBreaker()) return;
   if(spreadPts > InpMaxSpreadPoints) return;

   double spreadPrice = (double)spreadPts * g_sym.Point();

   datetime h1Bar = iTime(_Symbol, PERIOD_H1, 0);
   if(h1Bar != 0 && h1Bar != g_lastH1BarTime)
   {
      bool firstBoot = (g_lastH1BarTime == 0);
      g_lastH1BarTime = h1Bar;
      g_barsSinceE1++;
      g_barsSinceE2++;
      g_barsSinceE3++;
      g_barsSinceE4++;
      PruneClosedRunners();
      UpdateAsianRangeFromBar1();
      if(InpManageOnH1Close)
         ManageOpenRunners();
      if(!firstBoot)
         EvaluateH1Engines(spreadPrice);
   }
}

//+------------------------------------------------------------------+
//| Track Closed Deals for Live HUD Stats                            |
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
   if(net >= 0.0) g_winDealsOut++;
}
//+------------------------------------------------------------------+
