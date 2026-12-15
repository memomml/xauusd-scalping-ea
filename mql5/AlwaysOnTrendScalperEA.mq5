//+------------------------------------------------------------------+
//|                                     AlwaysOnTrendScalperEA.mq5   |
//|  Infinite Positive-Pyramiding ("Gồng Dương") + Tight Trailing SL |
//|          + Instant Direction Flip + Telegram Controller v6.0     |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "6.00"
#property description "Bi-Directional Stop-Order Positive Pyramiding | Tight Wave Trailing SL | Instant Reversal Catch"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\SymbolInfo.mqh>

struct SSideState
{
   int    posCount;
   int    pendingCount;
   double totalLots;
   double floatingPnL;
   double highestEntry;
   double lowestEntry;
   double highestPending;
   double lowestPending;
   double weightedAvgEntry;

   void Reset()
   {
      posCount         = 0;
      pendingCount     = 0;
      totalLots        = 0.0;
      floatingPnL      = 0.0;
      highestEntry     = 0.0;
      lowestEntry      = 0.0;
      highestPending   = 0.0;
      lowestPending    = 0.0;
      weightedAvgEntry = 0.0;
   }
};

//--- Input Parameters (All Distances in Price USD -> Works on BOTH 2-Digit & 3-Digit XAUUSD!)
input group "=== Positive Pyramiding Grid (Gồng Dương Vô Tận) ==="
input double InpFixedLot              = 0.05;    // Fixed Lot Size per Order (e.g. 0.05 for $500-$1k, 2.00 for $25k+)
input double InpFirstStopOffsetUSD    = 0.80;    // Nearest Stop Order Distance From Price When Flat ($ USD)
input double InpPyramidStepUSD        = 0.20;    // Spacing Between Stacked Pyramid Stop Orders ($ USD, Video = 0.20)
input int    InpPendingQueueCount     = 5;       // Number of Stacked Pending Stop Orders Kept Ahead of Price
input int    InpMaxOpenPositions      = 12;      // Max Concurrent Open Positions per Wave (Margin Safety Cap)
input double InpReCenterDriftUSD      = 1.20;    // Re-Center Unfilled Stops When Price Moves Away ($ USD)

input group "=== Tight Initial SL & Wave Trailing Stop ==="
input double InpInitialSL_USD         = 1.00;    // Tight Initial Stop Loss per Order ($ USD, Limits Whipsaw Loss)
input double InpTrailStartUSD         = 0.50;    // Profit Distance to Activate Trailing SL ($ USD)
input double InpTrailDistUSD          = 0.80;    // Tight Trailing SL Distance Behind Price ($ USD)
input double InpTrailStepUSD          = 0.10;    // Minimum Price Improvement Before Moving SL ($ USD)
input bool   InpSyncWaveTrailingSL    = true;    // Sync Tight Trailing SL Across Entire Winning Wave

input group "=== Instant Opposite Reversal Flip ==="
input bool   InpEnableFlipStops       = true;    // Keep Opposite Stop Ladder Trailing Behind Active Wave to Catch Reversals
input double InpFlipStopOffsetUSD     = 1.20;    // Distance of Opposite Flip Stop Ladder Behind Price ($ USD)

input group "=== Safety & Execution ==="
input int    InpMaxSpreadPoints       = 600;     // Max Allowed Spread (Points)
input double InpMaxMarginUsagePct     = 75.0;    // Stop Adding Pyramid Orders if Used Margin > % of Equity
input bool   InpManageAllSymbolOrders = false;   // Manage Manual Orders on Same Symbol Too
input ulong  InpMagicNumber           = 777888;  // EA Magic Number
input ulong  InpSlippagePoints        = 30;      // Max Slippage (Points)
input bool   InpShowHUD               = true;    // Show On-Chart Status HUD

//--- Global Objects
CTrade        g_trade;
CPositionInfo g_pos;
COrderInfo    g_ord;
CSymbolInfo   g_sym;

SSideState    g_buyState;
SSideState    g_sellState;

datetime      g_marketClosedUntil = 0;
int           g_waveCount         = 0;
bool          g_wasInTrade        = false;

//--- Runtime Mutable Settings (Controllable via Telegram Bridge)
bool          g_eaEnabled         = true;
double        g_fixedLot          = 0.05;

string        HUD_PREFIX          = "AOT_HUD_";
string        STATE_FILE          = "ea_state.txt";
string        CMD_FILE            = "ea_cmd.txt";
string        NOTIFY_FILE         = "ea_notify.txt";

//+------------------------------------------------------------------+
//| Helper: Ownership Checks                                         |
//+------------------------------------------------------------------+
bool IsManagedPosition()
{
   if(g_pos.Symbol() != _Symbol) return false;
   if(InpManageAllSymbolOrders)  return true;
   return (g_pos.Magic() == (long)InpMagicNumber);
}

bool IsManagedOrder()
{
   if(g_ord.Symbol() != _Symbol) return false;
   if(InpManageAllSymbolOrders)  return true;
   return (g_ord.Magic() == (long)InpMagicNumber);
}

//+------------------------------------------------------------------+
//| Helper: Transient Retcode Check                                  |
//+------------------------------------------------------------------+
bool IsTransientError(const uint retcode)
{
   return (retcode == TRADE_RETCODE_REQUOTE           ||
           retcode == TRADE_RETCODE_PRICE_CHANGED     ||
           retcode == TRADE_RETCODE_PRICE_OFF         ||
           retcode == TRADE_RETCODE_TIMEOUT           ||
           retcode == TRADE_RETCODE_CONNECTION        ||
           retcode == TRADE_RETCODE_TOO_MANY_REQUESTS);
}

//+------------------------------------------------------------------+
//| Helper: Normalize Lot Size                                       |
//+------------------------------------------------------------------+
double NormalizeLotSize(double lots)
{
   double minLot  = g_sym.LotsMin();
   double maxLot  = g_sym.LotsMax();
   double lotStep = g_sym.LotsStep();
   if(lotStep <= 0.0) lotStep = 0.01;

   lots = MathRound(lots / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));

   int volDigits = 2;
   if(lotStep >= 1.0)       volDigits = 0;
   else if(lotStep >= 0.1)  volDigits = 1;
   else if(lotStep >= 0.01) volDigits = 2;
   else                     volDigits = 3;

   return NormalizeDouble(lots, volDigits);
}

//+------------------------------------------------------------------+
//| Helper: Check Margin Capacity Before Adding Another Order        |
//+------------------------------------------------------------------+
bool HasMarginCapacity(const ENUM_ORDER_TYPE orderType, const double lots, const double price)
{
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   double usedMargin = AccountInfoDouble(ACCOUNT_MARGIN);
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(equity <= 0.0) return false;

   ENUM_ORDER_TYPE mType = (orderType == ORDER_TYPE_BUY_STOP || orderType == ORDER_TYPE_BUY)
                           ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double reqMargin = 0.0;
   if(!OrderCalcMargin(mType, _Symbol, lots, price, reqMargin))
      return false;

   if(reqMargin > freeMargin * 0.90)
      return false;
   if(((usedMargin + reqMargin) / equity) * 100.0 > InpMaxMarginUsagePct)
      return false;

   return true;
}

//+------------------------------------------------------------------+
//| Helper: Compute Live State for BUY (+1) or SELL (-1) Side        |
//+------------------------------------------------------------------+
void ComputeSideState(const int direction, SSideState &out)
{
   out.Reset();
   ENUM_POSITION_TYPE posType = (direction > 0) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   ENUM_ORDER_TYPE    ordType = (direction > 0) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;

   double weightedSum = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(!IsManagedPosition())    continue;
      if(g_pos.PositionType() != posType) continue;

      double vol = g_pos.Volume();
      double op  = g_pos.PriceOpen();

      out.posCount++;
      out.totalLots   += vol;
      out.floatingPnL += g_pos.Profit() + g_pos.Swap() + g_pos.Commission();
      weightedSum     += op * vol;

      if(out.highestEntry == 0.0 || op > out.highestEntry) out.highestEntry = op;
      if(out.lowestEntry  == 0.0 || op < out.lowestEntry)  out.lowestEntry  = op;
   }

   if(out.totalLots > 0.0)
      out.weightedAvgEntry = weightedSum / out.totalLots;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!g_ord.SelectByIndex(i)) continue;
      if(!IsManagedOrder())       continue;
      if(g_ord.OrderType() != ordType) continue;

      double p = g_ord.PriceOpen();
      out.pendingCount++;
      if(out.highestPending == 0.0 || p > out.highestPending) out.highestPending = p;
      if(out.lowestPending  == 0.0 || p < out.lowestPending)  out.lowestPending  = p;
   }
}

//+------------------------------------------------------------------+
//| Helper: Cancel Pending Stop Orders by Type                       |
//+------------------------------------------------------------------+
void CancelPendingByType(const ENUM_ORDER_TYPE orderType)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!g_ord.SelectByIndex(i)) continue;
      if(!IsManagedOrder())       continue;
      if(g_ord.OrderType() != orderType) continue;

      ulong tkt = g_ord.Ticket();
      for(int attempt = 1; attempt <= 3; attempt++)
      {
         if(g_trade.OrderDelete(tkt)) break;
         uint ret = g_trade.ResultRetcode();
         if(ret == TRADE_RETCODE_MARKET_CLOSED)
         {
            g_marketClosedUntil = TimeCurrent() + 60;
            return;
         }
         if(!IsTransientError(ret)) break;
         Sleep(50 * attempt);
      }
   }
}

void CancelAllManagedPendings()
{
   CancelPendingByType(ORDER_TYPE_BUY_STOP);
   CancelPendingByType(ORDER_TYPE_SELL_STOP);
}

//+------------------------------------------------------------------+
//| Helper: Close All Managed Positions & Pendings                   |
//+------------------------------------------------------------------+
int CloseAllMagicPositions(const string reason)
{
   CancelAllManagedPendings();
   int closed = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(!IsManagedPosition())    continue;

      ulong tkt = g_pos.Ticket();
      for(int attempt = 1; attempt <= 3; attempt++)
      {
         if(g_trade.PositionClose(tkt, InpSlippagePoints))
         {
            closed++;
            break;
         }
         uint ret = g_trade.ResultRetcode();
         if(ret == TRADE_RETCODE_MARKET_CLOSED)
         {
            g_marketClosedUntil = TimeCurrent() + 60;
            return closed;
         }
         if(!IsTransientError(ret)) break;
         Sleep(50 * attempt);
      }
   }
   CancelAllManagedPendings();
   if(closed > 0)
      PrintFormat("[PositivePyramid] Closed %d positions (%s)", closed, reason);
   return closed;
}

//+------------------------------------------------------------------+
//| Helper: Place Single Validated Stop Order (Fixed Lot + Tight SL) |
//+------------------------------------------------------------------+
bool PlacePyramidStop(const ENUM_ORDER_TYPE orderType, double &ioPrice, const string tag)
{
   double lots = NormalizeLotSize(g_fixedLot);
   if(lots <= 0.0) return false;

   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   int    freezePts   = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double minStopDist = (double)MathMax(stopsPts + 10, freezePts + 10) * point;
   bool   isBuy       = (orderType == ORDER_TYPE_BUY_STOP);

   for(int attempt = 1; attempt <= 3; attempt++)
   {
      g_sym.RefreshRates();
      double bid   = g_sym.Bid();
      double ask   = g_sym.Ask();
      double price = ioPrice;

      if(isBuy)
      {
         if(price < ask + minStopDist)
            price = ask + minStopDist;
      }
      else
      {
         if(price > bid - minStopDist)
            price = bid - minStopDist;
      }
      price = NormalizeDouble(price, digits);

      if(!HasMarginCapacity(orderType, lots, price))
         return false;

      // Tight initial SL to cap whipsaw losses cleanly (TP = 0 for infinite positive run)
      double sl = 0.0;
      if(InpInitialSL_USD > 0.0)
      {
         double slDist = MathMax(InpInitialSL_USD, minStopDist + 5.0 * point);
         sl = isBuy ? NormalizeDouble(price - slDist, digits)
                    : NormalizeDouble(price + slDist, digits);
      }

      bool ok = isBuy
                ? g_trade.BuyStop(lots, price, _Symbol, sl, 0.0, ORDER_TIME_GTC, 0, tag)
                : g_trade.SellStop(lots, price, _Symbol, sl, 0.0, ORDER_TIME_GTC, 0, tag);

      uint ret = g_trade.ResultRetcode();
      if(ok && (ret == TRADE_RETCODE_DONE || ret == TRADE_RETCODE_PLACED))
      {
         ioPrice = price;
         return true;
      }

      if(ret == TRADE_RETCODE_MARKET_CLOSED)
      {
         g_marketClosedUntil = TimeCurrent() + 60;
         return false;
      }
      if(!IsTransientError(ret) && ret != TRADE_RETCODE_INVALID_PRICE && ret != TRADE_RETCODE_INVALID_STOPS)
         return false;

      minStopDist += 10.0 * point;
      Sleep(50 * attempt);
   }
   return false;
}

//+------------------------------------------------------------------+
//| Engine 1: Maintain Stacked Pyramid Stops in Winning Direction    |
//+------------------------------------------------------------------+
void MaintainPyramidQueue(const int direction, const SSideState &state, const double firstOffsetUSD)
{
   if(InpPendingQueueCount <= 0) return;

   // Respect Max Open Positions cap
   int roomForNew = InpMaxOpenPositions - state.posCount;
   if(roomForNew <= 0)
   {
      if(state.pendingCount > 0)
         CancelPendingByType((direction > 0) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP);
      return;
   }

   int targetPendings = MathMin(InpPendingQueueCount, roomForNew);
   if(state.pendingCount >= targetPendings)
      return;

   ENUM_ORDER_TYPE orderType = (direction > 0) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)(stopsPts + 15) * point;
   double stepUSD     = MathMax(InpPyramidStepUSD, minStopDist);

   g_sym.RefreshRates();
   double ask = g_sym.Ask();
   double bid = g_sym.Bid();

   double nextPrice = 0.0;
   if(direction > 0)
   {
      double anchor = MathMax(ask + MathMax(firstOffsetUSD, minStopDist),
                              (state.highestPending > 0.0) ? (state.highestPending + stepUSD) : 0.0);
      if(state.highestEntry > 0.0 && anchor < state.highestEntry + stepUSD)
         anchor = state.highestEntry + stepUSD;
      nextPrice = NormalizeDouble(anchor, digits);
   }
   else
   {
      double minBelow = bid - MathMax(firstOffsetUSD, minStopDist);
      double anchor   = (state.lowestPending > 0.0) ? MathMin(minBelow, state.lowestPending - stepUSD) : minBelow;
      if(state.lowestEntry > 0.0 && anchor > state.lowestEntry - stepUSD)
         anchor = state.lowestEntry - stepUSD;
      nextPrice = NormalizeDouble(anchor, digits);
   }

   int toPlace = targetPendings - state.pendingCount;
   for(int k = 0; k < toPlace; k++)
   {
      double p = nextPrice;
      string tag = (direction > 0) ? "PYR_BUY" : "PYR_SELL";
      if(!PlacePyramidStop(orderType, p, tag))
         break;
      nextPrice = (direction > 0) ? NormalizeDouble(p + stepUSD, digits)
                                  : NormalizeDouble(p - stepUSD, digits);
   }
}

//+------------------------------------------------------------------+
//| Engine 2: Tight Trailing Stop Loss (Per-Order & Wave Sync)       |
//+------------------------------------------------------------------+
void ManageWaveTrailingSL(const int direction, const SSideState &state)
{
   if(state.posCount <= 0 || InpTrailDistUSD <= 0.0)
      return;

   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   int    freezePts   = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double minStopDist = (double)MathMax(stopsPts + 10, freezePts + 10) * point;
   double trailDist   = MathMax(InpTrailDistUSD, minStopDist + 5.0 * point);
   double trailStep   = MathMax(InpTrailStepUSD, point * 2.0);

   g_sym.RefreshRates();
   double bid = g_sym.Bid();
   double ask = g_sym.Ask();

   ENUM_POSITION_TYPE posType = (direction > 0) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

   // Check if the wave as a whole is in profit enough to sync trailing SL across all stacked orders
   bool waveInProfit = false;
   if(InpSyncWaveTrailingSL && state.weightedAvgEntry > 0.0)
   {
      double waveProfitDist = (direction > 0) ? (bid - state.weightedAvgEntry)
                                              : (state.weightedAvgEntry - ask);
      if(waveProfitDist >= InpTrailStartUSD)
         waveInProfit = true;
   }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(!IsManagedPosition())    continue;
      if(g_pos.PositionType() != posType) continue;

      ulong  tkt   = g_pos.Ticket();
      double op    = g_pos.PriceOpen();
      double curSL = g_pos.StopLoss();
      double curTP = g_pos.TakeProfit();

      double posProfitDist = (direction > 0) ? (bid - op) : (op - ask);
      if(!waveInProfit && posProfitDist < InpTrailStartUSD)
         continue;

      double candidateSL = (direction > 0) ? NormalizeDouble(bid - trailDist, digits)
                                           : NormalizeDouble(ask + trailDist, digits);

      // Protect against invalid stops
      if(direction > 0 && candidateSL > bid - minStopDist)
         candidateSL = NormalizeDouble(bid - minStopDist, digits);
      if(direction < 0 && candidateSL < ask + minStopDist)
         candidateSL = NormalizeDouble(ask + minStopDist, digits);

      bool shouldMove = false;
      if(direction > 0)
         shouldMove = (curSL == 0.0 || candidateSL >= curSL + trailStep);
      else
         shouldMove = (curSL == 0.0 || candidateSL <= curSL - trailStep);

      if(shouldMove)
         g_trade.PositionModify(tkt, candidateSL, curTP);
   }
}

//+------------------------------------------------------------------+
//| Bridge: Write Live State for Telegram Bot                        |
//+------------------------------------------------------------------+
void WriteStateFile()
{
   if(MQLInfoInteger(MQL_TESTER)) return;
   g_sym.RefreshRates();

   ComputeSideState(1,  g_buyState);
   ComputeSideState(-1, g_sellState);

   int    posCount   = g_buyState.posCount + g_sellState.posCount;
   double totalLots  = g_buyState.totalLots + g_sellState.totalLots;
   double floatPnL   = g_buyState.floatingPnL + g_sellState.floatingPnL;
   double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);

   int h = FileOpen(STATE_FILE, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;

   string data = StringFormat(
      "symbol=%s\n"
      "ea_enabled=%s\n"
      "round_num=%d\n"
      "bid=%.3f\n"
      "ask=%.3f\n"
      "spread=%d\n"
      "balance=%.2f\n"
      "equity=%.2f\n"
      "free_margin=%.2f\n"
      "buy_pos=%d\n"
      "buy_lots=%.2f\n"
      "buy_pnl=%.2f\n"
      "buy_stops=%d\n"
      "sell_pos=%d\n"
      "sell_lots=%.2f\n"
      "sell_pnl=%.2f\n"
      "sell_stops=%d\n"
      "pos_count=%d\n"
      "max_pos=%d\n"
      "total_lots=%.2f\n"
      "float_pnl=%.2f\n"
      "profit_locked=NO\n"
      "locked_floor=0.00\n"
      "peak_pnl=0.00\n"
      "basket_tp=0.00\n"
      "cut_loss_pct=0\n"
      "cut_loss_usd=0.00\n"
      "equity_floor=0.00\n"
      "step_pips=%.2f\n"
      "first_offset=%.2f\n"
      "base_lot=%.2f\n",
      _Symbol,
      g_eaEnabled ? "RUNNING" : "PAUSED",
      g_waveCount,
      g_sym.Bid(),
      g_sym.Ask(),
      g_sym.Spread(),
      balance,
      equity,
      freeMargin,
      g_buyState.posCount,
      g_buyState.totalLots,
      g_buyState.floatingPnL,
      g_buyState.pendingCount,
      g_sellState.posCount,
      g_sellState.totalLots,
      g_sellState.floatingPnL,
      g_sellState.pendingCount,
      posCount,
      InpMaxOpenPositions,
      totalLots,
      floatPnL,
      InpPyramidStepUSD,
      InpFirstStopOffsetUSD,
      g_fixedLot);

   FileWriteString(h, data);
   FileClose(h);
}

//+------------------------------------------------------------------+
//| Bridge: Process Telegram Bot Commands                            |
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
      CloseAllMagicPositions("Telegram Close All");
   else if(StringFind(cmd, "/lot ") == 0)
   {
      double v = StringToDouble(StringSubstr(cmd, 5));
      if(v > 0.0) g_fixedLot = v;
   }

   WriteStateFile();
}

//+------------------------------------------------------------------+
//| Helper: On-Chart Cyber HUD                                       |
//+------------------------------------------------------------------+
void UpdateHUD(const long spreadPts, const bool algoOk)
{
   if(!InpShowHUD || MQLInfoInteger(MQL_TESTER)) return;

   double totalFloat = g_buyState.floatingPnL + g_sellState.floatingPnL;
   color  pnlClr     = (totalFloat >= 0.0) ? clrLime : clrOrangeRed;

   string statusLine = StringFormat("POSITIVE PYRAMID V6.0 [WAVE #%d]", g_waveCount);
   if(!algoOk)          statusLine = "ALGO TRADING OFF! (PRESS CTRL+E)";
   else if(!g_eaEnabled) statusLine = "PAUSED VIA TELEGRAM";

   string lines[6];
   lines[0] = statusLine;
   lines[1] = StringFormat("BUY  : Pos:%d (%.2fL) Stops:%d | $%+.2f",
                           g_buyState.posCount, g_buyState.totalLots, g_buyState.pendingCount, g_buyState.floatingPnL);
   lines[2] = StringFormat("SELL : Pos:%d (%.2fL) Stops:%d | $%+.2f",
                           g_sellState.posCount, g_sellState.totalLots, g_sellState.pendingCount, g_sellState.floatingPnL);
   lines[3] = StringFormat("PYR  : Fixed %.2fL | Step:$%.2f | Offset:$%.2f | Max:%d",
                           g_fixedLot, InpPyramidStepUSD, InpFirstStopOffsetUSD, InpMaxOpenPositions);
   lines[4] = StringFormat("TRAIL: InitSL:$%.2f | Start:$%.2f | Trail:$%.2f | Flip:$%.2f",
                           InpInitialSL_USD, InpTrailStartUSD, InpTrailDistUSD, InpFlipStopOffsetUSD);
   lines[5] = StringFormat("FLOAT: $%+.2f | SPREAD:%d | EQ:$%.2f",
                           totalFloat, spreadPts, AccountInfoDouble(ACCOUNT_EQUITY));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 440);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 136);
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
      if(i == 0)      c = (algoOk && g_eaEnabled) ? clrAqua : clrRed;
      else if(i == 1) c = clrDeepSkyBlue;
      else if(i == 2) c = clrSalmon;
      else if(i == 5) c = pnlClr;
      ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   }
}

//+------------------------------------------------------------------+
//| Expert Initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!g_sym.Name(_Symbol)) return INIT_FAILED;
   g_sym.Refresh();

   if(InpFixedLot <= 0.0 || InpPyramidStepUSD <= 0.0 || InpPendingQueueCount <= 0)
   {
      Print("[PositivePyramid v6.0] ERROR: Invalid input parameters.");
      return INIT_PARAMETERS_INCORRECT;
   }

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_eaEnabled  = true;
   g_fixedLot   = InpFixedLot;
   g_waveCount  = 0;
   g_wasInTrade = false;
   g_buyState.Reset();
   g_sellState.Reset();

   if(!MQLInfoInteger(MQL_TESTER))
   {
      EventSetTimer(1);
      WriteStateFile();
   }

   PrintFormat("[PositivePyramid v6.0] Ready on %s | FixedLot=%.2f | Step=$%.2f | Trail=$%.2f",
               _Symbol, g_fixedLot, InpPyramidStepUSD, InpTrailDistUSD);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert Deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, HUD_PREFIX);
}

//+------------------------------------------------------------------+
//| Timer Event: Sync Telegram Bridge                                |
//+------------------------------------------------------------------+
void OnTimer()
{
   ProcessCommandFile();
   WriteStateFile();
}

//+------------------------------------------------------------------+
//| Expert Tick: Infinite Positive Pyramiding + Trailing + Flip      |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!g_sym.RefreshRates()) return;

   ComputeSideState(1,  g_buyState);
   ComputeSideState(-1, g_sellState);

   long spreadPts = g_sym.Spread();
   bool algoOk    = (bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) &&
                    (bool)MQLInfoInteger(MQL_TRADE_ALLOWED);

   if(!algoOk || !g_eaEnabled || TimeCurrent() < g_marketClosedUntil)
   {
      UpdateHUD(spreadPts, algoOk);
      return;
   }

   int totalPos = g_buyState.posCount + g_sellState.posCount;
   if(totalPos > 0 && !g_wasInTrade)
   {
      g_wasInTrade = true;
      g_waveCount++;
   }
   else if(totalPos == 0 && g_wasInTrade)
   {
      // Wave just finished via Trailing SL -> clean up stale pendings before re-arming around new price
      g_wasInTrade = false;
      CancelAllManagedPendings();
      ComputeSideState(1,  g_buyState);
      ComputeSideState(-1, g_sellState);
   }

   // 1. Always Manage Tight Trailing Stop Loss on Active Winning Waves
   if(g_buyState.posCount > 0)
      ManageWaveTrailingSL(1, g_buyState);
   if(g_sellState.posCount > 0)
      ManageWaveTrailingSL(-1, g_sellState);

   if(spreadPts > InpMaxSpreadPoints)
   {
      UpdateHUD(spreadPts, algoOk);
      return;
   }

   double ask = g_sym.Ask();
   double bid = g_sym.Bid();

   // 2. CASE A: FLAT (0 open positions) -> Bi-Directional Breakout Straddle (Buy Stops Above + Sell Stops Below)
   if(totalPos == 0)
   {
      // Re-center unfilled Buy Stops if price drifted down away from them
      if(g_buyState.pendingCount > 0 && (g_buyState.lowestPending - ask) > (InpFirstStopOffsetUSD + InpReCenterDriftUSD))
      {
         CancelPendingByType(ORDER_TYPE_BUY_STOP);
         ComputeSideState(1, g_buyState);
      }
      // Re-center unfilled Sell Stops if price drifted up away from them
      if(g_sellState.pendingCount > 0 && (bid - g_sellState.highestPending) > (InpFirstStopOffsetUSD + InpReCenterDriftUSD))
      {
         CancelPendingByType(ORDER_TYPE_SELL_STOP);
         ComputeSideState(-1, g_sellState);
      }

      MaintainPyramidQueue(1,  g_buyState,  InpFirstStopOffsetUSD);
      MaintainPyramidQueue(-1, g_sellState, InpFirstStopOffsetUSD);
   }
   // 3. CASE B: BUY WAVE ACTIVE -> Pyramid Infinite BUY STOPs Upward + Trail Opposite SELL STOPs Underneath to Catch Crash
   else if(g_buyState.posCount > 0 && g_sellState.posCount == 0)
   {
      MaintainPyramidQueue(1, g_buyState, InpPyramidStepUSD);

      if(InpEnableFlipStops)
      {
         // Keep opposite SELL STOP queue closely trailing below current Bid
         if(g_sellState.pendingCount > 0 && (bid - g_sellState.highestPending) > (InpFlipStopOffsetUSD + InpReCenterDriftUSD))
         {
            CancelPendingByType(ORDER_TYPE_SELL_STOP);
            ComputeSideState(-1, g_sellState);
         }
         MaintainPyramidQueue(-1, g_sellState, InpFlipStopOffsetUSD);
      }
      else if(g_sellState.pendingCount > 0)
      {
         CancelPendingByType(ORDER_TYPE_SELL_STOP);
      }
   }
   // 4. CASE C: SELL WAVE ACTIVE -> Pyramid Infinite SELL STOPs Downward + Trail Opposite BUY STOPs Above to Catch Bounce
   else if(g_sellState.posCount > 0 && g_buyState.posCount == 0)
   {
      MaintainPyramidQueue(-1, g_sellState, InpPyramidStepUSD);

      if(InpEnableFlipStops)
      {
         // Keep opposite BUY STOP queue closely trailing above current Ask
         if(g_buyState.pendingCount > 0 && (g_buyState.lowestPending - ask) > (InpFlipStopOffsetUSD + InpReCenterDriftUSD))
         {
            CancelPendingByType(ORDER_TYPE_BUY_STOP);
            ComputeSideState(1, g_buyState);
         }
         MaintainPyramidQueue(1, g_buyState, InpFlipStopOffsetUSD);
      }
      else if(g_buyState.pendingCount > 0)
      {
         CancelPendingByType(ORDER_TYPE_BUY_STOP);
      }
   }
   // 5. CASE D: Both sides briefly open during fast reversal -> pyramid whichever side is winning
   else
   {
      if(g_buyState.floatingPnL >= g_sellState.floatingPnL)
         MaintainPyramidQueue(1, g_buyState, InpPyramidStepUSD);
      else
         MaintainPyramidQueue(-1, g_sellState, InpPyramidStepUSD);
   }

   ComputeSideState(1,  g_buyState);
   ComputeSideState(-1, g_sellState);
   UpdateHUD(spreadPts, algoOk);
}
//+------------------------------------------------------------------+
