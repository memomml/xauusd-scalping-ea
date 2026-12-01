//+------------------------------------------------------------------+
//|                                     AlwaysOnTrendScalperEA.mq5   |
//|     Always-On Trend + 100-Pt Grid + Cut Loss + Telegram Bridge   |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "3.10"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- Input Parameters
input group "=== Trend Detection ==="
input ENUM_TIMEFRAMES InpTrendTimeframe = PERIOD_M5; // Trend Timeframe (Works on Any Chart TF)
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

//--- Runtime Mutable Settings (Controllable via Telegram Bridge)
bool            g_eaEnabled       = true;
ENUM_TIMEFRAMES g_trendTf         = PERIOD_M5;
double          g_stepPips        = 100.0;
double          g_basketProfitUSD = 2.50;
double          g_cutLossPct      = 20.0;
bool            g_closeOnFlip     = true;
double          g_baseLot         = 0.01;

string   HUD_PREFIX  = "AOT_HUD_";
string   STATE_FILE  = "ea_state.txt";
string   CMD_FILE    = "ea_cmd.txt";
string   NOTIFY_FILE = "ea_notify.txt";

//+------------------------------------------------------------------+
//| Helper: Recreate EMA Handles When Timeframe Changes              |
//+------------------------------------------------------------------+
bool InitTrendIndicators(const ENUM_TIMEFRAMES tf)
{
   if(g_hEmaFast != INVALID_HANDLE) IndicatorRelease(g_hEmaFast);
   if(g_hEmaSlow != INVALID_HANDLE) IndicatorRelease(g_hEmaSlow);

   g_trendTf  = tf;
   g_hEmaFast = iMA(_Symbol, g_trendTf, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   g_hEmaSlow = iMA(_Symbol, g_trendTf, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   return (g_hEmaFast != INVALID_HANDLE && g_hEmaSlow != INVALID_HANDLE);
}

//+------------------------------------------------------------------+
//| Helper: Get 1 Pip Size in Price Units                            |
//+------------------------------------------------------------------+
double GetPipSize()
{
   int    digits = g_sym.Digits();
   double point  = g_sym.Point();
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
   outLastLot       = g_baseLot;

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
int CloseAllMagicPositions(const string reason)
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
   return closed;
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
//| Bridge: Append Notification Line for Telegram Bot                |
//+------------------------------------------------------------------+
void PushNotify(const string msg)
{
   int h = FileOpen(NOTIFY_FILE, FILE_WRITE | FILE_READ | FILE_TXT | FILE_ANSI);
   if(h != INVALID_HANDLE)
   {
      FileSeek(h, 0, SEEK_END);
      FileWriteString(h, msg + "\n");
      FileClose(h);
   }
}

//+------------------------------------------------------------------+
//| Bridge: Write Live EA State for Telegram Bot                     |
//+------------------------------------------------------------------+
void WriteStateFile()
{
   g_sym.RefreshRates();
   int trend = GetTrendDirection();
   string trendStr = (trend == 1) ? "BULLISH (BUY)" : ((trend == -1) ? "BEARISH (SELL)" : "NEUTRAL");

   int    posCount = 0, netDir = 0;
   double totalLots = 0.0, floatPnL = 0.0, lastOpen = 0.0, lastLot = g_baseLot;
   GetBasketStats(posCount, netDir, totalLots, floatPnL, lastOpen, lastLot);

   double balance     = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity      = AccountInfoDouble(ACCOUNT_EQUITY);
   double freeMargin  = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double cutLossUSD  = g_initialCapital * (g_cutLossPct / 100.0);
   double equityFloor = g_initialCapital - cutLossUSD;

   int h = FileOpen(STATE_FILE, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;

   string data = StringFormat(
      "symbol=%s\n"
      "ea_enabled=%s\n"
      "trend=%s\n"
      "trend_tf=%s\n"
      "bid=%.3f\n"
      "ask=%.3f\n"
      "spread=%d\n"
      "balance=%.2f\n"
      "equity=%.2f\n"
      "free_margin=%.2f\n"
      "pos_count=%d\n"
      "max_pos=%d\n"
      "total_lots=%.2f\n"
      "float_pnl=%.2f\n"
      "basket_tp=%.2f\n"
      "cut_loss_pct=%.0f\n"
      "cut_loss_usd=%.2f\n"
      "equity_floor=%.2f\n"
      "step_pips=%.0f\n"
      "close_on_flip=%s\n"
      "base_lot=%.2f\n",
      _Symbol,
      g_eaEnabled ? "RUNNING" : "PAUSED",
      trendStr,
      EnumToString(g_trendTf),
      g_sym.Bid(),
      g_sym.Ask(),
      g_sym.Spread(),
      balance,
      equity,
      freeMargin,
      posCount,
      InpMaxPositions,
      totalLots,
      floatPnL,
      g_basketProfitUSD,
      g_cutLossPct,
      cutLossUSD,
      equityFloor,
      g_stepPips,
      g_closeOnFlip ? "ON" : "OFF",
      g_baseLot);

   FileWriteString(h, data);
   FileClose(h);
}

//+------------------------------------------------------------------+
//| Bridge: Process Commands Written by Telegram Bot                 |
//+------------------------------------------------------------------+
void ProcessCommandFile()
{
   if(!FileIsExist(CMD_FILE)) return;

   int h = FileOpen(CMD_FILE, FILE_READ | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;

   string cmd = FileReadString(h);
   FileClose(h);
   FileDelete(CMD_FILE);

   StringTrimLeft(cmd);
   StringTrimRight(cmd);
   if(StringLen(cmd) == 0) return;

   if(cmd == "cb_on")           g_eaEnabled = true;
   else if(cmd == "cb_off")     g_eaEnabled = false;
   else if(cmd == "cb_closeall")
   {
      int closed = CloseAllMagicPositions("Telegram Close All");
      PushNotify(StringFormat("Closed %d positions via Telegram.", closed));
   }
   else if(cmd == "cb_tf_m1")   InitTrendIndicators(PERIOD_M1);
   else if(cmd == "cb_tf_m5")   InitTrendIndicators(PERIOD_M5);
   else if(cmd == "cb_tf_m15")  InitTrendIndicators(PERIOD_M15);
   else if(cmd == "cb_tp_1")    g_basketProfitUSD = 1.0;
   else if(cmd == "cb_tp_25")   g_basketProfitUSD = 2.5;
   else if(cmd == "cb_tp_5")    g_basketProfitUSD = 5.0;
   else if(cmd == "cb_st_50")   g_stepPips = 50.0;
   else if(cmd == "cb_st_100")  g_stepPips = 100.0;
   else if(cmd == "cb_st_200")  g_stepPips = 200.0;
   else if(cmd == "cb_cl_10")   g_cutLossPct = 10.0;
   else if(cmd == "cb_cl_20")   g_cutLossPct = 20.0;
   else if(cmd == "cb_cl_30")   g_cutLossPct = 30.0;
   else if(cmd == "cb_flip")    g_closeOnFlip = !g_closeOnFlip;
   else if(StringFind(cmd, "/tp ") == 0)
   {
      double v = StringToDouble(StringSubstr(cmd, 4));
      if(v > 0.0) g_basketProfitUSD = v;
   }
   else if(StringFind(cmd, "/cl ") == 0)
   {
      double v = StringToDouble(StringSubstr(cmd, 4));
      if(v >= 0.0) g_cutLossPct = v;
   }
   else if(StringFind(cmd, "/step ") == 0)
   {
      double v = StringToDouble(StringSubstr(cmd, 6));
      if(v > 0.0) g_stepPips = v;
   }
   else if(StringFind(cmd, "/lot ") == 0)
   {
      double v = StringToDouble(StringSubstr(cmd, 5));
      if(v > 0.0) g_baseLot = NormalizeLot(v);
   }

   WriteStateFile();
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

   string statusLine = "ALWAYS-ON TELEGRAM EA v3.1 [ON]";
   if(!algoOk)
      statusLine = "ALGO TRADING OFF! (PRESS CTRL+E)";
   else if(!g_eaEnabled)
      statusLine = "PAUSED VIA TELEGRAM";
   else if(TimeCurrent() < g_cutLossUntil)
      statusLine = StringFormat("CUT LOSS COOLDOWN (%ds)", (int)(g_cutLossUntil - TimeCurrent()));

   string lines[6];
   lines[0] = statusLine;
   lines[1] = StringFormat("TREND (%s): %s | STEP: %.0f pts",
                           EnumToString(g_trendTf), trendStr, g_stepPips);
   lines[2] = StringFormat("POS    : %d / %d | LOTS: %.2f", posCount, InpMaxPositions, totalLots);
   lines[3] = StringFormat("PNL    : $%.2f / Target +$%.2f", floatPnL, g_basketProfitUSD);
   lines[4] = (g_cutLossPct > 0.0)
              ? StringFormat("CUTLOSS: -$%.2f (%.0f%% of $%.0f) | Floor $%.2f",
                             cutLossUSD, g_cutLossPct, g_initialCapital, equityFloor)
              : "CUTLOSS: DISABLED";
   lines[5] = StringFormat("SPREAD : %d pts | EQUITY: $%.2f", spreadPts, AccountInfoDouble(ACCOUNT_EQUITY));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 400);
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
      if(i == 0)      c = (algoOk && g_eaEnabled && TimeCurrent() >= g_cutLossUntil) ? clrAqua : clrRed;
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

   g_eaEnabled       = true;
   g_stepPips        = InpStepPips;
   g_basketProfitUSD = InpBasketProfitUSD;
   g_cutLossPct      = InpCutLossPctOfCapital;
   g_closeOnFlip     = InpCloseOnTrendFlip;
   g_baseLot         = InpBaseLot;

   if(!InitTrendIndicators(InpTrendTimeframe))
   {
      Print("[AlwaysOnTrend] ERROR: Failed to create EMA handles.");
      return INIT_FAILED;
   }

   g_initialCapital = (InpCustomInitialCapital > 0.0)
                      ? InpCustomInitialCapital
                      : AccountInfoDouble(ACCOUNT_BALANCE);

   if(!MQLInfoInteger(MQL_TESTER))
   {
      EventSetTimer(1);
      WriteStateFile();
   }

   PrintFormat("[AlwaysOnTrend v3.1] Initialized on %s | TF=%s | InitCap=$%.2f",
               _Symbol, EnumToString(g_trendTf), g_initialCapital);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   if(g_hEmaFast != INVALID_HANDLE) IndicatorRelease(g_hEmaFast);
   if(g_hEmaSlow != INVALID_HANDLE) IndicatorRelease(g_hEmaSlow);
   ObjectsDeleteAll(0, HUD_PREFIX);
}

//+------------------------------------------------------------------+
//| Timer event: Sync State & Process Telegram Commands              |
//+------------------------------------------------------------------+
void OnTimer()
{
   ProcessCommandFile();
   WriteStateFile();
}

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!g_sym.RefreshRates()) return;

   int trend = GetTrendDirection();

   int    posCount = 0, netDir = 0;
   double totalLots = 0.0, floatPnL = 0.0, lastOpenPrice = 0.0, lastLot = g_baseLot;
   GetBasketStats(posCount, netDir, totalLots, floatPnL, lastOpenPrice, lastLot);

   double equity      = AccountInfoDouble(ACCOUNT_EQUITY);
   double cutLossUSD  = g_initialCapital * (g_cutLossPct / 100.0);
   double equityFloor = g_initialCapital - cutLossUSD;

   long spreadPts = g_sym.Spread();
   bool algoOk    = (bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) &&
                    (bool)MQLInfoInteger(MQL_TRADE_ALLOWED);

   UpdateHUD(trend, posCount, totalLots, floatPnL, spreadPts, algoOk, cutLossUSD, equityFloor);

   if(!algoOk || !g_eaEnabled) return;

   // 1. Capital-Based Cut Loss Check
   if(g_cutLossPct > 0.0 && posCount > 0 &&
      (equity <= equityFloor || floatPnL <= -cutLossUSD))
   {
      CloseAllMagicPositions(StringFormat("CUT LOSS (Equity $%.2f <= Floor $%.2f)", equity, equityFloor));
      PushNotify(StringFormat("CUT LOSS TRIGGERED! Equity: $%.2f | Floor: $%.2f", equity, equityFloor));
      g_initialCapital = (InpCustomInitialCapital > 0.0)
                         ? InpCustomInitialCapital
                         : AccountInfoDouble(ACCOUNT_BALANCE);
      g_cutLossUntil   = TimeCurrent() + InpCutLossCooldownSec;
      return;
   }

   // 2. Basket Take Profit: Close all when target profit reached
   if(posCount > 0 && floatPnL >= g_basketProfitUSD)
   {
      CloseAllMagicPositions(StringFormat("Basket TP $%.2f", floatPnL));
      PushNotify(StringFormat("BASKET TP CLOSED: +$%.2f", floatPnL));
      return;
   }

   // 3. Auto Close & Enter New Trend on Trend Reversal
   if(g_closeOnFlip && posCount > 0 && trend != 0 && trend != netDir)
   {
      CloseAllMagicPositions("Trend Flip");
      PushNotify(StringFormat("Trend Flipped -> %s", (trend == 1 ? "BULLISH" : "BEARISH")));
      g_lastEntryTime = 0;
      GetBasketStats(posCount, netDir, totalLots, floatPnL, lastOpenPrice, lastLot);
   }

   // 4. Entry & 100-Point Drawdown Grid Check
   if(TimeCurrent() < g_cutLossUntil) return;
   if(trend == 0) return;
   if(posCount >= InpMaxPositions) return;
   if(spreadPts > InpMaxSpreadPoints) return;
   if((TimeCurrent() - g_lastEntryTime) < InpCooldownSeconds) return;

   double pipSize = GetPipSize();
   double ask     = g_sym.Ask();
   double bid     = g_sym.Bid();

   int    orderDir = (posCount > 0) ? netDir : trend;
   double lot      = NormalizeLot(g_baseLot);
   string comment  = "AlwaysOnTrend";

   if(posCount > 0)
   {
      double curPrice = (orderDir == 1) ? ask : bid;
      double diffPips = (orderDir == 1) ? ((curPrice - lastOpenPrice) / pipSize)
                                        : ((lastOpenPrice - curPrice) / pipSize);

      if(diffPips > -g_stepPips)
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
