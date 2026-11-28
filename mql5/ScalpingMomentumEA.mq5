//+------------------------------------------------------------------+
//|                                          ScalpingMomentumEA.mq5  |
//|                                  Copyright 2026, Memo Fx (CDTI)  |
//|                                   https://github.com/memomml     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Memo Fx (@memomml)"
#property link      "https://github.com/memomml/quant-trade-engine"
#property version   "2.00"
#property strict

#include <Trade\Trade.mqh>

input group "=== Bollinger Session Scalper (M5) ==="
input int    InpBbPeriod       = 20;     // Bollinger Bands Period
input double InpBbDeviation    = 2.0;    // Bollinger Bands StdDev
input int    InpRsiPeriod      = 14;     // RSI Period
input double InpRsiLow         = 35.0;   // RSI Oversold (Buy)
input double InpRsiHigh        = 65.0;   // RSI Overbought (Sell)

input group "=== Session Filter (Server/UTC) ==="
input bool   InpUseSession     = true;   // Enable Session Filter
input int    InpSessionStart   = 12;     // Session Start Hour
input int    InpSessionEnd     = 19;     // Session End Hour

input group "=== Risk & Spread Filter ==="
input int    InpAtrPeriod      = 14;     // ATR Period
input double InpSlAtrMult      = 1.5;    // Stop Loss ATR Multiplier
input double InpRrTarget       = 1.6;    // Risk:Reward Target Multiplier
input double InpRiskPercent    = 1.0;    // Risk Per Trade (% of Equity)
input int    InpMaxSpreadPts   = 35;     // Max Allowed Spread (Points)
input ulong  InpMagicNumber    = 202612; // EA Magic Number

CTrade   trade;
int      hBands, hRsi, hAtr;
datetime lastBarTime = 0;

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   hBands = iBands(_Symbol, _Period, InpBbPeriod, 0, InpBbDeviation, PRICE_CLOSE);
   hRsi   = iRSI(_Symbol, _Period, InpRsiPeriod, PRICE_CLOSE);
   hAtr   = iATR(_Symbol, _Period, InpAtrPeriod);

   if(hBands == INVALID_HANDLE || hRsi == INVALID_HANDLE || hAtr == INVALID_HANDLE)
      return(INIT_FAILED);

   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   IndicatorRelease(hBands);
   IndicatorRelease(hRsi);
   IndicatorRelease(hAtr);
}

bool HasOpenPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
            PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
            return true;
      }
   }
   return false;
}

double CalculateLotSize(double slDistance)
{
   double equity    = AccountInfoDouble(ACCOUNT_EQUITY);
   double riskMoney = equity * (InpRiskPercent / 100.0);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double minLot    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(slDistance <= 0 || tickValue <= 0 || tickSize <= 0)
      return minLot;

   double lossPerLot = (slDistance / tickSize) * tickValue;
   if(lossPerLot <= 0)
      return minLot;

   double lots = MathFloor((riskMoney / lossPerLot) / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   return NormalizeDouble(lots, 2);
}

void OnTick()
{
   datetime currentBar = iTime(_Symbol, _Period, 0);
   if(currentBar == lastBarTime)
      return;
   lastBarTime = currentBar;

   if(SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpreadPts)
      return;

   if(InpUseSession)
   {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      if(dt.hour < InpSessionStart || dt.hour > InpSessionEnd)
         return;
   }

   if(HasOpenPosition())
      return;

   double upper[3], lower[3], rsiVal[3], atrVal[3];
   if(CopyBuffer(hBands, 1, 1, 2, upper) < 2) return;
   if(CopyBuffer(hBands, 2, 1, 2, lower) < 2) return;
   if(CopyBuffer(hRsi,   0, 1, 2, rsiVal) < 2) return;
   if(CopyBuffer(hAtr,   0, 1, 2, atrVal) < 2) return;

   double atrNow = atrVal[1];
   if(atrNow <= 0) return;

   double prevLow   = iLow(_Symbol, _Period, 2);
   double prevHigh  = iHigh(_Symbol, _Period, 2);
   double barOpen   = iOpen(_Symbol, _Period, 1);
   double barClose  = iClose(_Symbol, _Period, 1);
   int    digits    = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double slDist    = InpSlAtrMult * atrNow;
   double lots      = CalculateLotSize(slDist);

   // Long: previous bar swept Lower BB + RSI < 35 + bullish close
   if(prevLow <= lower[1] && rsiVal[1] < InpRsiLow && barClose > barOpen)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double sl  = NormalizeDouble(ask - slDist, digits);
      double tp  = NormalizeDouble(ask + slDist * InpRrTarget, digits);
      trade.Buy(lots, _Symbol, ask, sl, tp, "ScalpBB_Long");
   }
   // Short: previous bar swept Upper BB + RSI > 65 + bearish close
   else if(prevHigh >= upper[1] && rsiVal[1] > InpRsiHigh && barClose < barOpen)
   {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double sl  = NormalizeDouble(bid + slDist, digits);
      double tp  = NormalizeDouble(bid - slDist * InpRrTarget, digits);
      trade.Sell(lots, _Symbol, bid, sl, tp, "ScalpBB_Short");
   }
}
//+------------------------------------------------------------------+
