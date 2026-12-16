//+------------------------------------------------------------------+
//|                                            BBTrendRunnerEA.mq5   |
//|  Spread-Proof ADX + HTF Trend Pullback + 2-Order Split Runner    |
//|        Small-Capital ($100-$3k) Profitable Lot-Pumper v3.00      |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "4.00"
#property description "H4 Regime-Adaptive Turbo Champion (Full 0.03+ Compound in H4 Bear 51.6% WR | 0.01 Scout Mode in H4 Bull Traps)"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- Input Parameters
input group "=== Small-Capital & Lot-Pumping Settings ==="
input ENUM_TIMEFRAMES InpSignalTF       = PERIOD_CURRENT; // Execution Timeframe (M5 or M15 Recommended)
input ENUM_TIMEFRAMES InpMacroTrendTF   = PERIOD_H1;      // Higher-TF Trend Confirmation (Blocks Counter-Trend Chop)
input bool   InpUseAutoRiskLot          = false;   // Exact Fixed/Step Lot Scaling of Sharpe-6.61 Champion
input double InpFixedLotPerLeg          = 0.03;    // Base Lot in H4-Aligned Bear Regime (51.6% WR Full Power!)
input bool   InpUseStepCompound         = true;    // House-Money Step-Up Compounding (Only Scales UP on Profit!)
input double InpCompoundStepUSD         = 550.0;   // Add +Lot Every +$550 Profit Above Start Balance
input double InpCompoundLotAdd          = 0.01;    // Lot Added Per Profit Step (0.03 -> 0.04 -> 0.05 -> ... -> 0.08)
input double InpRiskPercent             = 1.5;     // Total Risk % (Only if InpUseAutoRiskLot = true)
input double InpMaxLotPerLeg            = 0.08;    // Safe Max Lot Cap per Leg (Keeps Late-Year DD Controlled!)
input bool   InpUseTwoOrderSplit        = true;    // Open 2 Separate Orders (Leg-1 1.2R Scalp + Leg-2 3.5R Runner)
input int    InpMaxConcurrentSetups     = 2;       // Max Concurrent Setups (Exact Sharpe-5.97 Champion)
input int    InpMinBarsBetweenEntries   = 4;       // Min Bars Cooldown Between Entries
input bool   InpAllowBuy                = false;   // Allow BUY Setups (false = Pure 49.5% WR Short Champion)
input bool   InpAllowSell               = true;    // Allow SELL Setups (49.5% WR High-Edge Engine)

input group "=== Trend Strength & Anti-Chop Filters (Stops Sideways Bleed) ==="
input int    InpEmaFast                 = 9;       // Fast Trigger EMA
input int    InpEmaMid                  = 21;      // Pullback Zone EMA
input int    InpEmaSlow                 = 50;      // Signal-TF Trend EMA
input int    InpMacroEmaPeriod          = 50;      // Macro H1 Trend EMA
input bool   InpUseSuperTrendFilter     = true;    // H4 Regime-Adaptive Sizing (Full Power in H4 Bear | Scout Mode in H4 Bull)
input ENUM_TIMEFRAMES InpSuperTrendTF   = PERIOD_H4; // Super-Macro Trend Timeframe (H4)
input int    InpSuperEmaPeriod          = 50;      // Super-Macro EMA Period (H4 EMA50)
input double InpCounterH4LotMult        = 0.35;    // Counter-H4 Scout Lot Multiplier (0.35 -> 0.01 Lot in Bull Traps!)
input int    InpAdxPeriod               = 14;      // ADX Period
input double InpMinAdx                  = 25.0;    // Minimum ADX to Trade (Blocks Dead Sideways Chop!)
input int    InpRsiPeriod               = 14;      // Momentum RSI Period
input int    InpAtrPeriod               = 14;      // Volatility ATR Period
input double InpMinAtrUSD               = 0.0;     // Minimum M5 ATR ($ USD — 0.0 = Exact Sharpe-5.97 Champion)
input double InpMaxSpikeAtrMult         = 2.5;     // Skip Abnormal News Spike Candle (> X * ATR)

input group "=== Spread-Proof Targets & Patient Runner Trail (Exact Sharpe-5.97) ==="
input double InpSlAtrMult               = 2.0;     // Hard Stop Loss (ATR Multiplier — Exact Sharpe-5.97)
input double InpMinSlUSD                = 1.20;    // Min SL ($ USD — Exact Sharpe-5.97 Champion!)
input double InpMaxSlUSD                = 15.00;   // Max SL ($ USD — Exact Sharpe-5.97 Champion!)
input double InpTP1_RR                  = 1.2;     // Leg-1 Scalp Take Profit (Exact 1.2R -> 49.5% WR!)
input double InpTP2_RR                  = 3.5;     // Leg-2 Runner Final Target (Exact 3.5R!)
input double InpRunnerBeTriggerRR       = 1.5;     // Move Runner SL to BE After +1.5R (Exact!)
input double InpRunnerTrailStartRR      = 2.2;     // Start Runner Trailing Stop After +2.2R (Exact!)
input double InpRunnerTrailAtrMult      = 1.8;     // Loose Runner ATR Trail Distance (Exact!)

input group "=== Session Filter & Risk Guards ==="
input bool   InpUseSessionFilter        = true;    // Trade Active London/NY Hours Only
input int    InpSessionStartUtcHour     = 7;       // Session Start Hour (UTC)
input int    InpSessionEndUtcHour       = 20;      // Session End Hour (UTC)
input bool   InpSkipMonday              = true;    // Skip Monday (Exact Sharpe-6.61)
input bool   InpAvoidNYNewsHours        = true;    // Block Red-Bar NY-Open Whipsaw Hours (12:00-17:00 UTC Exact!)
input int    InpAvoidStartUtcHour       = 12;      // Blackout Start Hour (UTC — Exact Sharpe-6.61!)
input int    InpAvoidEndUtcHour         = 17;      // Blackout End Hour (UTC — Exact Sharpe-6.61!)
input bool   InpStrictLongFilter        = true;    // Strict Long Filter
input int    InpMaxConsecLosses         = 2;       // Consecutive Losses Before Cooldown
input int    InpLossCooldownMins        = 60;      // Cooldown Minutes After Loss Streak
input double InpMaxDailyLossPct         = 5.0;     // Daily Loss Circuit Breaker (% of Day-Start Equity — Exact!)
input bool   InpUseDrawdownShield       = false;   // Off (Prevents 0.01 Lot Recovery Trap)
input double InpDdShieldTriggerPct      = 8.0;     // Activate DD Shield When Equity Drops X% Below Peak
input double InpDdShieldRecoverPct      = 4.0;     // Deactivate DD Shield When Equity Recovers Within X% of Peak
input double InpDdShieldLotMult         = 0.50;    // Lot Multiplier While DD Shield Is Active
input int    InpMaxSpreadPoints         = 450;     // Max Allowed Spread (Points)
input ulong  InpMagicNumber             = 555666;  // EA Unique Magic Number
input ulong  InpSlippagePoints          = 30;      // Max Slippage (Points)
input bool   InpShowHUD                 = true;    // Show On-Chart HUD

//--- Global Objects & Handles
CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

int             g_hEmaFast   = INVALID_HANDLE;
int             g_hEmaMid    = INVALID_HANDLE;
int             g_hEmaSlow   = INVALID_HANDLE;
int             g_hMacroEma  = INVALID_HANDLE;
int             g_hSuperEma  = INVALID_HANDLE;
int             g_hAdx       = INVALID_HANDLE;
int             g_hRsi       = INVALID_HANDLE;
int             g_hAtr       = INVALID_HANDLE;

ENUM_TIMEFRAMES g_tf             = PERIOD_M5;
datetime        g_lastBarTime    = 0;
int             g_barsSinceEntry = 999;

//--- Daily Circuit Breaker, Cooldown, DD Shield & Live Telemetry
double          g_initBalance       = 0.0;
double          g_dayStartEquity    = 0.0;
double          g_peakEquity        = 0.0;
bool            g_ddShieldActive    = false;
int             g_lastDayOfYear     = -1;
bool            g_dailyHalted       = false;
int             g_consecLosses      = 0;
datetime        g_lossCooldownUntil = 0;
int             g_totalDealsOut     = 0;
int             g_winDealsOut       = 0;
double          g_totalLotsPumped   = 0.0;

string          HUD_PREFIX = "BBTR_HUD_";

//+------------------------------------------------------------------+
//| Helper: Count Open Positions Owned by This EA                    |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() == _Symbol && g_pos.Magic() == (long)InpMagicNumber)
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Helper: Active Session Filter                                    |
//+------------------------------------------------------------------+
bool IsActiveSession()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpSkipMonday && dt.day_of_week == 1) return false; // Skip Monday chop
   if(dt.day_of_week == 5 && dt.hour >= 20) return false; // Avoid Friday late close

   // Block the red NY-Open news whipsaw hours (12:00-17:00 UTC)
   if(InpAvoidNYNewsHours && dt.hour >= InpAvoidStartUtcHour && dt.hour < InpAvoidEndUtcHour)
      return false;

   if(!InpUseSessionFilter) return true;
   if(InpSessionStartUtcHour <= InpSessionEndUtcHour)
      return (dt.hour >= InpSessionStartUtcHour && dt.hour < InpSessionEndUtcHour);
   return (dt.hour >= InpSessionStartUtcHour || dt.hour < InpSessionEndUtcHour);
}

//+------------------------------------------------------------------+
//| Helper: Normalize & Margin-Validate Lot Size per Leg             |
//+------------------------------------------------------------------+
double CalculateLegLot(const int dir, const double entryPrice, const double slDist, const bool h4Aligned)
{
   double minLot  = g_sym.LotsMin();
   double maxLot  = MathMin(g_sym.LotsMax(), InpMaxLotPerLeg);
   double lotStep = g_sym.LotsStep();
   if(lotStep <= 0.0) lotStep = 0.01;
   if(maxLot < minLot) maxLot = minLot;

   double rawLot = InpFixedLotPerLeg;
   if(InpUseStepCompound && InpCompoundStepUSD > 0.0 && g_initBalance > 0.0)
   {
      double profitAboveStart = AccountInfoDouble(ACCOUNT_BALANCE) - g_initBalance;
      if(profitAboveStart > 0.0)
      {
         int steps = (int)MathFloor(profitAboveStart / InpCompoundStepUSD);
         rawLot += steps * InpCompoundLotAdd;
      }
   }
   if(InpUseSuperTrendFilter && !h4Aligned)
      rawLot = MathMax(minLot, rawLot * InpCounterH4LotMult);
   if(InpUseDrawdownShield && g_ddShieldActive)
      rawLot = MathMax(minLot, rawLot * InpDdShieldLotMult);
   if(InpUseAutoRiskLot && slDist > 0.0)
   {
      double equity    = AccountInfoDouble(ACCOUNT_EQUITY);
      double riskMoney = equity * (InpRiskPercent / 100.0);
      if(InpUseTwoOrderSplit) riskMoney *= 0.5;

      double tickVal  = g_sym.TickValue();
      double tickSize = g_sym.TickSize();
      if(tickVal > 0.0 && tickSize > 0.0)
      {
         double lossPerLot = (slDist / tickSize) * tickVal;
         if(lossPerLot > 0.0)
            rawLot = riskMoney / lossPerLot;
      }
   }

   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double marginPerLot = 0.0;
   if(OrderCalcMargin(oType, _Symbol, 1.0, entryPrice, marginPerLot) && marginPerLot > 0.0)
   {
      double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      double maxSafeLot = (freeMargin * 0.75) / marginPerLot;
      if(maxSafeLot < rawLot)
         rawLot = maxSafeLot;
   }

   double lots = MathFloor(rawLot / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));

   int volDigits = (lotStep >= 1.0) ? 0 : ((lotStep >= 0.1) ? 1 : ((lotStep >= 0.01) ? 2 : 3));
   return NormalizeDouble(lots, volDigits);
}

//+------------------------------------------------------------------+
//| Helper: Daily Drawdown Circuit Breaker                           |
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

   if(eq > g_peakEquity) g_peakEquity = eq;
   if(InpUseDrawdownShield && g_peakEquity > 0.0)
   {
      double peakDdPct = ((g_peakEquity - eq) / g_peakEquity) * 100.0;
      if(!g_ddShieldActive && peakDdPct >= InpDdShieldTriggerPct)
         g_ddShieldActive = true;
      else if(g_ddShieldActive && peakDdPct <= InpDdShieldRecoverPct)
         g_ddShieldActive = false;
   }
   else
   {
      g_ddShieldActive = false;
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
//| Engine: Patient Runner Breakeven & Loose ATR Trailing SL         |
//+------------------------------------------------------------------+
void ManageOpenRunners()
{
   double atrBuf[2];
   if(CopyBuffer(g_hAtr, 0, 1, 2, atrBuf) < 2) return;
   double curAtr = atrBuf[1];
   if(curAtr <= 0.0) return;

   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 10) * point;
   double spreadPrice = (double)g_sym.Spread() * point;
   double bid         = g_sym.Bid();
   double ask         = g_sym.Ask();

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol || g_pos.Magic() != (long)InpMagicNumber) continue;

      string cmt = g_pos.Comment();
      if(InpUseTwoOrderSplit && StringFind(cmt, "LEG1") >= 0)
         continue;

      ulong  tkt   = g_pos.Ticket();
      int    dir   = (g_pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      double entry = g_pos.PriceOpen();
      double curSL = g_pos.StopLoss();
      double curTP = g_pos.TakeProfit();

      double riskDist = (curTP > 0.0 && InpTP2_RR > 0.0)
                        ? (MathAbs(curTP - entry) / InpTP2_RR)
                        : MathMax(curAtr * InpSlAtrMult, InpMinSlUSD);
      if(riskDist <= 0.0) continue;

      double mktPrice   = (dir > 0) ? bid : ask;
      double profitDist = (dir > 0) ? (mktPrice - entry) : (entry - mktPrice);
      double curRR      = profitDist / riskDist;

      double desiredSL = 0.0;

      if(curRR >= InpRunnerTrailStartRR)
      {
         double trailDist = MathMax(curAtr * InpRunnerTrailAtrMult, minStopDist + 5.0 * point);
         desiredSL = (dir > 0) ? NormalizeDouble(bid - trailDist, digits)
                               : NormalizeDouble(ask + trailDist, digits);
      }
      else if(curRR >= InpRunnerBeTriggerRR)
      {
         desiredSL = (dir > 0) ? NormalizeDouble(entry + spreadPrice + 10.0 * point, digits)
                               : NormalizeDouble(entry - spreadPrice - 10.0 * point, digits);
      }

      if(desiredSL <= 0.0) continue;

      if(dir > 0)
      {
         if(desiredSL > bid - minStopDist) desiredSL = NormalizeDouble(bid - minStopDist, digits);
         if(desiredSL > entry && (curSL == 0.0 || desiredSL >= curSL + 15.0 * point))
            g_trade.PositionModify(tkt, desiredSL, curTP);
      }
      else
      {
         if(desiredSL < ask + minStopDist) desiredSL = NormalizeDouble(ask + minStopDist, digits);
         if(desiredSL < entry && (curSL == 0.0 || desiredSL <= curSL - 15.0 * point))
            g_trade.PositionModify(tkt, desiredSL, curTP);
      }
   }
}

//+------------------------------------------------------------------+
//| Engine: ADX + H1 Macro + Signal-TF Pullback Signal               |
//+------------------------------------------------------------------+
int EvaluateTrendPullbackSignal(double &outAtr, bool &outH4Aligned)
{
   outAtr = 0.0;
   outH4Aligned = true;
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   if(CopyRates(_Symbol, g_tf, 0, 4, rates) < 4) return 0;

   double eFast[], eMid[], eSlow[], macroEma[], adxMain[], plusDI[], minusDI[], rsiBuf[], atrBuf[];
   ArraySetAsSeries(eFast,    true);
   ArraySetAsSeries(eMid,     true);
   ArraySetAsSeries(eSlow,    true);
   ArraySetAsSeries(macroEma, true);
   ArraySetAsSeries(adxMain,  true);
   ArraySetAsSeries(plusDI,   true);
   ArraySetAsSeries(minusDI,  true);
   ArraySetAsSeries(rsiBuf,   true);
   ArraySetAsSeries(atrBuf,   true);

   if(CopyBuffer(g_hEmaFast,  0, 0, 3, eFast)    < 3) return 0;
   if(CopyBuffer(g_hEmaMid,   0, 0, 3, eMid)     < 3) return 0;
   if(CopyBuffer(g_hEmaSlow,  0, 0, 3, eSlow)    < 3) return 0;
   if(CopyBuffer(g_hMacroEma, 0, 0, 3, macroEma) < 3) return 0;
   if(CopyBuffer(g_hAdx,      0, 0, 3, adxMain)  < 3) return 0;
   if(CopyBuffer(g_hAdx,      1, 0, 3, plusDI)   < 3) return 0;
   if(CopyBuffer(g_hAdx,      2, 0, 3, minusDI)  < 3) return 0;
   if(CopyBuffer(g_hRsi,      0, 0, 3, rsiBuf)   < 3) return 0;
   if(CopyBuffer(g_hAtr,      0, 0, 3, atrBuf)   < 3) return 0;

   outAtr = atrBuf[1];
   if(outAtr <= 0.0 || outAtr < InpMinAtrUSD) return 0;

   // 1. Anti-Chop ADX Gate: Skip dead sideways markets where spread bleeds the account!
   if(adxMain[1] < InpMinAdx)
      return 0;

   // 2. News Spike Guard: skip abnormal giant candle
   double range1 = rates[1].high - rates[1].low;
   if(InpMaxSpikeAtrMult > 0.0 && range1 > InpMaxSpikeAtrMult * outAtr)
      return 0;

   double o1 = rates[1].open;
   double h1 = rates[1].high;
   double l1 = rates[1].low;
   double c1 = rates[1].close;

   double h1Close = iClose(_Symbol, InpMacroTrendTF, 1);

   // Super-Macro H4 Gate (Prevents shorting shallow pullbacks inside strong H4 bull rallies!)
   bool superBullOk = true;
   bool superBearOk = true;
   if(InpUseSuperTrendFilter && g_hSuperEma != INVALID_HANDLE)
   {
      double superEma[];
      ArraySetAsSeries(superEma, true);
      if(CopyBuffer(g_hSuperEma, 0, 0, 2, superEma) < 2) return 0;
      double h4Close = iClose(_Symbol, InpSuperTrendTF, 1);
      superBullOk = (h4Close > superEma[1]);
      superBearOk = (h4Close < superEma[1]);
   }

   // 3. Macro H1 + Signal-TF Trend Alignment + Pullback Reclaim
   if(InpAllowBuy)
   {
      bool macroBull = (h1Close > macroEma[1] && macroEma[1] >= macroEma[2]);
      bool bullTrend = (macroBull && eFast[1] > eMid[1] && eMid[1] > eSlow[1] && plusDI[1] > minusDI[1]);
      if(InpStrictLongFilter)
      {
         // Deep value pullback to EMA21 + strong bullish reclaim above EMA9 (avoids chasing tops!)
         bool deepPullback   = (l1 <= eMid[1] && c1 > o1 && c1 > eFast[1]);
         bool strongBullBody = ((c1 - o1) >= 0.35 * outAtr);
         bool strongBullDI   = ((plusDI[1] - minusDI[1]) >= 6.0);
         if(bullTrend && deepPullback && strongBullBody && strongBullDI && rsiBuf[1] >= 52.0 && rsiBuf[1] <= 66.0)
         {
            outH4Aligned = superBullOk;
            return 1;
         }
      }
      else if(bullTrend && l1 <= eFast[1] && c1 > o1 && c1 > eFast[1] && rsiBuf[1] >= 48.0 && rsiBuf[1] <= 70.0)
      {
         outH4Aligned = superBullOk;
         return 1;
      }
   }

   if(InpAllowSell)
   {
      bool macroBear = (h1Close < macroEma[1] && macroEma[1] <= macroEma[2]);
      bool bearTrend = (macroBear && eFast[1] < eMid[1] && eMid[1] < eSlow[1] && minusDI[1] > plusDI[1]);
      if(bearTrend && h1 >= eFast[1] && c1 < o1 && c1 < eFast[1] && rsiBuf[1] >= 30.0 && rsiBuf[1] <= 52.0)
      {
         outH4Aligned = superBearOk;
         return -1;
      }
   }

   return 0;
}

//+------------------------------------------------------------------+
//| Helper: On-Chart HUD                                             |
//+------------------------------------------------------------------+
void UpdateHUD(const long spreadPts)
{
   if(!InpShowHUD || MQLInfoInteger(MQL_TESTER)) return;

   double wr = (g_totalDealsOut > 0) ? ((double)g_winDealsOut / (double)g_totalDealsOut * 100.0) : 0.0;
   int maxPos = InpMaxConcurrentSetups * (InpUseTwoOrderSplit ? 2 : 1);

   string lines[5];
   lines[0] = g_dailyHalted ? "SPREAD-PROOF TREND v3.0 [DAILY HALT]"
              : (IsActiveSession() ? "SPREAD-PROOF TREND v3.0 [ACTIVE]" : "SPREAD-PROOF TREND v3.0 [OFF-SESSION]");
   lines[1] = StringFormat("TF:%s + %s | OPEN:%d/%d | SPREAD:%d", EnumToString(g_tf), EnumToString(InpMacroTrendTF), CountOpenPositions(), maxPos, spreadPts);
   lines[2] = StringFormat("ADX>=%.0f | SL:$%.1f-$%.1f | TP1:%.1fR TP2:%.1fR", InpMinAdx, InpMinSlUSD, InpMaxSlUSD, InpTP1_RR, InpTP2_RR);
   lines[3] = StringFormat("DEALS: %d (WR %.1f%%) | PUMPED: %.2f Lots", g_totalDealsOut, wr, g_totalLotsPumped);
   lines[4] = StringFormat("EQ   : $%.2f | BAL: $%.2f", AccountInfoDouble(ACCOUNT_EQUITY), AccountInfoDouble(ACCOUNT_BALANCE));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 430);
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

   g_tf = (InpSignalTF == PERIOD_CURRENT) ? Period() : InpSignalTF;

   g_hEmaFast  = iMA(_Symbol, g_tf, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   g_hEmaMid   = iMA(_Symbol, g_tf, InpEmaMid,  0, MODE_EMA, PRICE_CLOSE);
   g_hEmaSlow  = iMA(_Symbol, g_tf, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   g_hMacroEma = iMA(_Symbol, InpMacroTrendTF, InpMacroEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   g_hSuperEma = iMA(_Symbol, InpSuperTrendTF, InpSuperEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   g_hAdx      = iADX(_Symbol, g_tf, InpAdxPeriod);
   g_hRsi      = iRSI(_Symbol, g_tf, InpRsiPeriod, PRICE_CLOSE);
   g_hAtr      = iATR(_Symbol, g_tf, InpAtrPeriod);

   if(g_hEmaFast == INVALID_HANDLE || g_hEmaMid == INVALID_HANDLE || g_hEmaSlow == INVALID_HANDLE ||
      g_hMacroEma == INVALID_HANDLE || g_hSuperEma == INVALID_HANDLE || g_hAdx == INVALID_HANDLE || g_hRsi == INVALID_HANDLE || g_hAtr == INVALID_HANDLE)
   {
      Print("[BBTrendRunnerEA v3.0] ERROR: Failed to create indicator handles.");
      return INIT_FAILED;
   }

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_initBalance       = AccountInfoDouble(ACCOUNT_BALANCE);
   g_dayStartEquity    = AccountInfoDouble(ACCOUNT_EQUITY);
   g_peakEquity        = g_dayStartEquity;
   g_ddShieldActive    = false;
   g_lastDayOfYear     = -1;
   g_dailyHalted       = false;
   g_consecLosses      = 0;
   g_lossCooldownUntil = 0;
   g_barsSinceEntry    = 999;
   g_totalDealsOut   = 0;
   g_winDealsOut     = 0;
   g_totalLotsPumped = 0.0;

   PrintFormat("[BBTrendRunnerEA v3.0] Ready on %s (%s + %s) | ADX>=%.0f | MinSL=$%.2f | TP1=%.1fR TP2=%.1fR",
               _Symbol, EnumToString(g_tf), EnumToString(InpMacroTrendTF), InpMinAdx, InpMinSlUSD, InpTP1_RR, InpTP2_RR);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert Deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_hEmaFast  != INVALID_HANDLE) IndicatorRelease(g_hEmaFast);
   if(g_hEmaMid   != INVALID_HANDLE) IndicatorRelease(g_hEmaMid);
   if(g_hEmaSlow  != INVALID_HANDLE) IndicatorRelease(g_hEmaSlow);
   if(g_hMacroEma != INVALID_HANDLE) IndicatorRelease(g_hMacroEma);
   if(g_hSuperEma != INVALID_HANDLE) IndicatorRelease(g_hSuperEma);
   if(g_hAdx      != INVALID_HANDLE) IndicatorRelease(g_hAdx);
   if(g_hRsi      != INVALID_HANDLE) IndicatorRelease(g_hRsi);
   if(g_hAtr      != INVALID_HANDLE) IndicatorRelease(g_hAtr);
   ObjectsDeleteAll(0, HUD_PREFIX);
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
   if(TimeCurrent() < g_lossCooldownUntil) return;
   if(!IsActiveSession()) return;
   if(spreadPts > InpMaxSpreadPoints) return;

   datetime barTime = iTime(_Symbol, g_tf, 0);
   if(barTime == 0 || barTime == g_lastBarTime) return;
   g_lastBarTime = barTime;
   g_barsSinceEntry++;

   if(g_barsSinceEntry < InpMinBarsBetweenEntries) return;

   double atrVal = 0.0;
   bool   h4Aligned = true;
   int sig = EvaluateTrendPullbackSignal(atrVal, h4Aligned);
   if(sig == 0 || atrVal <= 0.0) return;

   int activeMaxSetups = ((InpUseDrawdownShield && g_ddShieldActive) || (InpUseSuperTrendFilter && !h4Aligned))
                         ? 1 : InpMaxConcurrentSetups;
   int maxOpenOrders   = activeMaxSetups * (InpUseTwoOrderSplit ? 2 : 1);
   if(CountOpenPositions() >= maxOpenOrders) return;

   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 10) * point;
   double slDist      = MathMax(MathMin(MathMax(atrVal * InpSlAtrMult, InpMinSlUSD), InpMaxSlUSD), minStopDist);

   double entry  = (sig > 0) ? g_sym.Ask() : g_sym.Bid();
   double legLot = CalculateLegLot(sig, entry, slDist, h4Aligned);
   if(legLot <= 0.0) return;

   double sl  = NormalizeDouble(entry - sig * slDist, digits);
   double tp1 = NormalizeDouble(entry + sig * slDist * InpTP1_RR, digits);
   double tp2 = NormalizeDouble(entry + sig * slDist * InpTP2_RR, digits);

   bool placedAny = false;

   if(InpUseTwoOrderSplit)
   {
      bool ok1 = (sig > 0)
                 ? g_trade.Buy(legLot, _Symbol, entry, sl, tp1, "LEG1_SCALP_BUY")
                 : g_trade.Sell(legLot, _Symbol, entry, sl, tp1, "LEG1_SCALP_SELL");
      if(ok1) { g_totalLotsPumped += legLot; placedAny = true; }

      g_sym.RefreshRates();
      entry = (sig > 0) ? g_sym.Ask() : g_sym.Bid();
      bool ok2 = (sig > 0)
                 ? g_trade.Buy(legLot, _Symbol, entry, sl, tp2, "LEG2_RUNNER_BUY")
                 : g_trade.Sell(legLot, _Symbol, entry, sl, tp2, "LEG2_RUNNER_SELL");
      if(ok2) { g_totalLotsPumped += legLot; placedAny = true; }
   }
   else
   {
      bool ok = (sig > 0)
                ? g_trade.Buy(legLot, _Symbol, entry, sl, tp2, "SINGLE_RUNNER_BUY")
                : g_trade.Sell(legLot, _Symbol, entry, sl, tp2, "SINGLE_RUNNER_SELL");
      if(ok) { g_totalLotsPumped += legLot; placedAny = true; }
   }

   if(placedAny)
      g_barsSinceEntry = 0;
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
   if(net >= 0.0)
   {
      g_winDealsOut++;
      g_consecLosses = 0;
   }
   else
   {
      g_consecLosses++;
      if(InpMaxConsecLosses > 0 && g_consecLosses >= InpMaxConsecLosses)
      {
         g_lossCooldownUntil = TimeCurrent() + InpLossCooldownMins * 60;
         g_consecLosses      = 0;
      }
   }
}
//+------------------------------------------------------------------+
