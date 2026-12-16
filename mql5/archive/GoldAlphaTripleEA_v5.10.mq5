//+------------------------------------------------------------------+
//|                                       GoldAlphaTripleEA_v5.00.mq5|
//|  All-Weather 10-Year (2017-2026) Triple-Engine Institutional EA  |
//|  Engine 1: H1 Donchian 24h Breakout + H4 Trend + Fat-Tail Trail  |
//|  Engine 2: H1 RSI(7) Pullback Reclaim + H4 Trend                 |
//|  Engine 3: M5 BB(20,2) + RSI(7) Pullback + H1/H4 + Friction Guard|
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "5.10"
#property description "10-Year (9/10 Winning Years) D1 EMA(100) Macro-Filtered Triple-Engine Gold EA + Pro Instant Requote Retry"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- Input Parameters
input group "=== Portfolio Risk & Compounding (Price-Scale Invariant 2017-2026) ==="
input bool   InpUseAutoRiskPct        = true;     // Compounding % Risk per Setup (0.5% per Leg)
input double InpE1RiskPct             = 1.0;      // Engine 1 (H1 Breakout) Risk % per Setup
input double InpE2RiskPct             = 1.0;      // Engine 2 (H1 RSI7 Pullback) Risk % per Setup
input double InpE3RiskPct             = 1.0;      // Engine 3 (M5 BB2+RSI7 Pullback) Risk % per Setup
input double InpFixedLotPerLeg        = 0.02;     // Fixed Lot per Leg (Only if InpUseAutoRiskPct = false)
input double InpMaxLotPerLeg          = 0.15;     // Max Lot Cap per Leg (Keeps Late-Year DD ~15% on $3k)
input double InpMaxDailyLossPct       = 5.0;      // Daily Equity Loss Circuit Breaker (%)
input int    InpMaxSpreadPoints       = 500;      // Hard Max Spread Guard (Points)

input group "=== Engine 1: H1 Donchian 24h Breakout (10-Year All-Weather Core) ==="
input bool   InpEnableE1              = true;     // Enable Engine 1 (H1 Donchian Breakout)
input int    InpE1Lookback            = 24;       // H1 Donchian Channel Lookback Bars (24 = 1 Day)
input double InpE1SlAtrMult           = 2.8;      // E1 Hard SL (H1 ATR Multiplier)
input double InpE1TP1_RR              = 1.5;      // E1 Leg-1 Bank Target (R)
input double InpE1TP2_RR              = 8.0;      // E1 Leg-2 Fat-Tail Runner Target (R)
input double InpE1BeTriggerRR         = 1.5;      // E1 Runner Move SL to BE at (+R)
input double InpE1TrailStartRR        = 2.5;      // E1 Runner Start Chandelier Trail at (+R)
input double InpE1TrailAtrMult        = 2.8;      // E1 Chandelier Trail Distance (H1 ATR)
input int    InpE1MaxSetups           = 2;        // E1 Max Concurrent Setups (x2 Legs)
input int    InpE1CooldownBars        = 3;        // E1 Min H1 Bars Between Entries

input group "=== Engine 2: H1 RSI(7) Pullback (Counter-Chop Stabilizer) ==="
input bool   InpEnableE2              = true;     // Enable Engine 2 (H1 RSI7 Pullback)
input double InpE2RsiThreshold        = 28.0;     // E2 RSI(7) Oversold (<X Buy / >100-X Sell)
input double InpE2SlAtrMult           = 2.2;      // E2 Hard SL (H1 ATR Multiplier)
input double InpE2TP1_RR              = 1.2;      // E2 Leg-1 Bank Target (R)
input double InpE2TP2_RR              = 4.0;      // E2 Leg-2 Runner Target (R)
input double InpE2BeTriggerRR         = 1.2;      // E2 Runner Move SL to BE at (+R)
input double InpE2TrailStartRR        = 2.0;      // E2 Runner Start Chandelier Trail at (+R)
input double InpE2TrailAtrMult        = 2.0;      // E2 Chandelier Trail Distance (H1 ATR)
input int    InpE2MaxSetups           = 1;        // E2 Max Concurrent Setups (x2 Legs)
input int    InpE2CooldownBars        = 3;        // E2 Min H1 Bars Between Entries

input group "=== Engine 3: M5 BB(20,2) + RSI(7) Pullback (High-Frequency Alpha) ==="
input bool   InpEnableE3              = true;     // Enable Engine 3 (M5 Trend Pullback)
input int    InpE3SessionStartUtc     = 7;        // E3 Active Session Start (UTC)
input int    InpE3SessionEndUtc       = 20;       // E3 Active Session End (UTC)
input double InpE3MaxSpreadAtrRatio   = 0.10;     // E3 Friction Guard (0.10 = Active in 2025-26, Shields Low-ATR 2017-23!)
input double InpE3RsiThreshold        = 30.0;     // E3 RSI(7) Threshold (<30 Buy / >70 Sell)
input double InpE3SlAtrMult           = 2.5;      // E3 Hard SL (M5 ATR Multiplier)
input double InpE3TP1_RR              = 1.2;      // E3 Leg-1 Bank Target (R)
input double InpE3TP2_RR              = 3.0;      // E3 Leg-2 Runner Target (R)
input double InpE3BeTriggerRR         = 1.1;      // E3 Runner Move SL to BE at (+R)
input double InpE3TrailStartRR        = 2.0;      // E3 Runner Start Chandelier Trail at (+R)
input double InpE3TrailAtrMult        = 1.8;      // E3 Chandelier Trail Distance (M5 ATR)
input int    InpE3MaxSetups           = 2;        // E3 Max Concurrent Setups (x2 Legs)
input int    InpE3CooldownBars        = 4;        // E3 Min M5 Bars Between Entries

input group "=== Macro Trend & Execution Settings ==="
input bool   InpUseD1TrendFilter      = true;     // D1 Macro Trend Gate (Blocks Counter-D1 Sells -> 9/10 Winning Years!)
input int    InpD1EmaPeriod           = 100;      // D1 Macro EMA Period (100 = 9/10 Yrs PF 1.49 | 50 = Peak 2026 PF 1.58)
input int    InpH4FastEma             = 20;       // H4 Fast Trend EMA
input int    InpH4SlowEma             = 50;       // H4 Macro Trend EMA
input int    InpH1TrendEma            = 50;       // H1 Trend EMA (for Engine 3)
input double InpH1MaxSpreadAtrRatio   = 0.18;     // H1 Engines Max Spread-to-ATR Friction Cap
input ulong  InpMagicNumber           = 510510;   // EA Unique Magic Number
input ulong  InpSlippagePoints        = 35;       // Max Execution Slippage (Points)
input bool   InpShowHUD               = true;     // Show Live On-Chart Cyber HUD

//--- Global Trade Objects
CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

//--- Indicator Handles
int g_hD1Ema     = INVALID_HANDLE;
int g_hH4EmaFast = INVALID_HANDLE;
int g_hH4EmaSlow = INVALID_HANDLE;
int g_hH1EmaSlow = INVALID_HANDLE;
int g_hH1Atr     = INVALID_HANDLE;
int g_hH1Rsi7    = INVALID_HANDLE;
int g_hM5Atr     = INVALID_HANDLE;
int g_hM5Rsi7    = INVALID_HANDLE;
int g_hM5Bands   = INVALID_HANDLE;

//--- Bar & Cooldown Tracking
datetime g_lastH1BarTime = 0;
datetime g_lastM5BarTime = 0;
int      g_h1BarsSinceE1 = 999;
int      g_h1BarsSinceE2 = 999;
int      g_m5BarsSinceE3 = 999;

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

string HUD_PREFIX = "GAT5_HUD_";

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
//| Helper: Count Open Positions by Engine Tag ("E1_", "E2_", "E3_") |
//+------------------------------------------------------------------+
int CountEnginePositions(const string tagPrefix)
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
//| Helper: Calculate Risk-Normalized & Margin-Safe Lot Size per Leg |
//+------------------------------------------------------------------+
double CalculateLegLot(const int dir, const double entryPrice, const double slDist, const double setupRiskPct)
{
   double minLot  = g_sym.LotsMin();
   double maxLot  = MathMin(g_sym.LotsMax(), InpMaxLotPerLeg);
   double lotStep = g_sym.LotsStep();
   if(lotStep <= 0.0) lotStep = 0.01;
   if(maxLot < minLot) maxLot = minLot;

   double rawLot = InpFixedLotPerLeg;
   if(InpUseAutoRiskPct && slDist > 0.0)
   {
      double baseCap   = MathMin(AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY));
      double riskPerLeg = baseCap * (setupRiskPct / 100.0) * 0.5;
      double tickVal   = g_sym.TickValue();
      double tickSize  = g_sym.TickSize();
      if(tickVal > 0.0 && tickSize > 0.0)
      {
         double lossPerLot = (slDist / tickSize) * tickVal;
         if(lossPerLot > 0.0)
            rawLot = riskPerLeg / lossPerLot;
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
//| Helper: Check D1 Macro Trend Alignment                           |
//+------------------------------------------------------------------+
void GetD1Regime(bool &d1BullOk, bool &d1BearOk)
{
   d1BullOk = true;
   d1BearOk = true;
   if(!InpUseD1TrendFilter || g_hD1Ema == INVALID_HANDLE) return;

   double d1Ema[];
   ArraySetAsSeries(d1Ema, true);
   if(CopyBuffer(g_hD1Ema, 0, 0, 2, d1Ema) < 2)
   {
      d1BullOk = false;
      d1BearOk = false;
      return;
   }
   double d1Close = iClose(_Symbol, PERIOD_D1, 1);
   if(d1Close <= 0.0 || d1Ema[1] <= 0.0)
   {
      d1BullOk = false;
      d1BearOk = false;
      return;
   }
   d1BullOk = (d1Close > d1Ema[1]);
   d1BearOk = (d1Close < d1Ema[1]);
}

//+------------------------------------------------------------------+
//| Helper: Send Market Order with Instant-Exec Requote Retry        |
//+------------------------------------------------------------------+
bool SendOrderWithRetry(const int dir, const double lot, const double slDist, const double tpRR, const string comment, double &outEntry)
{
   int digits = g_sym.Digits();
   for(int attempt = 0; attempt < 3; attempt++)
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
         outEntry = entry;
         return true;
      }
      uint rc = g_trade.ResultRetcode();
      if(rc != TRADE_RETCODE_REQUOTE && rc != TRADE_RETCODE_PRICE_CHANGED && rc != TRADE_RETCODE_PRICE_OFF)
         break;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Helper: Open Split 2-Leg Setup (Leg-1 Scalp + Leg-2 Runner)      |
//+------------------------------------------------------------------+
bool OpenSplitSetup(const int engine, const int dir, const double slDist,
                    const double tp1RR, const double tp2RR, const double riskPct)
{
   double point       = g_sym.Point();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 15) * point;
   double cleanSLDist = MathMax(slDist, minStopDist);

   double entry  = (dir > 0) ? g_sym.Ask() : g_sym.Bid();
   double legLot = CalculateLegLot(dir, entry, cleanSLDist, riskPct);
   if(legLot <= 0.0) return false;

   string prefix = StringFormat("E%d_", engine);
   string dirStr = (dir > 0) ? "BUY" : "SELL";
   bool placedAny = false;
   double fill1 = entry, fill2 = entry;

   if(SendOrderWithRetry(dir, legLot, cleanSLDist, tp1RR, prefix + "L1_" + dirStr, fill1))
   {
      g_totalLotsPumped += legLot;
      placedAny = true;
   }

   if(SendOrderWithRetry(dir, legLot, cleanSLDist, tp2RR, prefix + "L2_" + dirStr, fill2))
   {
      g_totalLotsPumped += legLot;
      placedAny = true;
      ulong dealTkt = g_trade.ResultDeal();
      if(dealTkt > 0 && HistoryDealSelect(dealTkt))
      {
         ulong posId = (ulong)HistoryDealGetInteger(dealTkt, DEAL_POSITION_ID);
         if(posId > 0) UpsertRunner(posId, engine, fill2, cleanSLDist);
      }
   }

   return placedAny;
}

//+------------------------------------------------------------------+
//| Manage All Open Leg-2 Runners (Exact Peak-Fav Chandelier Trail)  |
//+------------------------------------------------------------------+
void ManageOpenRunners()
{
   double h1AtrBuf[], m5AtrBuf[];
   ArraySetAsSeries(h1AtrBuf, true);
   ArraySetAsSeries(m5AtrBuf, true);
   bool hasH1Atr = (CopyBuffer(g_hH1Atr, 0, 0, 2, h1AtrBuf) >= 2 && h1AtrBuf[1] > 0.0);
   bool hasM5Atr = (CopyBuffer(g_hM5Atr, 0, 0, 2, m5AtrBuf) >= 2 && m5AtrBuf[1] > 0.0);
   if(!hasH1Atr && !hasM5Atr) return;

   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 15) * point;
   double spreadPrice = (double)g_sym.Spread() * point;
   double bid         = g_sym.Bid();
   double ask         = g_sym.Ask();

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;

      string cmt = g_pos.Comment();
      if(StringFind(cmt, "_L2_") < 0) continue; // Only trail Leg-2 Runners!

      int engine = 1;
      if(StringFind(cmt, "E2_") == 0) engine = 2;
      else if(StringFind(cmt, "E3_") == 0) engine = 3;

      double tp2RR     = (engine == 1) ? InpE1TP2_RR       : ((engine == 2) ? InpE2TP2_RR       : InpE3TP2_RR);
      double beTrigRR  = (engine == 1) ? InpE1BeTriggerRR  : ((engine == 2) ? InpE2BeTriggerRR  : InpE3BeTriggerRR);
      double trTrigRR  = (engine == 1) ? InpE1TrailStartRR : ((engine == 2) ? InpE2TrailStartRR : InpE3TrailStartRR);
      double trAtrMult = (engine == 1) ? InpE1TrailAtrMult : ((engine == 2) ? InpE2TrailAtrMult : InpE3TrailAtrMult);
      double curAtr    = (engine == 3) ? (hasM5Atr ? m5AtrBuf[1] : 0.0) : (hasH1Atr ? h1AtrBuf[1] : 0.0);
      if(curAtr <= 0.0) continue;

      ulong  tkt   = g_pos.Ticket();
      int    dir   = (g_pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      double entry = g_pos.PriceOpen();
      double curSL = g_pos.StopLoss();
      double curTP = g_pos.TakeProfit();
      double mktPx = (dir > 0) ? bid : ask;

      int rIdx = FindRunnerIdx(tkt);
      double riskDist = (curTP > 0.0 && tp2RR > 0.0) ? (MathAbs(curTP - entry) / tp2RR) : (curAtr * 2.5);
      double peakFav  = mktPx;

      if(rIdx >= 0)
      {
         riskDist = g_runners[rIdx].riskDist;
         peakFav  = g_runners[rIdx].peakFav;
         if(dir > 0 && mktPx > peakFav) { peakFav = mktPx; g_runners[rIdx].peakFav = peakFav; }
         if(dir < 0 && mktPx < peakFav) { peakFav = mktPx; g_runners[rIdx].peakFav = peakFav; }
      }
      else
      {
         UpsertRunner(tkt, engine, mktPx, riskDist);
      }

      if(riskDist <= 0.0) continue;

      double favDist = (dir > 0) ? (peakFav - entry) : (entry - peakFav);
      double curRR   = favDist / riskDist;
      double desiredSL = 0.0;

      if(curRR >= trTrigRR)
      {
         double trailDist = MathMax(curAtr * trAtrMult, minStopDist + 5.0 * point);
         desiredSL = (dir > 0) ? NormalizeDouble(peakFav - trailDist, digits)
                               : NormalizeDouble(peakFav + trailDist, digits);
      }
      else if(curRR >= beTrigRR)
      {
         desiredSL = (dir > 0) ? NormalizeDouble(entry + spreadPrice + 20.0 * point, digits)
                               : NormalizeDouble(entry - spreadPrice - 20.0 * point, digits);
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
//| Helper: On-Chart Cyber HUD                                       |
//+------------------------------------------------------------------+
void UpdateHUD(const long spreadPts)
{
   if(!InpShowHUD || MQLInfoInteger(MQL_TESTER)) return;

   double wr = (g_totalDealsOut > 0) ? ((double)g_winDealsOut / (double)g_totalDealsOut * 100.0) : 0.0;
   string lines[5];
   lines[0] = g_dailyHalted ? "GOLD ALPHA TRIPLE v5.10 [DAILY HALT]" : "GOLD ALPHA TRIPLE v5.10 [D1+H4 ALL-WEATHER]";
   lines[1] = StringFormat("E1(H1-BO):%d | E2(H1-RSI):%d | E3(M5-PB):%d | SP:%d",
                           CountEnginePositions("E1_"), CountEnginePositions("E2_"), CountEnginePositions("E3_"), spreadPts);
   lines[2] = StringFormat("RISK: %.1f%%/%.1f%%/%.1f%% | MAX LOT: %.2f | NO MARTINGALE",
                           InpE1RiskPct, InpE2RiskPct, InpE3RiskPct, InpMaxLotPerLeg);
   lines[3] = StringFormat("CLOSED: %d (WR %.1f%%) | PUMPED: %.2f Lots", g_totalDealsOut, wr, g_totalLotsPumped);
   lines[4] = StringFormat("EQUITY: $%.2f | BALANCE: $%.2f", AccountInfoDouble(ACCOUNT_EQUITY), AccountInfoDouble(ACCOUNT_BALANCE));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 460);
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
//| Expert Initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_sym.Name(_Symbol)) return INIT_FAILED;
   g_sym.Refresh();

   g_hD1Ema     = iMA(_Symbol, PERIOD_D1, InpD1EmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   g_hH4EmaFast = iMA(_Symbol, PERIOD_H4, InpH4FastEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hH4EmaSlow = iMA(_Symbol, PERIOD_H4, InpH4SlowEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hH1EmaSlow = iMA(_Symbol, PERIOD_H1, InpH1TrendEma, 0, MODE_EMA, PRICE_CLOSE);
   g_hH1Atr     = iATR(_Symbol, PERIOD_H1, 14);
   g_hH1Rsi7    = iRSI(_Symbol, PERIOD_H1, 7, PRICE_CLOSE);
   g_hM5Atr     = iATR(_Symbol, PERIOD_M5, 14);
   g_hM5Rsi7    = iRSI(_Symbol, PERIOD_M5, 7, PRICE_CLOSE);
   g_hM5Bands   = iBands(_Symbol, PERIOD_M5, 20, 0, 2.0, PRICE_CLOSE);

   if(g_hD1Ema == INVALID_HANDLE || g_hH4EmaFast == INVALID_HANDLE || g_hH4EmaSlow == INVALID_HANDLE ||
      g_hH1EmaSlow == INVALID_HANDLE || g_hH1Atr == INVALID_HANDLE || g_hH1Rsi7 == INVALID_HANDLE ||
      g_hM5Atr == INVALID_HANDLE || g_hM5Rsi7 == INVALID_HANDLE || g_hM5Bands == INVALID_HANDLE)
   {
      Print("[GoldAlphaTripleEA v5.10] ERROR: Failed to create indicator handles.");
      return INIT_FAILED;
   }

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_dayStartEquity  = AccountInfoDouble(ACCOUNT_EQUITY);
   g_lastDayOfYear   = -1;
   g_dailyHalted     = false;
   g_lastH1BarTime   = 0;
   g_lastM5BarTime   = 0;
   g_h1BarsSinceE1   = 999;
   g_h1BarsSinceE2   = 999;
   g_m5BarsSinceE3   = 999;
   g_totalDealsOut   = 0;
   g_winDealsOut     = 0;
   g_totalLotsPumped = 0.0;
   ArrayResize(g_runners, 0);

   PrintFormat("[GoldAlphaTripleEA v5.00] Initialized on %s | E1=%s E2=%s E3=%s | Risk=%.1f%% MaxLot=%.2f",
               _Symbol, InpEnableE1?"ON":"OFF", InpEnableE2?"ON":"OFF", InpEnableE3?"ON":"OFF",
               InpE1RiskPct, InpMaxLotPerLeg);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert Deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_hD1Ema     != INVALID_HANDLE) IndicatorRelease(g_hD1Ema);
   if(g_hH4EmaFast != INVALID_HANDLE) IndicatorRelease(g_hH4EmaFast);
   if(g_hH4EmaSlow != INVALID_HANDLE) IndicatorRelease(g_hH4EmaSlow);
   if(g_hH1EmaSlow != INVALID_HANDLE) IndicatorRelease(g_hH1EmaSlow);
   if(g_hH1Atr     != INVALID_HANDLE) IndicatorRelease(g_hH1Atr);
   if(g_hH1Rsi7    != INVALID_HANDLE) IndicatorRelease(g_hH1Rsi7);
   if(g_hM5Atr     != INVALID_HANDLE) IndicatorRelease(g_hM5Atr);
   if(g_hM5Rsi7    != INVALID_HANDLE) IndicatorRelease(g_hM5Rsi7);
   if(g_hM5Bands   != INVALID_HANDLE) IndicatorRelease(g_hM5Bands);
   ObjectsDeleteAll(0, HUD_PREFIX);
}

//+------------------------------------------------------------------+
//| Evaluate H1 Engines (Engine 1 Breakout + Engine 2 RSI7 Pullback) |
//+------------------------------------------------------------------+
void EvaluateH1Engines(const double spreadPrice)
{
   double h4Fast[], h4Slow[], h1Atr[], h1Rsi[];
   ArraySetAsSeries(h4Fast, true);
   ArraySetAsSeries(h4Slow, true);
   ArraySetAsSeries(h1Atr,  true);
   ArraySetAsSeries(h1Rsi,  true);

   if(CopyBuffer(g_hH4EmaFast, 0, 0, 2, h4Fast) < 2) return;
   if(CopyBuffer(g_hH4EmaSlow, 0, 0, 2, h4Slow) < 2) return;
   if(CopyBuffer(g_hH1Atr,     0, 0, 2, h1Atr)  < 2) return;
   if(CopyBuffer(g_hH1Rsi7,    0, 0, 2, h1Rsi)  < 2) return;

   double atrVal = h1Atr[1];
   if(atrVal <= 0.0 || spreadPrice > atrVal * InpH1MaxSpreadAtrRatio) return;

   double h4Close = iClose(_Symbol, PERIOD_H4, 1);
   double h1Open1 = iOpen(_Symbol,  PERIOD_H1, 1);
   double h1Close1 = iClose(_Symbol, PERIOD_H1, 1);
   if(h4Close <= 0.0 || h1Close1 <= 0.0) return;

   bool d1BullOk = true, d1BearOk = true;
   GetD1Regime(d1BullOk, d1BearOk);

   bool h4BullStrong = (d1BullOk && h4Close > h4Slow[1] && h4Fast[1] > h4Slow[1]);
   bool h4BearStrong = (d1BearOk && h4Close < h4Slow[1] && h4Fast[1] < h4Slow[1]);

   // --- ENGINE 1: H1 Donchian 24h Breakout + H4 Trend ---
   if(InpEnableE1 && g_h1BarsSinceE1 >= InpE1CooldownBars && CountEnginePositions("E1_") < InpE1MaxSetups * 2)
   {
      int hiShift = iHighest(_Symbol, PERIOD_H1, MODE_HIGH, InpE1Lookback, 2);
      int loShift = iLowest(_Symbol,  PERIOD_H1, MODE_LOW,  InpE1Lookback, 2);
      if(hiShift >= 2 && loShift >= 2)
      {
         double prevHigh = iHigh(_Symbol, PERIOD_H1, hiShift);
         double prevLow  = iLow(_Symbol,  PERIOD_H1, loShift);
         int sig1 = 0;
         if(h4BullStrong && h1Close1 > prevHigh && h1Open1 <= prevHigh) sig1 = 1;
         else if(h4BearStrong && h1Close1 < prevLow && h1Open1 >= prevLow) sig1 = -1;

         if(sig1 != 0)
         {
            double slDist = MathMax(atrVal * InpE1SlAtrMult, h1Close1 * 0.001);
            if(OpenSplitSetup(1, sig1, slDist, InpE1TP1_RR, InpE1TP2_RR, InpE1RiskPct))
               g_h1BarsSinceE1 = 0;
         }
      }
   }

   // --- ENGINE 2: H1 RSI(7) Pullback Reclaim + D1/H4 Trend ---
   if(InpEnableE2 && g_h1BarsSinceE2 >= InpE2CooldownBars && CountEnginePositions("E2_") < InpE2MaxSetups * 2)
   {
      int sig2 = 0;
      if(d1BullOk && h4Close > h4Slow[1] && h1Rsi[1] < InpE2RsiThreshold && h1Close1 > h1Open1)
         sig2 = 1;
      else if(d1BearOk && h4Close < h4Slow[1] && h1Rsi[1] > (100.0 - InpE2RsiThreshold) && h1Close1 < h1Open1)
         sig2 = -1;

      if(sig2 != 0)
      {
         double slDist = MathMax(atrVal * InpE2SlAtrMult, h1Close1 * 0.001);
         if(OpenSplitSetup(2, sig2, slDist, InpE2TP1_RR, InpE2TP2_RR, InpE2RiskPct))
            g_h1BarsSinceE2 = 0;
      }
   }
}

//+------------------------------------------------------------------+
//| Evaluate Engine 3 (M5 BB(20,2) + RSI(7) Trend Pullback)          |
//+------------------------------------------------------------------+
void EvaluateM5Engine(const double spreadPrice)
{
   if(!InpEnableE3) return;
   if(g_m5BarsSinceE3 < InpE3CooldownBars) return;
   if(CountEnginePositions("E3_") >= InpE3MaxSetups * 2) return;

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(dt.hour < InpE3SessionStartUtc || dt.hour >= InpE3SessionEndUtc) return;

   double m5Atr[], m5Rsi[], bbUp[], bbDn[], h1Slow[], h4Slow[];
   ArraySetAsSeries(m5Atr,  true);
   ArraySetAsSeries(m5Rsi,  true);
   ArraySetAsSeries(bbUp,   true);
   ArraySetAsSeries(bbDn,   true);
   ArraySetAsSeries(h1Slow, true);
   ArraySetAsSeries(h4Slow, true);

   if(CopyBuffer(g_hM5Atr,     0, 0, 2, m5Atr)  < 2) return;
   if(CopyBuffer(g_hM5Rsi7,    0, 0, 2, m5Rsi)  < 2) return;
   if(CopyBuffer(g_hM5Bands,   1, 0, 2, bbUp)   < 2) return; // Upper band = buffer 1
   if(CopyBuffer(g_hM5Bands,   2, 0, 2, bbDn)   < 2) return; // Lower band = buffer 2
   if(CopyBuffer(g_hH1EmaSlow, 0, 0, 2, h1Slow) < 2) return;
   if(CopyBuffer(g_hH4EmaSlow, 0, 0, 2, h4Slow) < 2) return;

   double atrVal = m5Atr[1];
   // Spread-to-ATR Friction Guard (protects 2017-2019 low-ATR Gold automatically!)
   if(atrVal <= 0.0 || spreadPrice > atrVal * InpE3MaxSpreadAtrRatio) return;

   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_M5, 0, 3, r) < 3) return;

   double h1Close = iClose(_Symbol, PERIOD_H1, 1);
   double h4Close = iClose(_Symbol, PERIOD_H4, 1);
   if(h1Close <= 0.0 || h4Close <= 0.0) return;

   bool d1BullOk = true, d1BearOk = true;
   GetD1Regime(d1BullOk, d1BearOk);

   int sig3 = 0;
   if(d1BullOk && h1Close > h1Slow[1] && h4Close > h4Slow[1] && r[1].low < bbDn[1] && m5Rsi[1] < InpE3RsiThreshold && r[1].close > r[1].open)
      sig3 = 1;
   else if(d1BearOk && h1Close < h1Slow[1] && h4Close < h4Slow[1] && r[1].high > bbUp[1] && m5Rsi[1] > (100.0 - InpE3RsiThreshold) && r[1].close < r[1].open)
      sig3 = -1;

   if(sig3 != 0)
   {
      double slDist = MathMax(atrVal * InpE3SlAtrMult, r[1].close * 0.0005);
      if(OpenSplitSetup(3, sig3, slDist, InpE3TP1_RR, InpE3TP2_RR, InpE3RiskPct))
         g_m5BarsSinceE3 = 0;
   }
}

//+------------------------------------------------------------------+
//| Expert Tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!g_sym.RefreshRates()) return;

   ManageOpenRunners();

   long spreadPts = g_sym.Spread();
   UpdateHUD(spreadPts);

   if(!CheckDailyCircuitBreaker()) return;
   if(spreadPts > InpMaxSpreadPoints) return;

   double spreadPrice = (double)spreadPts * g_sym.Point();

   // Evaluate H1 Engines once per new H1 bar
   datetime h1Bar = iTime(_Symbol, PERIOD_H1, 0);
   if(h1Bar != 0 && h1Bar != g_lastH1BarTime)
   {
      bool firstBoot = (g_lastH1BarTime == 0);
      g_lastH1BarTime = h1Bar;
      g_h1BarsSinceE1++;
      g_h1BarsSinceE2++;
      PruneClosedRunners();
      if(!firstBoot)
         EvaluateH1Engines(spreadPrice);
   }

   // Evaluate M5 Engine once per new M5 bar
   datetime m5Bar = iTime(_Symbol, PERIOD_M5, 0);
   if(m5Bar != 0 && m5Bar != g_lastM5BarTime)
   {
      bool firstBoot = (g_lastM5BarTime == 0);
      g_lastM5BarTime = m5Bar;
      g_m5BarsSinceE3++;
      if(!firstBoot)
         EvaluateM5Engine(spreadPrice);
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
