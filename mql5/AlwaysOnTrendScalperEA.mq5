//+------------------------------------------------------------------+
//|                                     AlwaysOnTrendScalperEA.mq5   |
//|     Always-On High-Frequency Trend + 10-Pip Grid + Cut Loss      |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "2.30"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- Input Parameters
input group "=== Trend Detection ==="
input ENUM_TIMEFRAMES InpTrendTimeframe = PERIOD_M1; // Trend Timeframe (Works on Any Chart TF)
input int    InpEmaFast          = 9;       // Fast EMA Period
input int    InpEmaSlow          = 21;      // Slow EMA Period

input group "=== 100-Point Step Entry & Grid ==="
input double InpStepPips         = 100.0;   // Step Distance (100 = $1.00 on Gold, e.g. 3610->3611)
input int    InpMaxPositions     = 25;      // Max Concurrent Positions
input int    InpCooldownSeconds  = 3;       // Min Seconds Between Orders
input int    InpMaxSpreadPoints  = 600;     // Max Allowed Spread (Points)

input group "=== Lot Sizing ==="
input double InpBaseLot          = 0.01;    // Base Lot Size
input double InpGridLotMult      = 1.15;    // Lot Multiplier on Drawdown Grid (1.0 = Flat)
input double InpMaxLot           = 0.50;    // Max Single Order Lot

input group "=== Take Profit & Capital-Based Cut Loss ==="
input double InpBasketProfitUSD      = 2.50;  // Close All Basket Profit ($)
input double InpCustomInitialCapital = 0.0;   // Initial Capital ($) (0 = Auto Account Balance)
input double InpCutLossPctOfCapital  = 20.0;  // Cut Loss % of Initial Capital (0 = Disabled)
input int    InpCutLossCooldownSec   = 60;    // Cooldown Seconds After Cut Loss
input bool   InpCloseOnTrendFlip     = true;  // Close All & Auto-Enter New Trend on Flip

input group "=== Execution & HUD ==="
input bool   InpManageAllSymbolOrders = true; // Manage Manual Orders on Same Symbol Too
input ulong  InpMagicNumber      = 777888;  // EA Magic Number
input ulong  InpSlippagePoints   = 30;      // Max Slippage (Points)
input bool   InpShowHUD          = true;    // Show On-Chart Status HUD

//--- Global Objects & Handles
CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

int      g_hEmaFast       = INVALID_HANDLE;
int      g_hEmaSlow       = INVALID_HANDLE;
datetime g_lastEntryTime  = 0;
datetime g_cutLossUntil   = 0;
double   g_initialCapital = 0.0;

string   HUD_PREFIX       = "AOT_HUD_";

//+------------------------------------------------------------------+
//| Helper: Get 1 Pip Size in Price Units                            |
//+------------------------------------------------------------------+
double GetPipSize()
{
   int    digits = g_sym.Digits();
   double point  = g_sym.Point();
   // 3-digit Gold (0.001) & 5-digit FX (0.00001): 1 unit = 10 points (so 100 = $1.00 on Gold)
   if(digits == 3 || digits == 5)
      return point * 10.0;
   return point;
}

//+------------------------------------------------------------------+
//| Helper: Determine Current Trend (+1 Bull, -1 Bear, 0 Neutral)    |
//+------------------------------------------------------------------+
int GetTrendDirection()
{
   double fast[], slow[];
   ArraySetAsSeries(fast, true);
   ArraySetAsSeries(slow, true);

   if(CopyBuffer(g_hEmaFast, 0, 0, 2, fast) < 2) return 0;
   if(CopyBuffer(g_hEmaSlow, 0, 0, 2, slow) < 2) return 0;

   if(fast[0] > slow[0]) return  1;
   if(fast[0] < slow[0]) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Helper: Check if Position is Managed by This EA                  |
//+------------------------------------------------------------------+
bool IsManagedPosition()
{
   if(g_pos.Symbol() != _Symbol) return false;
   if(InpManageAllSymbolOrders)  return true;
   return (g_pos.Magic() == InpMagicNumber);
}

//+------------------------------------------------------------------+
//| Helper: Collect Basket Stats                                     |
//+------------------------------------------------------------------+
void GetBasketStats(int &outCount, int &outNetDir, double &outTotalLots,
                    double &outTotalProfit, double &outLastOpenPrice, double &outLastLot)
{
   outCount         = 0;
   outNetDir        = 0;
   outTotalLots     = 0.0;
   outTotalProfit   = 0.0;
   outLastOpenPrice = 0.0;
   outLastLot       = InpBaseLot;

   datetime latestTime = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(!IsManagedPosition()) continue;

      outCount++;
      outNetDir       = (g_pos.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
      outTotalLots   += g_pos.Volume();
      outTotalProfit += g_pos.Profit() + g_pos.Swap() + g_pos.Commission();

      if(g_pos.Time() >= latestTime)
      {
         latestTime       = g_pos.Time();
         outLastOpenPrice = g_pos.PriceOpen();
         outLastLot       = g_pos.Volume();
      }
   }
}

//+------------------------------------------------------------------+
//| Helper: Close All Managed Positions                              |
//+------------------------------------------------------------------+
void CloseAllMagicPositions(const string reason)
{
   int closed = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(IsManagedPosition())
      {
         if(g_trade.PositionClose(g_pos.Ticket(), InpSlippagePoints))
            closed++;
      }
   }
   if(closed > 0)
      PrintFormat("[AlwaysOnTrend] Closed %d positions (%s)", closed, reason);
}

//+------------------------------------------------------------------+
//| Helper: Normalize Lot Size                                       |
//+------------------------------------------------------------------+
double NormalizeLot(const double rawLot)
{
   double minLot  = g_sym.LotsMin();
   double maxLot  = MathMin(g_sym.LotsMax(), InpMaxLot);
   double lotStep = g_sym.LotsStep();

   double clamped = MathMax(minLot, MathMin(maxLot, rawLot));
   double steps   = MathRound(clamped / lotStep);
   double lot     = steps * lotStep;
   lot = MathMax(minLot, MathMin(maxLot, lot));
   return NormalizeDouble(lot, 2);
}

//+------------------------------------------------------------------+
//| Helper: Update On-Chart Cyber HUD                                |
//+------------------------------------------------------------------+
void UpdateHUD(const int trend, const int posCount, const double totalLots,
               const double floatPnL, const long spreadPts, const bool algoOk,
               const double cutLossUSD, const double equityFloor)
{
   if(!InpShowHUD) return;

   string trendStr = (trend == 1) ? "BULLISH (BUY)" : ((trend == -1) ? "BEARISH (SELL)" : "NEUTRAL");
   color  trendClr = (trend == 1) ? clrLime : ((trend == -1) ? clrTomato : clrGold);
   color  pnlClr   = (floatPnL >= 0.0) ? clrLime : clrOrangeRed;

   string statusLine = algoOk ? "ALWAYS-ON 100-PT AUTO-FLIP v2.6 [ON]"
                              : "ALGO TRADING OFF! (PRESS CTRL+E)";
   if(algoOk && TimeCurrent() < g_cutLossUntil)
      statusLine = StringFormat("CUT LOSS COOLDOWN (%ds)", (int)(g_cutLossUntil - TimeCurrent()));

   string lines[6];
   lines[0] = statusLine;
   lines[1] = StringFormat("TREND (%s): %s | STEP: %.0f pts",
                           EnumToString(InpTrendTimeframe), trendStr, InpStepPips);
   lines[2] = StringFormat("POS    : %d / %d | LOTS: %.2f", posCount, InpMaxPositions, totalLots);
   lines[3] = StringFormat("PNL    : $%.2f / Target +$%.2f", floatPnL, InpBasketProfitUSD);
   lines[4] = (InpCutLossPctOfCapital > 0.0)
              ? StringFormat("CUTLOSS: -$%.2f (%.0f%% of $%.0f) | Floor $%.2f",
                             cutLossUSD, InpCutLossPctOfCapital, g_initialCapital, equityFloor)
              : "CUTLOSS: DISABLED";
   lines[5] = StringFormat("SPREAD : %d pts | EQUITY: $%.2f", spreadPts, AccountInfoDouble(ACCOUNT_EQUITY));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 395);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 135);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BGCOLOR, C'16,20,28');
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_COLOR, clrAqua);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   }

   for(int i = 0; i < 6; i++)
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
      color c = clrWhiteSmoke;
      if(i == 0)      c = (algoOk && TimeCurrent() >= g_cutLossUntil) ? clrAqua : clrRed;
      else if(i == 1) c = trendClr;
      else if(i == 3) c = pnlClr;
      else if(i == 4) c = clrOrange;
      ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   }
}

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_sym.Name(_Symbol))
      return INIT_FAILED;
   g_sym.Refresh();

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_hEmaFast = iMA(_Symbol, InpTrendTimeframe, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   g_hEmaSlow = iMA(_Symbol, InpTrendTimeframe, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);

   if(g_hEmaFast == INVALID_HANDLE || g_hEmaSlow == INVALID_HANDLE)
   {
      Print("[AlwaysOnTrend] ERROR: Failed to create EMA handles.");
      return INIT_FAILED;
   }

   g_initialCapital = (InpCustomInitialCapital > 0.0)
                      ? InpCustomInitialCapital
                      : AccountInfoDouble(ACCOUNT_BALANCE);

   PrintFormat("[AlwaysOnTrend v2.3] Initialized on %s | Step=%.1f pips | InitCap=$%.2f | CutLoss=%.1f%%",
               _Symbol, InpStepPips, g_initialCapital, InpCutLossPctOfCapital);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_hEmaFast != INVALID_HANDLE) IndicatorRelease(g_hEmaFast);
   if(g_hEmaSlow != INVALID_HANDLE) IndicatorRelease(g_hEmaSlow);
   ObjectsDeleteAll(0, HUD_PREFIX);
}

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!g_sym.RefreshRates()) return;

   int trend = GetTrendDirection();

   int    posCount = 0, netDir = 0;
   double totalLots = 0.0, floatPnL = 0.0, lastOpenPrice = 0.0, lastLot = InpBaseLot;
   GetBasketStats(posCount, netDir, totalLots, floatPnL, lastOpenPrice, lastLot);

   double equity      = AccountInfoDouble(ACCOUNT_EQUITY);
   double cutLossUSD  = g_initialCapital * (InpCutLossPctOfCapital / 100.0);
   double equityFloor = g_initialCapital - cutLossUSD;

   long spreadPts = g_sym.Spread();
   bool algoOk    = (bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) &&
                    (bool)MQLInfoInteger(MQL_TRADE_ALLOWED);

   UpdateHUD(trend, posCount, totalLots, floatPnL, spreadPts, algoOk, cutLossUSD, equityFloor);

   if(!algoOk) return;

   // 1. Capital-Based Cut Loss Check
   if(InpCutLossPctOfCapital > 0.0 && posCount > 0 &&
      (equity <= equityFloor || floatPnL <= -cutLossUSD))
   {
      CloseAllMagicPositions(StringFormat("CUT LOSS (Equity $%.2f <= Floor $%.2f)", equity, equityFloor));
      g_initialCapital = (InpCustomInitialCapital > 0.0)
                         ? InpCustomInitialCapital
                         : AccountInfoDouble(ACCOUNT_BALANCE);
      g_cutLossUntil   = TimeCurrent() + InpCutLossCooldownSec;
      return;
   }

   // 2. Basket Take Profit: Close all when target profit reached
   if(posCount > 0 && floatPnL >= InpBasketProfitUSD)
   {
      CloseAllMagicPositions(StringFormat("Basket TP $%.2f", floatPnL));
      return;
   }

   // 3. Auto Close & Enter New Trend on Trend Reversal
   if(InpCloseOnTrendFlip && posCount > 0 && trend != 0 && trend != netDir)
   {
      CloseAllMagicPositions("Trend Flip");
      g_lastEntryTime = 0;
      GetBasketStats(posCount, netDir, totalLots, floatPnL, lastOpenPrice, lastLot);
   }

   // 4. Entry & 10-Pip Step Check
   if(TimeCurrent() < g_cutLossUntil) return;
   if(trend == 0) return;
   if(posCount >= InpMaxPositions) return;
   if(spreadPts > InpMaxSpreadPoints) return;
   if((TimeCurrent() - g_lastEntryTime) < InpCooldownSeconds) return;

   double pipSize = GetPipSize();
   double ask     = g_sym.Ask();
   double bid     = g_sym.Bid();

   int    orderDir = (posCount > 0) ? netDir : trend;
   double lot      = NormalizeLot(InpBaseLot);
   string comment  = "AlwaysOnTrend";

   if(posCount > 0)
   {
      double curPrice = (orderDir == 1) ? ask : bid;
      double diffPips = (orderDir == 1) ? ((curPrice - lastOpenPrice) / pipSize)
                                        : ((lastOpenPrice - curPrice) / pipSize);

      // Only open additional orders when the previous order is in drawdown by InpStepPips
      if(diffPips > -InpStepPips)
         return;

      lot     = NormalizeLot(lastLot * InpGridLotMult);
      comment = StringFormat("Grid100p #%d", posCount + 1);
   }

   bool ok = false;
   if(orderDir == 1)
      ok = g_trade.Buy(lot, _Symbol, ask, 0.0, 0.0, comment);
   else
      ok = g_trade.Sell(lot, _Symbol, bid, 0.0, 0.0, comment);

   if(ok)
   {
      g_lastEntryTime = TimeCurrent();
      PrintFormat("[AlwaysOnTrend] %s %s %.2f lots @ %.3f (Pos=%d/%d)",
                  comment, (orderDir == 1 ? "BUY" : "SELL"), lot,
                  (orderDir == 1 ? ask : bid), posCount + 1, InpMaxPositions);
   }
   else
   {
      PrintFormat("[AlwaysOnTrend] Order failed: retcode=%u (%s)",
                  g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
   }
}
//+------------------------------------------------------------------+
