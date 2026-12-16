//+------------------------------------------------------------------+
//|                                        StopGridMartingaleEA.mq5  |
//|  Dual-Side STOP-Only Martingale Set + Unified Close-All Trailing |
//|           + Strict 3-Second Post-Close Delay Guard v5.0          |
//+------------------------------------------------------------------+
#property copyright "QuantSystems"
#property version   "5.00"
#property description "Dual-Side STOP-Only Martingale Set | Unified Profit-Lock Close-All | Strict 3s Delay Guard"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- Enums & Structs
enum ENUM_LOT_SCALE_MODE
{
   LOT_SCALE_MULTIPLY       = 0, // Martingale Multiply (0.01, 0.02, 0.04, 0.08...)
   LOT_SCALE_ADD            = 1  // Linear Add Step (0.01, 0.02, 0.03, 0.04...)
};

struct SBasketSideState
{
   int    posCount;
   int    pendingStopCount;
   double totalLots;
   double weightedAvgEntry;
   double floatingPnL;
   double profitPoints;
   bool   profitLocked;
   double lockedSLPrice;

   void Reset()
   {
      posCount          = 0;
      pendingStopCount  = 0;
      totalLots         = 0.0;
      weightedAvgEntry  = 0.0;
      floatingPnL       = 0.0;
      profitPoints      = 0.0;
      profitLocked      = false;
      lockedSLPrice     = 0.0;
   }
};

//--- Input Parameters
input group "=== Dual-Side STOP-Only Martingale Set ==="
input bool   InpLockChosenSide        = false;   // Cancel Opposite Side Immediately on 1st Fill (false = Keep Full Set)
input bool   InpEnableBuySide         = true;    // Enable BUY STOP Set (Above Price)
input bool   InpEnableSellSide        = true;    // Enable SELL STOP Set (Below Price)
input int    InpMaxOrdersPerSide      = 8;       // Orders per Side per Batch (e.g. 8 Buy Stop + 8 Sell Stop)
input bool   InpAutoExtendOnLastLevel = true;    // Auto-Extend More Levels When Underwater
input int    InpMaxTotalLevelsPerSide = 0;       // Hard Cap on Extended Levels per Side (0 = Unlimited)
input ENUM_LOT_SCALE_MODE InpLotScaleMode = LOT_SCALE_ADD; // Lot Progression (Add 0.01->0.02->0.03 or Multiply x2)
input double InpBaseLot               = 0.01;    // Level-1 Starting Lot Size
input double InpLotAddStep            = 0.01;    // Lot Increment per Level (Add Mode: 0.01->0.02->0.03...)
input double InpMartingaleMult        = 2.0;     // Martingale Lot Multiplier (Multiply Mode: 0.01->0.02->0.04...)
input double InpMaxLotSize            = 50.0;    // Maximum Lot Size Cap per Order
input int    InpFirstOrderOffsetPts   = 150;     // Level-1 Distance from Current Price (Points)
input int    InpGridStepPts           = 200;     // Step Distance Between Levels (Points)
input double InpGridStepMult          = 1.0;     // Step Expansion Multiplier (1.0 = Equal Step)
input int    InpRoundResetDelaySec    = 3;       // Cooldown Seconds After Round Clears Before Next Set
input bool   InpFollowOppositeStops   = true;    // Keep Unfilled Opposite Side Stops Close to Price While Running
input bool   InpAutoReAnchor          = false;   // Re-Center Unfilled Set Before Any Fill if Price Drifts
input int    InpReAnchorDistPts       = 500;     // Drift Distance to Re-Center Set (Points)
input int    InpMaxSpreadPoints       = 600;     // Max Allowed Spread (Points)

input group "=== Unified Profit Lock & Trailing Close-All (No SL / No CutLoss) ==="
input double InpTotalProfitTargetUSD  = 5.0;     // Net Profit Target for Whole Round ($)
input double InpTotalProfitBufferUSD  = 1.0;     // Extra Buffer Past Target Before Locking ($)
input double InpTotalProfitLockUSD    = 4.0;     // Initial Profit Lock Floor ($)
input double InpTotalTrailDropUSD     = 2.0;     // Trailing Pullback From Peak Profit to Close All ($)
input bool   InpCancelPendingOnLock   = false;   // Cancel Remaining Pendings Once Profit Locks (false = Keep Scaling)

input group "=== Execution & HUD ==="
input bool   InpManageAllSymbolOrders = false;   // Manage Manual Orders on Same Symbol Too
input ulong  InpMagicNumber           = 777999;  // EA Unique Magic Number
input ulong  InpSlippagePoints        = 30;      // Max Slippage (Points)
input bool   InpShowHUD               = true;    // Show On-Chart Status HUD

//--- Global Objects & Handles
CTrade        g_trade;
CPositionInfo g_pos;
COrderInfo    g_ord;
CSymbolInfo   g_sym;

datetime g_marketClosedUntil = 0;
datetime g_nextRoundTime     = 0;
ulong    g_nextRoundMs       = 0;

//--- Per-Side & Combined (B+S) Profit Lock / Round-by-Round Tracking
bool             g_roundActive       = false; // True once current round's set is placed
bool             g_roundHadFill      = false; // True once at least 1 order filled in this round
bool             g_clearingRound     = false; // True while atomically closing all positions & pendings
int              g_roundNumber       = 0;     // Current round counter
int              g_activeSide        = 0;     // 0 = Both sides, +1 = BUY locked, -1 = SELL locked
bool             g_buyProfitLocked   = false;
double           g_buyLockedSL       = 0.0;
bool             g_sellProfitLocked  = false;
double           g_sellLockedSL      = 0.0;
bool             g_totalProfitLocked = false; // Combined B+S net profit lock active
double           g_peakTotalPnL      = 0.0;   // Peak combined B+S floating profit ($)
double           g_lockedTotalPnL    = 0.0;   // Trailing combined B+S profit floor ($)
int              g_lastBuyPosCount   = 0;
int              g_lastSellPosCount  = 0;
int              g_lastTotalPosCount = 0;
int              g_buyPlacedLevels   = 0;     // Highest BUY level placed in current round
int              g_sellPlacedLevels  = 0;     // Highest SELL level placed in current round
double           g_buyFarthestPrice  = 0.0;   // Farthest BUY STOP price placed in current round
double           g_sellFarthestPrice = 0.0;   // Farthest SELL STOP price placed in current round
datetime         g_lastExtendTryTime = 0;     // Throttle extension retries if margin is tight
SBasketSideState g_buyState;
SBasketSideState g_sellState;

bool   g_eaEnabled = true;
double g_baseLot   = 0.01;
string HUD_PREFIX  = "SGM_HUD_";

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
//| Helper: Normalize Lot Size With Broker Limits & MaxLotSize Cap   |
//+------------------------------------------------------------------+
double NormalizeLotSize(double lots)
{
   double minLot  = g_sym.LotsMin();
   double maxLot  = MathMin(g_sym.LotsMax(), InpMaxLotSize);
   double lotStep = g_sym.LotsStep();
   if(lotStep <= 0.0) lotStep = 0.01;
   if(maxLot < minLot) maxLot = minLot;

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
//| Helper: Count Pending Orders of a Specific Type & Closest Price  |
//+------------------------------------------------------------------+
int CountPendingOrders(const ENUM_ORDER_TYPE orderType, double &outClosestPrice)
{
   double refPrice = (orderType == ORDER_TYPE_BUY_STOP) ? g_sym.Ask() : g_sym.Bid();
   int    count    = 0;
   double minDist  = DBL_MAX;
   outClosestPrice = 0.0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!g_ord.SelectByIndex(i)) continue;
      if(!IsManagedOrder())       continue;
      if(g_ord.OrderType() != orderType) continue;

      count++;
      double p = g_ord.PriceOpen();
      double d = MathAbs(p - refPrice);
      if(d < minDist)
      {
         minDist         = d;
         outClosestPrice = p;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Helper: Check Transient Retcodes for Reliable Retries            |
//+------------------------------------------------------------------+
bool IsTransientError(const uint retcode)
{
   return (retcode == TRADE_RETCODE_REQUOTE       ||
           retcode == TRADE_RETCODE_PRICE_CHANGED ||
           retcode == TRADE_RETCODE_PRICE_OFF     ||
           retcode == TRADE_RETCODE_TIMEOUT       ||
           retcode == TRADE_RETCODE_CONNECTION    ||
           retcode == TRADE_RETCODE_TOO_MANY_REQUESTS);
}

//+------------------------------------------------------------------+
//| Helper: Cancel Pending Orders by Type / Direction / All          |
//+------------------------------------------------------------------+
void CancelPendingByType(const ENUM_ORDER_TYPE orderType, const string reason)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!g_ord.SelectByIndex(i)) continue;
      if(!IsManagedOrder())       continue;
      if(g_ord.OrderType() != orderType) continue;

      ulong tkt = g_ord.Ticket();
      for(int attempt = 1; attempt <= 3; attempt++)
      {
         if(g_trade.OrderDelete(tkt))
            break;
         uint ret = g_trade.ResultRetcode();
         if(ret == TRADE_RETCODE_MARKET_CLOSED)
         {
            g_marketClosedUntil = TimeCurrent() + 60;
            return;
         }
         if(!IsTransientError(ret))
            break;
         Sleep(80 * attempt);
      }
   }
}

void CancelPendingByDirection(const int direction, const string reason)
{
   if(direction > 0)
      CancelPendingByType(ORDER_TYPE_BUY_STOP, reason);
   else if(direction < 0)
      CancelPendingByType(ORDER_TYPE_SELL_STOP, reason);
}

void CancelAllManagedPendings(const string reason)
{
   CancelPendingByDirection(1,  reason);
   CancelPendingByDirection(-1, reason);
}

//+------------------------------------------------------------------+
//| Helper: Close Positions by Direction or All                      |
//+------------------------------------------------------------------+
int ClosePositionsByDirection(const int direction, const string reason)
{
   ENUM_POSITION_TYPE targetType = (direction > 0) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   int closed = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(!IsManagedPosition())    continue;
      if(g_pos.PositionType() != targetType) continue;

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
         if(!IsTransientError(ret))
            break;
         Sleep(80 * attempt);
      }
   }
   if(closed > 0)
      PrintFormat("[StopGridMartingale] Closed %d %s positions (%s)",
                  closed, (direction > 0) ? "BUY" : "SELL", reason);
   return closed;
}

int CloseAllMagicPositions(const string reason)
{
   // 1. Delete ALL pending orders FIRST so none can trigger while closing open positions
   CancelAllManagedPendings(reason);
   // 2. Close ALL open BUY & SELL positions
   int closed = ClosePositionsByDirection(1, reason) + ClosePositionsByDirection(-1, reason);
   // 3. Final sweep in case any pending order remained
   CancelAllManagedPendings(reason);
   return closed;
}

//+------------------------------------------------------------------+
//| Helper: Compute Weighted Basket State for BUY (+1) or SELL (-1)  |
//+------------------------------------------------------------------+
void ComputeSideBasket(const int direction, SBasketSideState &outState)
{
   outState.Reset();
   double point = g_sym.Point();
   if(point <= 0.0) point = 0.01;

   ENUM_POSITION_TYPE targetType = (direction > 0) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   double weightedPriceSum = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!g_pos.SelectByIndex(i)) continue;
      if(!IsManagedPosition())    continue;
      if(g_pos.PositionType() != targetType) continue;

      double vol = g_pos.Volume();
      double op  = g_pos.PriceOpen();

      outState.posCount++;
      outState.totalLots   += vol;
      weightedPriceSum     += op * vol;
      outState.floatingPnL += g_pos.Profit() + g_pos.Swap() + g_pos.Commission();
   }

   if(outState.totalLots > 0.0)
   {
      outState.weightedAvgEntry = weightedPriceSum / outState.totalLots;
      double mktPrice = (direction > 0) ? g_sym.Bid() : g_sym.Ask();
      outState.profitPoints = (direction > 0)
                              ? ((mktPrice - outState.weightedAvgEntry) / point)
                              : ((outState.weightedAvgEntry - mktPrice) / point);
   }

   double dummyClosest = 0.0;
   if(direction > 0)
      outState.pendingStopCount = CountPendingOrders(ORDER_TYPE_BUY_STOP, dummyClosest);
   else
      outState.pendingStopCount = CountPendingOrders(ORDER_TYPE_SELL_STOP, dummyClosest);
}

//+------------------------------------------------------------------+
//| Helper: Place Validated Pending Stop Order (No SL, No TP)        |
//+------------------------------------------------------------------+
bool PlaceGridPending(const ENUM_ORDER_TYPE orderType,
                      double lots,
                      double &ioPrice,
                      double sl,
                      const string tag)
{
   lots = NormalizeLotSize(lots);
   if(lots <= 0.0) return false;

   double point       = g_sym.Point();
   int    digits      = g_sym.Digits();
   int    stopsPts    = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   int    freezePts   = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double minStopDist = (double)MathMax(stopsPts + 15, freezePts + 15) * point;

   bool isBuy = (orderType == ORDER_TYPE_BUY_STOP);
   if(orderType != ORDER_TYPE_BUY_STOP && orderType != ORDER_TYPE_SELL_STOP)
      return false;

   for(int attempt = 1; attempt <= 5; attempt++)
   {
      g_sym.RefreshRates();
      double bid   = g_sym.Bid();
      double ask   = g_sym.Ask();
      double price = ioPrice;

      // Always re-validate against the LATEST Bid/Ask so fast ticks never reject Level 1 (0.01)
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

      if(sl > 0.0)
      {
         if(isBuy && (price - sl) < minStopDist)       sl = price - minStopDist;
         else if(!isBuy && (sl - price) < minStopDist) sl = price + minStopDist;
         sl = NormalizeDouble(sl, digits);
      }

      // Margin safety check (cap at 85% of Free Margin)
      ENUM_ORDER_TYPE marginOrd = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      double marginReq  = 0.0;
      double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      if(OrderCalcMargin(marginOrd, _Symbol, lots, price, marginReq))
      {
         if(marginReq > freeMargin * 0.85)
            return false;
      }

      bool ok = false;
      if(isBuy)
         ok = g_trade.BuyStop(lots, price, _Symbol, sl, 0.0, ORDER_TIME_GTC, 0, tag);
      else
         ok = g_trade.SellStop(lots, price, _Symbol, sl, 0.0, ORDER_TIME_GTC, 0, tag);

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

      bool retryable = IsTransientError(ret) ||
                       ret == TRADE_RETCODE_INVALID_PRICE ||
                       ret == TRADE_RETCODE_INVALID_STOPS;
      if(!retryable)
      {
         PrintFormat("[StopGridMartingale] Pending %s failed (ret=%u: %s) @ %.*f lots=%.2f",
                     tag, ret, g_trade.ResultRetcodeDescription(), digits, price, lots);
         return false;
      }

      minStopDist += 10.0 * point;
      Sleep(80 * attempt);
   }
   return false;
}

//+------------------------------------------------------------------+
//| Engine: Maintain Multi-Level Martingale Ladder (Strict L1=0.01)  |
//+------------------------------------------------------------------+
void MaintainPendingLadder(const ENUM_ORDER_TYPE orderType,
                           const int sidePosCount,
                           const bool sideProfitLocked)
{
   if(sideProfitLocked || InpMaxOrdersPerSide <= 0)
      return;

   double point  = g_sym.Point();
   int    digits = g_sym.Digits();
   if(point <= 0.0) point = 0.01;

   double bid = g_sym.Bid();
   double ask = g_sym.Ask();
   if(bid <= 0.0 || ask <= 0.0) return;

   bool   isBuy    = (orderType == ORDER_TYPE_BUY_STOP);
   double mktPrice = isBuy ? ask : bid;

   double closestPrice  = 0.0;
   int    existingCount = CountPendingOrders(orderType, closestPrice);

   if(sidePosCount == 0 && existingCount > 0 && InpAutoReAnchor && InpReAnchorDistPts > 0)
   {
      double driftPts = MathAbs(mktPrice - closestPrice) / point;
      if(driftPts >= (double)InpReAnchorDistPts)
      {
         CancelPendingByType(orderType, "Auto Re-Anchor");
         existingCount = 0;
      }
   }

   if(sidePosCount > 0 || existingCount > 0)
      return;

   string typeTag = isBuy ? "BS" : "SS";

   int    stopsPts           = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   int    spreadPts          = (int)g_sym.Spread();
   double safeFirstOffsetPts = MathMax((double)InpFirstOrderOffsetPts, (double)(stopsPts + spreadPts + 25));
   double currentStepPts     = MathMax((double)InpGridStepPts, (double)(stopsPts + 25));
   double lastPlacedPrice    = 0.0;

   for(int level = 1; level <= InpMaxOrdersPerSide; level++)
   {
      g_sym.RefreshRates();
      bid = g_sym.Bid();
      ask = g_sym.Ask();

      double orderPrice = 0.0;
      if(level == 1)
      {
         orderPrice = isBuy ? (ask + safeFirstOffsetPts * point)
                            : (bid - safeFirstOffsetPts * point);
      }
      else
      {
         orderPrice = isBuy ? (lastPlacedPrice + currentStepPts * point)
                            : (lastPlacedPrice - currentStepPts * point);
         if(InpGridStepMult > 0.0)
            currentStepPts *= InpGridStepMult;
      }
      orderPrice = NormalizeDouble(orderPrice, digits);

      double rawLots = (InpLotScaleMode == LOT_SCALE_ADD)
                       ? (g_baseLot + InpLotAddStep * (double)(level - 1))
                       : (g_baseLot * MathPow(InpMartingaleMult, (double)(level - 1)));
      double levelLot = NormalizeLotSize(rawLots);
      if(levelLot <= 0.0) break;

      string tag = StringFormat("SGM_%s_L%d", typeTag, level);
      if(PlaceGridPending(orderType, levelLot, orderPrice, 0.0, tag))
      {
         lastPlacedPrice = orderPrice;
         if(isBuy)
         {
            g_buyPlacedLevels  = level;
            g_buyFarthestPrice = orderPrice;
         }
         else
         {
            g_sellPlacedLevels  = level;
            g_sellFarthestPrice = orderPrice;
         }
      }
      else
      {
         // Strict ordering: if Level 1 (0.01) or any level fails, stop so it never skips 0.01
         break;
      }
   }
}

//+------------------------------------------------------------------+
//| Engine: Auto-Extend Stop Ladder When Underwater                  |
//+------------------------------------------------------------------+
void ExtendPendingLadder(const ENUM_ORDER_TYPE orderType)
{
   if(!InpAutoExtendOnLastLevel || InpMaxOrdersPerSide <= 0)
      return;

   bool isBuy      = (orderType == ORDER_TYPE_BUY_STOP);
   int  startLevel = (isBuy ? g_buyPlacedLevels : g_sellPlacedLevels) + 1;
   if(startLevel <= 1) startLevel = InpMaxOrdersPerSide + 1;

   if(InpMaxTotalLevelsPerSide > 0 && startLevel > InpMaxTotalLevelsPerSide)
      return;

   double point  = g_sym.Point();
   int    digits = g_sym.Digits();
   if(point <= 0.0) point = 0.01;

   double bid = g_sym.Bid();
   double ask = g_sym.Ask();
   if(bid <= 0.0 || ask <= 0.0) return;

   int    stopsPts   = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   int    spreadPts  = (int)g_sym.Spread();
   double stepPts    = MathMax((double)InpGridStepPts, (double)(stopsPts + 20));
   double minDistPts = (double)(stopsPts + spreadPts + 20);

   double basePrice = 0.0;
   if(isBuy)
   {
      double minStart = ask + MathMax(minDistPts, stepPts * 0.5) * point;
      double prevNext = (g_buyFarthestPrice > 0.0) ? (g_buyFarthestPrice + stepPts * point) : minStart;
      basePrice       = MathMax(minStart, prevNext);
   }
   else
   {
      double maxStart = bid - MathMax(minDistPts, stepPts * 0.5) * point;
      double prevNext = (g_sellFarthestPrice > 0.0) ? (g_sellFarthestPrice - stepPts * point) : maxStart;
      basePrice       = MathMin(maxStart, prevNext);
   }

   string typeTag  = isBuy ? "BS" : "SS";
   int    endLevel = startLevel + InpMaxOrdersPerSide - 1;
   if(InpMaxTotalLevelsPerSide > 0 && endLevel > InpMaxTotalLevelsPerSide)
      endLevel = InpMaxTotalLevelsPerSide;

   int placed = 0;
   for(int level = startLevel; level <= endLevel; level++)
   {
      int idx = level - startLevel;
      double orderPrice = isBuy ? (basePrice + idx * stepPts * point)
                                : (basePrice - idx * stepPts * point);
      orderPrice = NormalizeDouble(orderPrice, digits);

      double rawLots = (InpLotScaleMode == LOT_SCALE_ADD)
                       ? (g_baseLot + InpLotAddStep * (double)(level - 1))
                       : (g_baseLot * MathPow(InpMartingaleMult, (double)(level - 1)));
      double levelLot = NormalizeLotSize(rawLots);
      if(levelLot <= 0.0) break;

      string tag = StringFormat("SGM_%s_L%d", typeTag, level);
      if(PlaceGridPending(orderType, levelLot, orderPrice, 0.0, tag))
      {
         placed++;
         if(isBuy)
         {
            g_buyPlacedLevels  = level;
            g_buyFarthestPrice = orderPrice;
         }
         else
         {
            g_sellPlacedLevels  = level;
            g_sellFarthestPrice = orderPrice;
         }
      }
      else
      {
         break;
      }
   }

   if(placed > 0)
      PrintFormat("[StopGridMartingale] Extended %s ladder: +%d levels (up to L%d)",
                  isBuy ? "BUY STOP" : "SELL STOP", placed,
                  isBuy ? g_buyPlacedLevels : g_sellPlacedLevels);
   else
      g_lastExtendTryTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Helper: Update On-Chart Cyber HUD                                |
//+------------------------------------------------------------------+
void UpdateHUD(const long spreadPts, const bool algoOk)
{
   if(!InpShowHUD || MQLInfoInteger(MQL_TESTER)) return;

   double totalFloat = g_buyState.floatingPnL + g_sellState.floatingPnL;
   color  pnlClr     = (totalFloat >= 0.0) ? clrLime : clrOrangeRed;

   string statusLine = StringFormat("STOP-SET MARTINGALE v5.0 [ROUND #%d]", g_roundNumber);
   if(!algoOk)
      statusLine = "ALGO TRADING OFF! (PRESS CTRL+E)";
   else if(!g_eaEnabled)
      statusLine = "PAUSED";
   else if(g_clearingRound)
      statusLine = StringFormat("CLEARING ROUND #%d...", g_roundNumber);
   else if(!g_roundActive && TimeCurrent() < g_nextRoundTime)
      statusLine = StringFormat("NEXT SET IN %ds...", (int)(g_nextRoundTime - TimeCurrent()));

   string bStat = (g_buyState.posCount  > 0) ? (g_totalProfitLocked ? "LOCK" : "RUN")
                  : ((InpLockChosenSide && g_activeSide == -1) ? "WAIT" : "ARMED");
   string sStat = (g_sellState.posCount > 0) ? (g_totalProfitLocked ? "LOCK" : "RUN")
                  : ((InpLockChosenSide && g_activeSide ==  1) ? "WAIT" : "ARMED");

   string lines[7];
   lines[0] = statusLine;
   lines[1] = StringFormat("BUY  : Pos:%d(%.2fL) BuyStop:%d | $%+.2f [%s]",
                           g_buyState.posCount, g_buyState.totalLots,
                           g_buyState.pendingStopCount,
                           g_buyState.floatingPnL, bStat);
   lines[2] = StringFormat("SELL : Pos:%d(%.2fL) SellStop:%d | $%+.2f [%s]",
                           g_sellState.posCount, g_sellState.totalLots,
                           g_sellState.pendingStopCount,
                           g_sellState.floatingPnL, sStat);
   lines[3] = StringFormat("GRID : Lot %.2f +%s (%d lvls) | Step:%d Off:%d",
                           g_baseLot,
                           (InpLotScaleMode == LOT_SCALE_ADD) ? DoubleToString(InpLotAddStep, 2) : ("x" + DoubleToString(InpMartingaleMult, 1)),
                           InpMaxOrdersPerSide, InpGridStepPts, InpFirstOrderOffsetPts);
   lines[4] = StringFormat("TARGET: $%.1f+$%.1f | Lock:$%.1f | Drop:$%.1f",
                           InpTotalProfitTargetUSD, InpTotalProfitBufferUSD,
                           InpTotalProfitLockUSD, InpTotalTrailDropUSD);
   lines[5] = g_totalProfitLocked
              ? StringFormat("LOCKED: Floor $%.2f | Peak $%.2f (CLOSE ALL ON DROP)", g_lockedTotalPnL, g_peakTotalPnL)
              : "MODE  : NO CUTLOSS | 3s STRICT DELAY GUARD";
   lines[6] = StringFormat("FLOAT: $%+.2f | SPREAD: %d | EQ: $%.2f",
                           totalFloat, spreadPts, AccountInfoDouble(ACCOUNT_EQUITY));

   if(ObjectFind(0, HUD_PREFIX + "BG") < 0)
   {
      ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 430);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 155);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BGCOLOR, C'16,20,28');
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_COLOR, clrAqua);
      ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   }

   for(int i = 0; i < 7; i++)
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
      else if(i == 1) c = g_buyProfitLocked  ? clrLime : clrDeepSkyBlue;
      else if(i == 2) c = g_sellProfitLocked ? clrLime : clrSalmon;
      else if(i == 5) c = clrGold;
      else if(i == 6) c = pnlClr;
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

   if(InpBaseLot <= 0.0 || InpMartingaleMult < 1.0 || InpMaxOrdersPerSide <= 0 ||
      InpFirstOrderOffsetPts <= 0 || InpGridStepPts <= 0)
   {
      Print("[StopGridMartingale v5.0] ERROR: Invalid Martingale Grid input parameters.");
      return INIT_PARAMETERS_INCORRECT;
   }

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_eaEnabled         = true;
   g_baseLot           = InpBaseLot;
   g_roundActive       = false;
   g_roundHadFill      = false;
   g_clearingRound     = false;
   g_nextRoundTime     = 0;
   g_nextRoundMs       = 0;
   g_roundNumber       = 0;
   g_activeSide        = 0;
   g_buyProfitLocked   = false;
   g_buyLockedSL       = 0.0;
   g_sellProfitLocked  = false;
   g_sellLockedSL      = 0.0;
   g_totalProfitLocked = false;
   g_peakTotalPnL      = 0.0;
   g_lockedTotalPnL    = 0.0;
   g_lastBuyPosCount   = 0;
   g_lastSellPosCount  = 0;
   g_lastTotalPosCount = 0;
   g_buyPlacedLevels   = 0;
   g_sellPlacedLevels  = 0;
   g_buyFarthestPrice  = 0.0;
   g_sellFarthestPrice = 0.0;
   g_lastExtendTryTime = 0;
   g_buyState.Reset();
   g_sellState.Reset();

   ComputeSideBasket(1,  g_buyState);
   ComputeSideBasket(-1, g_sellState);
   if((g_buyState.posCount + g_sellState.posCount + g_buyState.pendingStopCount + g_sellState.pendingStopCount) > 0)
   {
      g_roundActive       = true;
      g_roundNumber       = 1;
      g_roundHadFill      = ((g_buyState.posCount + g_sellState.posCount) > 0);
      g_lastBuyPosCount   = g_buyState.posCount;
      g_lastSellPosCount  = g_sellState.posCount;
      g_lastTotalPosCount = g_buyState.posCount + g_sellState.posCount;
   }

   PrintFormat("[StopGridMartingale v5.0] Initialized on %s | Magic=%I64u | Levels=%d | 3s Strict Delay",
               _Symbol, InpMagicNumber, InpMaxOrdersPerSide);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, HUD_PREFIX);
}

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!g_sym.RefreshRates()) return;

   // 1. Refresh Live BUY & SELL Basket States
   ComputeSideBasket(1,  g_buyState);
   ComputeSideBasket(-1, g_sellState);

   long spreadPts = g_sym.Spread();
   bool algoOk    = (bool)TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) &&
                    (bool)MQLInfoInteger(MQL_TRADE_ALLOWED);

   if(!algoOk || !g_eaEnabled || TimeCurrent() < g_marketClosedUntil)
   {
      UpdateHUD(spreadPts, algoOk);
      return;
   }

   // 2. Atomic Round Clearing State:
   //    Keep clearing until ZERO positions AND ZERO pending stops remain, then wait InpRoundResetDelaySec
   int totalPosCount     = g_buyState.posCount + g_sellState.posCount;
   int totalPendingCount = g_buyState.pendingStopCount + g_sellState.pendingStopCount;

   if(g_clearingRound)
   {
      if(totalPosCount > 0 || totalPendingCount > 0)
      {
         CloseAllMagicPositions(StringFormat("Round #%d atomic clear", g_roundNumber));
         ComputeSideBasket(1,  g_buyState);
         ComputeSideBasket(-1, g_sellState);
         totalPosCount     = g_buyState.posCount + g_sellState.posCount;
         totalPendingCount = g_buyState.pendingStopCount + g_sellState.pendingStopCount;
      }

      if(totalPosCount == 0 && totalPendingCount == 0)
      {
         int delaySec        = MathMax(1, InpRoundResetDelaySec);
         g_clearingRound     = false;
         g_roundActive       = false;
         g_roundHadFill      = false;
         g_activeSide        = 0;
         g_buyProfitLocked   = false; g_buyLockedSL  = 0.0; g_lastBuyPosCount   = 0;
         g_sellProfitLocked  = false; g_sellLockedSL = 0.0; g_lastSellPosCount  = 0;
         g_lastTotalPosCount = 0;
         g_buyPlacedLevels   = 0; g_sellPlacedLevels  = 0;
         g_buyFarthestPrice  = 0.0; g_sellFarthestPrice = 0.0;
         g_totalProfitLocked = false; g_peakTotalPnL = 0.0; g_lockedTotalPnL    = 0.0;
         g_nextRoundTime     = TimeCurrent() + delaySec;
         g_nextRoundMs       = GetTickCount64() + (ulong)delaySec * 1000;
         PrintFormat("[StopGridMartingale] Round #%d 100%% cleared. Waiting %ds before next set.",
                     g_roundNumber, delaySec);
      }
      UpdateHUD(spreadPts, algoOk);
      return;
   }

   // 2a. Strict Post-Close Delay Guard (3s default):
   //     Block ALL new orders during the delay AND sweep any late stray position/pending!
   bool inDelay = (!g_roundActive &&
                   (TimeCurrent() < g_nextRoundTime ||
                    (!MQLInfoInteger(MQL_TESTER) && GetTickCount64() < g_nextRoundMs)));
   if(inDelay)
   {
      if(totalPosCount > 0 || totalPendingCount > 0)
      {
         int delaySec = MathMax(1, InpRoundResetDelaySec);
         CloseAllMagicPositions("Stray order sweep during post-close delay");
         g_nextRoundTime = TimeCurrent() + delaySec;
         g_nextRoundMs   = GetTickCount64() + (ulong)delaySec * 1000;
      }
      UpdateHUD(spreadPts, algoOk);
      return;
   }

   if(totalPosCount > 0)
      g_roundHadFill = true;

   // Trigger atomic clearing whenever ANY position in this round closes
   bool anyOrderClosed = (g_roundActive && g_roundHadFill &&
                          (totalPosCount < g_lastTotalPosCount || totalPosCount == 0));

   if(anyOrderClosed)
   {
      g_clearingRound = true;
      CloseAllMagicPositions(StringFormat("Round #%d closed - clear ALL positions & ALL pending stops", g_roundNumber));
      ComputeSideBasket(1,  g_buyState);
      ComputeSideBasket(-1, g_sellState);
      totalPosCount     = g_buyState.posCount + g_sellState.posCount;
      totalPendingCount = g_buyState.pendingStopCount + g_sellState.pendingStopCount;

      if(totalPosCount == 0 && totalPendingCount == 0)
      {
         int delaySec        = MathMax(1, InpRoundResetDelaySec);
         g_clearingRound     = false;
         g_roundActive       = false;
         g_roundHadFill      = false;
         g_activeSide        = 0;
         g_buyProfitLocked   = false; g_buyLockedSL  = 0.0; g_lastBuyPosCount   = 0;
         g_sellProfitLocked  = false; g_sellLockedSL = 0.0; g_lastSellPosCount  = 0;
         g_lastTotalPosCount = 0;
         g_buyPlacedLevels   = 0; g_sellPlacedLevels  = 0;
         g_buyFarthestPrice  = 0.0; g_sellFarthestPrice = 0.0;
         g_totalProfitLocked = false; g_peakTotalPnL = 0.0; g_lockedTotalPnL    = 0.0;
         g_nextRoundTime     = TimeCurrent() + delaySec;
         g_nextRoundMs       = GetTickCount64() + (ulong)delaySec * 1000;
         PrintFormat("[StopGridMartingale] Round #%d 100%% cleared. Waiting %ds before next set.",
                     g_roundNumber, delaySec);
      }
      UpdateHUD(spreadPts, algoOk);
      return;
   }
   else if(g_roundActive && !g_roundHadFill && totalPosCount == 0 && totalPendingCount == 0)
   {
      int delaySec    = MathMax(1, InpRoundResetDelaySec);
      g_roundActive   = false;
      g_nextRoundTime = TimeCurrent() + delaySec;
      g_nextRoundMs   = GetTickCount64() + (ulong)delaySec * 1000;
      UpdateHUD(spreadPts, algoOk);
      return;
   }

   g_lastBuyPosCount   = g_buyState.posCount;
   g_lastSellPosCount  = g_sellState.posCount;
   g_lastTotalPosCount = totalPosCount;

   // 2b. Single-Side Selection Mode (only if InpLockChosenSide = true)
   if(InpLockChosenSide)
   {
      if(totalPosCount == 0)
         g_activeSide = 0;
      else if(g_activeSide == 0)
      {
         if(g_buyState.posCount > 0 && g_sellState.posCount == 0)
         {
            g_activeSide = 1;
            CancelPendingByDirection(-1, "BUY side chosen - cancel SELL set");
            ComputeSideBasket(-1, g_sellState);
         }
         else if(g_sellState.posCount > 0 && g_buyState.posCount == 0)
         {
            g_activeSide = -1;
            CancelPendingByDirection(1, "SELL side chosen - cancel BUY set");
            ComputeSideBasket(1, g_buyState);
         }
         else if(g_buyState.posCount > 0 && g_sellState.posCount > 0)
         {
            g_activeSide = (g_buyState.totalLots >= g_sellState.totalLots) ? 1 : -1;
         }
      }
      else if(g_activeSide == 1 && g_sellState.pendingStopCount > 0)
      {
         CancelPendingByDirection(-1, "Maintain BUY chosen side");
         ComputeSideBasket(-1, g_sellState);
      }
      else if(g_activeSide == -1 && g_buyState.pendingStopCount > 0)
      {
         CancelPendingByDirection(1, "Maintain SELL chosen side");
         ComputeSideBasket(1, g_buyState);
      }
   }
   else
   {
      g_activeSide = 0;
   }

   // 3. Unified Total-Round Profit Lock & Trailing Close-All (Applies to 1 Side OR Both B+S Together!)
   if(totalPosCount > 0)
   {
      double totalFloat = g_buyState.floatingPnL + g_sellState.floatingPnL;
      double triggerUSD = InpTotalProfitTargetUSD + InpTotalProfitBufferUSD;

      if(!g_totalProfitLocked && triggerUSD > 0.0 && totalFloat >= triggerUSD)
      {
         g_totalProfitLocked = true;
         g_peakTotalPnL      = totalFloat;
         g_lockedTotalPnL    = MathMax(0.01, MathMin(InpTotalProfitLockUSD, totalFloat - 0.01));
         if(InpCancelPendingOnLock)
            CancelAllManagedPendings("Total Round Profit Lock Activated");
         PrintFormat("[StopGridMartingale] ROUND #%d PROFIT LOCKED | Net=$%.2f | Floor=$%.2f",
                     g_roundNumber, totalFloat, g_lockedTotalPnL);
      }
      else if(g_totalProfitLocked)
      {
         if(totalFloat > g_peakTotalPnL)
         {
            g_peakTotalPnL = totalFloat;
            double newFloor = g_peakTotalPnL - InpTotalTrailDropUSD;
            if(newFloor > g_lockedTotalPnL)
               g_lockedTotalPnL = newFloor;
         }

         if(totalFloat <= g_lockedTotalPnL)
         {
            PrintFormat("[StopGridMartingale] ROUND #%d CLOSE ALL PROFIT | Net=$%.2f (Peak=$%.2f Floor=$%.2f)",
                        g_roundNumber, totalFloat, g_peakTotalPnL, g_lockedTotalPnL);
            g_clearingRound = true;
            CloseAllMagicPositions("Round Profit Trailing Close-All");
            ComputeSideBasket(1,  g_buyState);
            ComputeSideBasket(-1, g_sellState);
            if((g_buyState.posCount + g_sellState.posCount + g_buyState.pendingStopCount + g_sellState.pendingStopCount) == 0)
            {
               int delaySec        = MathMax(1, InpRoundResetDelaySec);
               g_clearingRound     = false;
               g_roundActive       = false;
               g_roundHadFill      = false;
               g_activeSide        = 0;
               g_buyProfitLocked   = false; g_buyLockedSL  = 0.0; g_lastBuyPosCount   = 0;
               g_sellProfitLocked  = false; g_sellLockedSL = 0.0; g_lastSellPosCount  = 0;
               g_lastTotalPosCount = 0;
               g_buyPlacedLevels   = 0; g_sellPlacedLevels  = 0;
               g_buyFarthestPrice  = 0.0; g_sellFarthestPrice = 0.0;
               g_totalProfitLocked = false; g_peakTotalPnL = 0.0; g_lockedTotalPnL    = 0.0;
               g_nextRoundTime     = TimeCurrent() + delaySec;
               g_nextRoundMs       = GetTickCount64() + (ulong)delaySec * 1000;
            }
            UpdateHUD(spreadPts, algoOk);
            return;
         }
      }
   }
   else
   {
      g_totalProfitLocked = false;
      g_peakTotalPnL      = 0.0;
      g_lockedTotalPnL    = 0.0;
   }

   // 4. Start a Fresh Round Set (BUY STOP Above + SELL STOP Below) ONLY After Cooldown & Full Clear
   if(spreadPts <= InpMaxSpreadPoints && TimeCurrent() >= g_nextRoundTime)
   {
      if(!g_roundActive && g_buyState.posCount == 0 && g_sellState.posCount == 0 &&
         g_buyState.pendingStopCount == 0 && g_sellState.pendingStopCount == 0)
      {
         if(InpEnableBuySide)
            MaintainPendingLadder(ORDER_TYPE_BUY_STOP, 0, false);
         if(InpEnableSellSide)
            MaintainPendingLadder(ORDER_TYPE_SELL_STOP, 0, false);

         ComputeSideBasket(1,  g_buyState);
         ComputeSideBasket(-1, g_sellState);

         if((g_buyState.pendingStopCount + g_sellState.pendingStopCount) > 0)
         {
            g_roundActive  = true;
            g_roundHadFill = false;
            g_roundNumber++;
            PrintFormat("[StopGridMartingale] Started ROUND #%d | BuyStop=%d | SellStop=%d",
                        g_roundNumber, g_buyState.pendingStopCount, g_sellState.pendingStopCount);
         }
      }
      else if(g_roundActive && !g_roundHadFill && InpAutoReAnchor && InpReAnchorDistPts > 0)
      {
         if(InpEnableBuySide)
            MaintainPendingLadder(ORDER_TYPE_BUY_STOP, g_buyState.posCount, g_buyProfitLocked);
         if(InpEnableSellSide)
            MaintainPendingLadder(ORDER_TYPE_SELL_STOP, g_sellState.posCount, g_sellProfitLocked);

         ComputeSideBasket(1,  g_buyState);
         ComputeSideBasket(-1, g_sellState);
      }
   }

   // 4b. Active Round Extension & Opposite Follow (ONLY extend past initial set when NOT in profit!)
   if(g_roundActive && g_roundHadFill && InpAutoExtendOnLastLevel)
   {
      double currentTotalFloat  = g_buyState.floatingPnL + g_sellState.floatingPnL;
      bool   needRecoveryExtend = (currentTotalFloat <= 0.0 && !g_totalProfitLocked);

      if(needRecoveryExtend && (TimeCurrent() - g_lastExtendTryTime) >= 2)
      {
         bool canExtendBuy  = InpEnableBuySide  && g_buyState.posCount > 0  && g_buyState.pendingStopCount <= 2 &&
                              (!InpLockChosenSide || g_activeSide == 0 || g_activeSide == 1);
         bool canExtendSell = InpEnableSellSide && g_sellState.posCount > 0 && g_sellState.pendingStopCount <= 2 &&
                              (!InpLockChosenSide || g_activeSide == 0 || g_activeSide == -1);

         if(canExtendBuy)
            ExtendPendingLadder(ORDER_TYPE_BUY_STOP);
         if(canExtendSell)
            ExtendPendingLadder(ORDER_TYPE_SELL_STOP);

         if(canExtendBuy || canExtendSell)
         {
            ComputeSideBasket(1,  g_buyState);
            ComputeSideBasket(-1, g_sellState);
         }
      }

      if(InpFollowOppositeStops && !InpLockChosenSide && !g_totalProfitLocked)
      {
         double point     = g_sym.Point();
         double followPts = MathMax((double)InpGridStepPts * 2.0, (double)InpFirstOrderOffsetPts * 2.0);
         if(point > 0.0)
         {
            if(InpEnableSellSide && g_buyState.posCount > 0 && g_sellState.posCount == 0)
            {
               double closestSell = 0.0;
               int sellPend = CountPendingOrders(ORDER_TYPE_SELL_STOP, closestSell);
               if(sellPend == 0 || (g_sym.Bid() - closestSell) / point >= followPts)
               {
                  if(sellPend > 0) CancelPendingByType(ORDER_TYPE_SELL_STOP, "Follow price - re-arm SELL stops");
                  g_sellPlacedLevels = 0; g_sellFarthestPrice = 0.0;
                  MaintainPendingLadder(ORDER_TYPE_SELL_STOP, 0, false);
                  ComputeSideBasket(-1, g_sellState);
               }
            }
            if(InpEnableBuySide && g_sellState.posCount > 0 && g_buyState.posCount == 0)
            {
               double closestBuy = 0.0;
               int buyPend = CountPendingOrders(ORDER_TYPE_BUY_STOP, closestBuy);
               if(buyPend == 0 || (closestBuy - g_sym.Ask()) / point >= followPts)
               {
                  if(buyPend > 0) CancelPendingByType(ORDER_TYPE_BUY_STOP, "Follow price - re-arm BUY stops");
                  g_buyPlacedLevels = 0; g_buyFarthestPrice = 0.0;
                  MaintainPendingLadder(ORDER_TYPE_BUY_STOP, 0, false);
                  ComputeSideBasket(1, g_buyState);
               }
            }
         }
      }
   }

   // 5. Render On-Chart Cyber HUD
   UpdateHUD(spreadPts, algoOk);
}
//+------------------------------------------------------------------+
