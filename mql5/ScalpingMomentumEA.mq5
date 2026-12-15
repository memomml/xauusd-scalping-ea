//+------------------------------------------------------------------+
//|                                          ScalpingMomentumEA.mq5  |
//|                    QuantSMC Institutional HFT Scalping Engine    |
//|                         Copyright 2026, Memo Fx (@memomml, CDTI) |
//|                            https://github.com/memomml            |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, Memo Fx (@memomml) - Quantitative Systems"
#property link        "https://github.com/memomml/quant-trade-engine"
#property version     "4.00"
#property description "Institutional M1/M5 Smart Money Concepts + Quantitative Microstructure Scalping Engine"
#property description "7-Class OOP Architecture | 3-Tier Partial Scaling | Fractional Kelly | On-Chart Quant HUD"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//+------------------------------------------------------------------+
//| MODULE 1: DATA STRUCTURES, ENUMS & INPUT PARAMETERS              |
//+------------------------------------------------------------------+

enum ENUM_MARKET_REGIME
{
   REGIME_TRENDING_BULL  = 0, // Bullish Directional Expansion
   REGIME_TRENDING_BEAR  = 1, // Bearish Directional Expansion
   REGIME_RANGING_CHOP   = 2, // Equilibrium / Mean-Reverting Chop
   REGIME_HIGH_VOL_SPIKE = 3, // Abnormal Volatility / News Shock
   REGIME_DEAD_MARKET    = 4  // Illiquid / Sub-Threshold Velocity
};

enum ENUM_SESSION_TYPE
{
   SESSION_ASIAN         = 0, // Tokyo / Asian Liquidity Pool
   SESSION_LONDON_OPEN   = 1, // London Killzone Expansion
   SESSION_NY_OPEN       = 2, // New York Killzone Expansion
   SESSION_OVERLAP       = 3, // London / New York Peak Overlap
   SESSION_OFF_HOURS     = 4  // Rollover / Off-Session Hours
};

enum ENUM_RISK_MODE
{
   RISK_FIXED_PERCENT    = 0, // Fixed Equity Percentage Risk
   RISK_FRACTIONAL_KELLY = 1  // Rolling Fractional Kelly Criterion
};

enum ENUM_SYSTEM_STATUS
{
   SYS_STATUS_ACTIVE     = 0, // Active & Scanning Microstructure
   SYS_STATUS_COOLDOWN   = 1, // Loss-Streak Cooldown Timer Active
   SYS_STATUS_PAUSED_DAY = 2, // Daily Circuit Breaker / Trade Cap Reached
   SYS_STATUS_HALTED_DD  = 3  // Max Total Drawdown Breached (Halted)
};

struct SSwingPoint
{
   double   price;
   datetime time;
   int      barIndex;
   bool     isHigh;
   bool     isSwept;

   void Reset()
   {
      price    = 0.0;
      time     = 0;
      barIndex = -1;
      isHigh   = false;
      isSwept  = false;
   }
};

struct SFairValueGap
{
   double   top;
   double   bottom;
   double   midPoint;
   datetime createdTime;
   bool     isBullish;
   bool     isMitigated;
   double   sizePoints;

   void Reset()
   {
      top         = 0.0;
      bottom      = 0.0;
      midPoint    = 0.0;
      createdTime = 0;
      isBullish   = false;
      isMitigated = false;
      sizePoints  = 0.0;
   }
};

struct SOrderBlock
{
   double   high;
   double   low;
   double   open;
   double   close;
   datetime createdTime;
   bool     isBullish;
   bool     isTested;
   double   volumeStrength;

   void Reset()
   {
      high           = 0.0;
      low            = 0.0;
      open           = 0.0;
      close          = 0.0;
      createdTime    = 0;
      isBullish      = false;
      isTested       = false;
      volumeStrength = 0.0;
   }
};

struct STradeSignal
{
   int    direction;        // +1 = Long, -1 = Short, 0 = Flat
   double entryPrice;
   double stopLoss;
   double tp1Price;
   double tp2Price;
   double tp3Price;
   int    confluenceScore;  // 0..100 composite institutional score
   string setupReason;
   bool   htfBiasAligned;
   bool   liquiditySwept;
   bool   fvgOrObAligned;
   bool   discountPremiumOk;
   bool   mssConfirmed;

   void Reset()
   {
      direction         = 0;
      entryPrice        = 0.0;
      stopLoss          = 0.0;
      tp1Price          = 0.0;
      tp2Price          = 0.0;
      tp3Price          = 0.0;
      confluenceScore   = 0;
      setupReason       = "NONE";
      htfBiasAligned    = false;
      liquiditySwept    = false;
      fvgOrObAligned    = false;
      discountPremiumOk = false;
      mssConfirmed      = false;
   }
};

struct SPositionTracker
{
   ulong    ticket;
   int      direction;
   double   entryPrice;
   double   initialSL;
   double   initialRiskDist;
   double   initialVolume;
   double   tp1Price;
   double   tp2Price;
   double   tp3Price;
   int      confluenceScore;
   bool     tp1Hit;
   bool     tp2Hit;
   bool     stagnationApplied;
   datetime openTime;
   int      openBarCount;
   ENUM_MARKET_REGIME entryRegime;

   void Reset()
   {
      ticket            = 0;
      direction         = 0;
      entryPrice        = 0.0;
      initialSL         = 0.0;
      initialRiskDist   = 0.0;
      initialVolume     = 0.0;
      tp1Price          = 0.0;
      tp2Price          = 0.0;
      tp3Price          = 0.0;
      confluenceScore   = 0;
      tp1Hit            = false;
      tp2Hit            = false;
      stagnationApplied = false;
      openTime          = 0;
      openBarCount      = 0;
      entryRegime       = REGIME_RANGING_CHOP;
   }
};

struct SPerformanceMetrics
{
   int      totalTrades;
   int      winCount;
   int      lossCount;
   double   grossProfit;
   double   grossLoss;
   double   cumulativeRR;
   int      currentLossStreak;
   int      dailyTradesCount;
   int      lastResetDayOfYear;
   double   peakEquity;
   double   dailyStartEquity;
   double   maxDrawdownReached;
   datetime lastLossTime;

   void Reset(double initialEquity)
   {
      totalTrades        = 0;
      winCount           = 0;
      lossCount          = 0;
      grossProfit        = 0.0;
      grossLoss          = 0.0;
      cumulativeRR       = 0.0;
      currentLossStreak  = 0;
      dailyTradesCount   = 0;
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      lastResetDayOfYear = dt.day_of_year;
      peakEquity         = initialEquity;
      dailyStartEquity   = initialEquity;
      maxDrawdownReached = 0.0;
      lastLossTime       = 0;
   }
};

//--- Group A: System & Microstructure Execution
input group "=== Group A: System & Microstructure Execution ==="
input ulong  MagicNumber              = 888999;            // EA Unique Magic Number
input string TradeComment             = "QuantSMC_Scalper";// Order Execution Tag
input ulong  MaxSlippagePoints        = 100;               // Maximum Allowed Slippage (Points, 3-digit XAUUSD)
input int    MaxSpreadPoints          = 120;               // Hard Spread Ceiling (Points, XAUUSD-ready)
input double MaxSpreadToATR_Ratio     = 0.80;              // Max Spread / Execution ATR Ratio
input bool   UseTickVelocityFilter    = true;              // Enable Tick Arrival Velocity Filter
input double MinTicksPerSecond        = 1.5;               // Minimum Ticks/Sec for Active Liquidity

//--- Group B: Multi-Timeframe Structure
input group "=== Group B: Multi-Timeframe Structure ==="
input ENUM_TIMEFRAMES Macro_TF        = PERIOD_H1;         // Macro Directional Bias Timeframe
input ENUM_TIMEFRAMES Structure_TF    = PERIOD_M15;        // Intermediate Structure Timeframe
input ENUM_TIMEFRAMES Execution_TF    = PERIOD_M5;         // Precision Execution Timeframe (M5 for XAUUSD)
input int    EMA_Macro                = 200;               // Macro Institutional Trend EMA
input int    EMA_Fast                 = 21;                // Fast Dynamic Structure EMA
input int    EMA_Slow                 = 55;                // Slow Dynamic Structure EMA
input int    ADX_Period               = 14;                // ADX Directional Strength Period
input double ADX_TrendThreshold       = 22.0;              // Minimum ADX for Trend Classification

//--- Group C: Institutional Price Action (SMC/ICT)
input group "=== Group C: Institutional Price Action (SMC/ICT) ==="
input int    SwingLookback            = 15;                // Swing Fractal Pivot Lookback Bars
input double MinSwingDistanceATR      = 0.8;               // Minimum Swing Separation (ATR Mult)
input double FVG_MinSizeATR           = 0.3;               // Minimum 3-Bar FVG Imbalance (ATR Mult)
input int    FVG_MaxAgeBars           = 25;                // Maximum Unmitigated FVG Age (Bars)
input double OB_VolumeMultiplier      = 1.4;               // Order Block Displacement Volume Mult
input bool   RequireLiquiditySweep    = false;             // Require Stop-Hunt Liquidity Sweep (Hard Gate)
input bool   RequireMSS               = false;             // Require Market Structure Shift (Hard Gate)

//--- Group D: Quantitative Momentum & Confluence
input group "=== Group D: Quantitative Momentum & Confluence ==="
input int    RSI_Period               = 14;                // Quantitative RSI Period
input double RSI_BullZoneMin          = 42.0;              // Bullish Momentum Floor
input double RSI_BullZoneMax          = 62.0;              // Bullish Momentum Ceiling
input double RSI_BearZoneMin          = 38.0;              // Bearish Momentum Floor
input double RSI_BearZoneMax          = 58.0;              // Bearish Momentum Ceiling
input int    MinConfluenceScore       = 50;                // Minimum Composite Score (0-100)

//--- Group E: Precision SL & 3-Tier Take Profit
input group "=== Group E: Precision SL & 3-Tier Take Profit ==="
input double SL_BufferATR             = 0.50;              // Structural Stop Loss ATR Padding
input int    MinSL_Points             = 1500;              // Minimum Stop Loss Distance (Points: 1500=$1.50 on 3-digit XAUUSD)
input int    MaxSL_Points             = 6000;              // Maximum Stop Loss Distance (Points: 6000=$6.00 on 3-digit XAUUSD)
input double TP1_RR                   = 1.2;               // Tier-1 Partial Take Profit (R-Mult)
input double TP1_ClosePct             = 40.0;              // Tier-1 Volume Close Percentage (%)
input double TP2_RR                   = 2.5;               // Tier-2 Partial Take Profit (R-Mult)
input double TP2_ClosePct             = 40.0;              // Tier-2 Volume Close Percentage (%)
input double TP3_RR                   = 4.0;               // Tier-3 Final Runner Target (R-Mult)
input double TrailActivationRR        = 1.8;               // Runner ATR Chandelier Activation (R)
input double TrailStepATR             = 1.0;               // Runner Chandelier Trail Distance (ATR)
input int    MaxTradeDurationBars     = 35;                // Time-Based Stagnation Limit (Bars)

//--- Group F: Institutional Risk & Drawdown Circuit Breakers
input group "=== Group F: Institutional Risk & Drawdown Circuit Breakers ==="
input ENUM_RISK_MODE RiskMode         = RISK_FRACTIONAL_KELLY; // Position Sizing Engine Mode
input double BaseRiskPercent          = 1.0;               // Base Risk Per Trade (% of Equity)
input double MaxRiskPercent           = 2.0;               // Hard Risk Ceiling (% of Equity)
input double KellyFraction            = 0.25;              // Fractional Kelly Multiplier (Quarter-Kelly)
input double MaxDailyLossPercent      = 4.0;               // Daily Loss Circuit Breaker (%)
input double MaxTotalDrawdownPercent  = 20.0;              // High-Water Mark Total DD Hard Stop (%)
input int    MaxDailyTrades           = 10;                // Maximum Executed Setups Per Day
input int    MaxConsecutiveLosses     = 2;                 // Consecutive Losses Before Cooldown
input int    CooldownMinutesAfterLoss = 30;                // Cooldown Duration After Streak (Mins)

//--- Group G: Killzone Sessions & News Guard
input group "=== Group G: Killzone Sessions & News Guard ==="
input bool   TradeLondonKillzone      = false;             // Enable London Open Killzone (Both false = 24h)
input int    LondonStartHour          = 8;                 // London Killzone Start Hour (Server/UTC)
input int    LondonEndHour            = 11;                // London Killzone End Hour (Server/UTC)
input bool   TradeNYKillzone          = false;             // Enable New York Open Killzone (Both false = 24h)
input int    NYStartHour              = 13;                // NY Killzone Start Hour (Server/UTC)
input int    NYEndHour                = 16;                // NY Killzone End Hour (Server/UTC)
input double VolatilitySpikeATR_Mult  = 3.0;               // Abnormal News Candle Filter (ATR Mult)
input int    FridayCloseHour          = 21;                // Friday Weekend Flatten & Cutoff Hour

//+------------------------------------------------------------------+
//| Helper Enum Formatters                                           |
//+------------------------------------------------------------------+
string RegimeToString(const ENUM_MARKET_REGIME regime)
{
   switch(regime)
   {
      case REGIME_TRENDING_BULL:  return "TRENDING BULL";
      case REGIME_TRENDING_BEAR:  return "TRENDING BEAR";
      case REGIME_RANGING_CHOP:   return "RANGING CHOP";
      case REGIME_HIGH_VOL_SPIKE: return "HIGH VOL SPIKE";
      case REGIME_DEAD_MARKET:    return "DEAD / ILLIQUID";
      default:                    return "UNKNOWN";
   }
}

string SessionToString(const ENUM_SESSION_TYPE sess)
{
   switch(sess)
   {
      case SESSION_ASIAN:       return "ASIAN SESSION";
      case SESSION_LONDON_OPEN: return "LONDON KILLZONE";
      case SESSION_NY_OPEN:     return "NY KILLZONE";
      case SESSION_OVERLAP:     return "LON/NY OVERLAP";
      case SESSION_OFF_HOURS:   return "OFF HOURS";
      default:                  return "UNKNOWN";
   }
}

string StatusToString(const ENUM_SYSTEM_STATUS st)
{
   switch(st)
   {
      case SYS_STATUS_ACTIVE:     return "ACTIVE [SCANNING]";
      case SYS_STATUS_COOLDOWN:   return "COOLDOWN [LOSS GUARD]";
      case SYS_STATUS_PAUSED_DAY: return "PAUSED [DAILY CAP]";
      case SYS_STATUS_HALTED_DD:  return "HALTED [MAX DD BREACH]";
      default:                    return "UNKNOWN";
   }
}

//+------------------------------------------------------------------+
//| CLASS 1: CMarketRegimeEngine                                     |
//| Multi-timeframe EMA slope, ADX directional strength, ATR         |
//| 100-bar percentile rank, Killzone session, and tick ring buffer  |
//+------------------------------------------------------------------+
class CMarketRegimeEngine
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_macroTF;
   ENUM_TIMEFRAMES   m_structTF;
   ENUM_TIMEFRAMES   m_execTF;

   int               m_hMacroEma200;
   int               m_hMacroEmaFast;
   int               m_hMacroEmaSlow;
   int               m_hStructEmaFast;
   int               m_hStructEmaSlow;
   int               m_hStructAdx;
   int               m_hExecAtr;

   ulong             m_tickRingMs[256];
   int               m_tickHead;
   int               m_tickCount;
   double            m_currentTicksPerSec;

   ENUM_MARKET_REGIME m_currentRegime;
   ENUM_SESSION_TYPE  m_currentSession;
   double             m_atrPercentile;
   int                m_htfBias; // +1 Bullish, -1 Bearish, 0 Neutral

public:
   CMarketRegimeEngine()
   {
      m_symbol             = _Symbol;
      m_macroTF            = PERIOD_H1;
      m_structTF           = PERIOD_M15;
      m_execTF             = PERIOD_M1;
      m_hMacroEma200       = INVALID_HANDLE;
      m_hMacroEmaFast      = INVALID_HANDLE;
      m_hMacroEmaSlow      = INVALID_HANDLE;
      m_hStructEmaFast     = INVALID_HANDLE;
      m_hStructEmaSlow     = INVALID_HANDLE;
      m_hStructAdx         = INVALID_HANDLE;
      m_hExecAtr           = INVALID_HANDLE;
      m_tickHead           = 0;
      m_tickCount          = 0;
      m_currentTicksPerSec = 0.0;
      m_currentRegime      = REGIME_RANGING_CHOP;
      m_currentSession     = SESSION_OFF_HOURS;
      m_atrPercentile      = 50.0;
      m_htfBias            = 0;
      ArrayInitialize(m_tickRingMs, 0);
   }

   ~CMarketRegimeEngine()
   {
      ReleaseHandles();
   }

   bool Init(const string symbol,
             const ENUM_TIMEFRAMES macroTF,
             const ENUM_TIMEFRAMES structTF,
             const ENUM_TIMEFRAMES execTF,
             const int emaMacro,
             const int emaFast,
             const int emaSlow,
             const int adxPeriod)
   {
      m_symbol   = symbol;
      m_macroTF  = macroTF;
      m_structTF = structTF;
      m_execTF   = execTF;

      m_hMacroEma200   = iMA(m_symbol, m_macroTF,  emaMacro, 0, MODE_EMA, PRICE_CLOSE);
      m_hMacroEmaFast  = iMA(m_symbol, m_macroTF,  emaFast,  0, MODE_EMA, PRICE_CLOSE);
      m_hMacroEmaSlow  = iMA(m_symbol, m_macroTF,  emaSlow,  0, MODE_EMA, PRICE_CLOSE);
      m_hStructEmaFast = iMA(m_symbol, m_structTF, emaFast,  0, MODE_EMA, PRICE_CLOSE);
      m_hStructEmaSlow = iMA(m_symbol, m_structTF, emaSlow,  0, MODE_EMA, PRICE_CLOSE);
      m_hStructAdx     = iADX(m_symbol, m_structTF, adxPeriod);
      m_hExecAtr       = iATR(m_symbol, m_execTF, 14);

      if(m_hMacroEma200 == INVALID_HANDLE || m_hMacroEmaFast == INVALID_HANDLE ||
         m_hMacroEmaSlow == INVALID_HANDLE || m_hStructEmaFast == INVALID_HANDLE ||
         m_hStructEmaSlow == INVALID_HANDLE || m_hStructAdx == INVALID_HANDLE ||
         m_hExecAtr == INVALID_HANDLE)
      {
         Print("[CMarketRegimeEngine] ERROR: Failed to initialize MTF indicator handles.");
         return false;
      }
      return true;
   }

   void ReleaseHandles()
   {
      if(m_hMacroEma200   != INVALID_HANDLE) { IndicatorRelease(m_hMacroEma200);   m_hMacroEma200   = INVALID_HANDLE; }
      if(m_hMacroEmaFast  != INVALID_HANDLE) { IndicatorRelease(m_hMacroEmaFast);  m_hMacroEmaFast  = INVALID_HANDLE; }
      if(m_hMacroEmaSlow  != INVALID_HANDLE) { IndicatorRelease(m_hMacroEmaSlow);  m_hMacroEmaSlow  = INVALID_HANDLE; }
      if(m_hStructEmaFast != INVALID_HANDLE) { IndicatorRelease(m_hStructEmaFast); m_hStructEmaFast = INVALID_HANDLE; }
      if(m_hStructEmaSlow != INVALID_HANDLE) { IndicatorRelease(m_hStructEmaSlow); m_hStructEmaSlow = INVALID_HANDLE; }
      if(m_hStructAdx     != INVALID_HANDLE) { IndicatorRelease(m_hStructAdx);     m_hStructAdx     = INVALID_HANDLE; }
      if(m_hExecAtr       != INVALID_HANDLE) { IndicatorRelease(m_hExecAtr);       m_hExecAtr       = INVALID_HANDLE; }
   }

   //--- Record every incoming tick into 256-slot millisecond ring buffer
   void OnIncomingTick()
   {
      ulong nowMs = GetTickCount64();
      m_tickRingMs[m_tickHead] = nowMs;
      m_tickHead = (m_tickHead + 1) & 255;
      if(m_tickCount < 256)
         m_tickCount++;

      // Count ticks arriving within the trailing 10,000 milliseconds (10 seconds)
      int recentTicks = 0;
      for(int i = 0; i < m_tickCount; i++)
      {
         int idx = (m_tickHead - 1 - i + 256) & 255;
         ulong ts = m_tickRingMs[idx];
         if(nowMs >= ts && (nowMs - ts) <= 10000)
            recentTicks++;
         else
            break;
      }
      m_currentTicksPerSec = (double)recentTicks / 10.0;
   }

   double GetTicksPerSecond() const { return m_currentTicksPerSec; }
   double GetAtrPercentile()  const { return m_atrPercentile; }
   int    GetHTFBias()        const { return m_htfBias; }
   ENUM_MARKET_REGIME GetRegime()  const { return m_currentRegime; }
   ENUM_SESSION_TYPE  GetSession() const { return m_currentSession; }

   double GetExecutionATR() const
   {
      double buf[1];
      if(CopyBuffer(m_hExecAtr, 0, 1, 1, buf) < 1)
         return 0.0;
      return buf[0];
   }

   //--- Classify current trading session & Killzone eligibility
   ENUM_SESSION_TYPE EvaluateSession(bool &isKillzoneTradable)
   {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      int hr = dt.hour;

      // Friday late cutoff
      if(dt.day_of_week == 5 && hr >= FridayCloseHour)
      {
         m_currentSession   = SESSION_OFF_HOURS;
         isKillzoneTradable = false;
         return m_currentSession;
      }

      bool inLondon = (hr >= LondonStartHour && hr <= LondonEndHour);
      bool inNY     = (hr >= NYStartHour     && hr <= NYEndHour);

      if(inLondon && inNY)
         m_currentSession = SESSION_OVERLAP;
      else if(inLondon)
         m_currentSession = SESSION_LONDON_OPEN;
      else if(inNY)
         m_currentSession = SESSION_NY_OPEN;
      else if(hr >= 0 && hr < LondonStartHour)
         m_currentSession = SESSION_ASIAN;
      else
         m_currentSession = SESSION_OFF_HOURS;

      isKillzoneTradable = false;
      if(TradeLondonKillzone && inLondon) isKillzoneTradable = true;
      if(TradeNYKillzone     && inNY)     isKillzoneTradable = true;
      if(!TradeLondonKillzone && !TradeNYKillzone) isKillzoneTradable = true;

      return m_currentSession;
   }

   //--- Compute 100-bar ATR percentile rank & classify full market regime
   ENUM_MARKET_REGIME EvaluateRegime()
   {
      // 1. Tick velocity dead-market filter
      if(UseTickVelocityFilter && m_tickCount >= 10 && m_currentTicksPerSec < MinTicksPerSecond)
      {
         m_currentRegime = REGIME_DEAD_MARKET;
         return m_currentRegime;
      }

      // 2. Execution ATR 100-bar percentile rank & abnormal volatility spike detection
      double atrHist[101];
      int copiedAtr = CopyBuffer(m_hExecAtr, 0, 1, 101, atrHist);
      if(copiedAtr < 20)
      {
         m_currentRegime = REGIME_RANGING_CHOP;
         return m_currentRegime;
      }

      double curAtr = atrHist[copiedAtr - 1];
      int belowCount = 0;
      double atrSum  = 0.0;
      for(int i = 0; i < copiedAtr - 1; i++)
      {
         atrSum += atrHist[i];
         if(atrHist[i] <= curAtr)
            belowCount++;
      }
      double meanAtr = atrSum / (double)(copiedAtr - 1);
      m_atrPercentile = ((double)belowCount / (double)(copiedAtr - 1)) * 100.0;

      // Check last closed candle range vs VolatilitySpikeATR_Mult
      double prevHigh = iHigh(m_symbol, m_execTF, 1);
      double prevLow  = iLow(m_symbol, m_execTF, 1);
      if(curAtr > 0.0 && ((prevHigh - prevLow) >= VolatilitySpikeATR_Mult * curAtr ||
         (meanAtr > 0.0 && curAtr >= VolatilitySpikeATR_Mult * meanAtr)))
      {
         m_currentRegime = REGIME_HIGH_VOL_SPIKE;
         return m_currentRegime;
      }

      if(m_atrPercentile < 12.0)
      {
         m_currentRegime = REGIME_DEAD_MARKET;
         return m_currentRegime;
      }

      // 3. Macro H1 & Structure M15 EMA slopes + ADX (+DI / -DI)
      double macro200[4], macroFast[4], macroSlow[4];
      double structFast[4], structSlow[4];
      double adxMain[3], plusDI[3], minusDI[3];

      if(CopyBuffer(m_hMacroEma200,   0, 1, 4, macro200)   < 4 ||
         CopyBuffer(m_hMacroEmaFast,  0, 1, 4, macroFast)  < 4 ||
         CopyBuffer(m_hMacroEmaSlow,  0, 1, 4, macroSlow)  < 4 ||
         CopyBuffer(m_hStructEmaFast, 0, 1, 4, structFast) < 4 ||
         CopyBuffer(m_hStructEmaSlow, 0, 1, 4, structSlow) < 4 ||
         CopyBuffer(m_hStructAdx,     0, 1, 3, adxMain)    < 3 ||
         CopyBuffer(m_hStructAdx,     1, 1, 3, plusDI)     < 3 ||
         CopyBuffer(m_hStructAdx,     2, 1, 3, minusDI)    < 3)
      {
         m_currentRegime = REGIME_RANGING_CHOP;
         return m_currentRegime;
      }

      double macroClose     = iClose(m_symbol, m_macroTF, 1);
      double macroSlopeFast = macroFast[3]  - macroFast[0];
      double structSlope    = structFast[3] - structFast[0];
      double adxNow         = adxMain[2];
      double pDI            = plusDI[2];
      double mDI            = minusDI[2];

      bool macroBull  = (macroClose > macro200[3] && macroFast[3] >= macroSlow[3] && macroSlopeFast >= 0.0);
      bool macroBear  = (macroClose < macro200[3] && macroFast[3] <= macroSlow[3] && macroSlopeFast <= 0.0);
      bool structBull = (structFast[3] > structSlow[3] && structSlope > 0.0 && pDI > mDI);
      bool structBear = (structFast[3] < structSlow[3] && structSlope < 0.0 && mDI > pDI);

      if(macroBull && structBull)
         m_htfBias = 1;
      else if(macroBear && structBear)
         m_htfBias = -1;
      else if(macroClose > macro200[3] && structFast[3] > structSlow[3])
         m_htfBias = 1;
      else if(macroClose < macro200[3] && structFast[3] < structSlow[3])
         m_htfBias = -1;
      else
         m_htfBias = 0;

      if(adxNow >= ADX_TrendThreshold && m_htfBias == 1)
         m_currentRegime = REGIME_TRENDING_BULL;
      else if(adxNow >= ADX_TrendThreshold && m_htfBias == -1)
         m_currentRegime = REGIME_TRENDING_BEAR;
      else
         m_currentRegime = REGIME_RANGING_CHOP;

      return m_currentRegime;
   }
};

//+------------------------------------------------------------------+
//| CLASS 2: CInstitutionalPriceAction                               |
//| Dynamic SMC arrays (Swings, FVGs, Order Blocks), Liquidity       |
//| Sweeps, Market Structure Shifts (MSS), Premium/Discount,         |
//| 0-100 Confluence Scoring, and 3-Tier TP Signal Construction      |
//+------------------------------------------------------------------+
class CInstitutionalPriceAction
{
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_execTF;
   ENUM_TIMEFRAMES m_structTF;

   int             m_hExecAtr;
   int             m_hExecRsi;
   int             m_hExecEmaFast;
   int             m_hExecEmaSlow;

   SSwingPoint     m_swings[];
   SFairValueGap   m_fvgs[];
   SOrderBlock     m_orderBlocks[];

   STradeSignal    m_lastEvaluatedSignal;
   datetime        m_lastBullSweepTime;
   double          m_lastBullSweepPrice;
   datetime        m_lastBearSweepTime;
   double          m_lastBearSweepPrice;

   void PushSwing(const SSwingPoint &sp)
   {
      int n = ArraySize(m_swings);
      if(n >= 60)
      {
         for(int i = 1; i < n; i++)
            m_swings[i - 1] = m_swings[i];
         m_swings[n - 1] = sp;
      }
      else
      {
         ArrayResize(m_swings, n + 1);
         m_swings[n] = sp;
      }
   }

   void PushFVG(const SFairValueGap &fvg)
   {
      int n = ArraySize(m_fvgs);
      if(n >= 40)
      {
         for(int i = 1; i < n; i++)
            m_fvgs[i - 1] = m_fvgs[i];
         m_fvgs[n - 1] = fvg;
      }
      else
      {
         ArrayResize(m_fvgs, n + 1);
         m_fvgs[n] = fvg;
      }
   }

   void PushOrderBlock(const SOrderBlock &ob)
   {
      int n = ArraySize(m_orderBlocks);
      if(n >= 40)
      {
         for(int i = 1; i < n; i++)
            m_orderBlocks[i - 1] = m_orderBlocks[i];
         m_orderBlocks[n - 1] = ob;
      }
      else
      {
         ArrayResize(m_orderBlocks, n + 1);
         m_orderBlocks[n] = ob;
      }
   }

public:
   CInstitutionalPriceAction()
   {
      m_symbol       = _Symbol;
      m_execTF       = PERIOD_M1;
      m_structTF     = PERIOD_M15;
      m_hExecAtr     = INVALID_HANDLE;
      m_hExecRsi     = INVALID_HANDLE;
      m_hExecEmaFast = INVALID_HANDLE;
      m_hExecEmaSlow = INVALID_HANDLE;
      m_lastEvaluatedSignal.Reset();
      m_lastBullSweepTime  = 0;
      m_lastBullSweepPrice = 0.0;
      m_lastBearSweepTime  = 0;
      m_lastBearSweepPrice = 0.0;
   }

   ~CInstitutionalPriceAction()
   {
      ReleaseHandles();
   }

   bool Init(const string symbol,
             const ENUM_TIMEFRAMES execTF,
             const ENUM_TIMEFRAMES structTF,
             const int rsiPeriod,
             const int emaFast,
             const int emaSlow)
   {
      m_symbol   = symbol;
      m_execTF   = execTF;
      m_structTF = structTF;

      m_hExecAtr     = iATR(m_symbol, m_execTF, 14);
      m_hExecRsi     = iRSI(m_symbol, m_execTF, rsiPeriod, PRICE_CLOSE);
      m_hExecEmaFast = iMA(m_symbol, m_execTF, emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hExecEmaSlow = iMA(m_symbol, m_execTF, emaSlow, 0, MODE_EMA, PRICE_CLOSE);

      if(m_hExecAtr == INVALID_HANDLE || m_hExecRsi == INVALID_HANDLE ||
         m_hExecEmaFast == INVALID_HANDLE || m_hExecEmaSlow == INVALID_HANDLE)
      {
         Print("[CInstitutionalPriceAction] ERROR: Failed to create indicator handles.");
         return false;
      }
      ArrayResize(m_swings, 0);
      ArrayResize(m_fvgs, 0);
      ArrayResize(m_orderBlocks, 0);
      return true;
   }

   void ReleaseHandles()
   {
      if(m_hExecAtr     != INVALID_HANDLE) { IndicatorRelease(m_hExecAtr);     m_hExecAtr     = INVALID_HANDLE; }
      if(m_hExecRsi     != INVALID_HANDLE) { IndicatorRelease(m_hExecRsi);     m_hExecRsi     = INVALID_HANDLE; }
      if(m_hExecEmaFast != INVALID_HANDLE) { IndicatorRelease(m_hExecEmaFast); m_hExecEmaFast = INVALID_HANDLE; }
      if(m_hExecEmaSlow != INVALID_HANDLE) { IndicatorRelease(m_hExecEmaSlow); m_hExecEmaSlow = INVALID_HANDLE; }
   }

   void GetLastSignal(STradeSignal &outSig) const
   {
      outSig = m_lastEvaluatedSignal;
   }

   //--- Rebuild & maintain Swing Fractals, 3-Bar FVGs, and Volume Order Blocks
   void UpdateStructures()
   {
      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      int lookbackBars = MathMax(120, SwingLookback * 4);
      int copied = CopyRates(m_symbol, m_execTF, 0, lookbackBars, rates);
      if(copied < SwingLookback * 2 + 10)
         return;

      double atrBuf[5];
      if(CopyBuffer(m_hExecAtr, 0, 1, 5, atrBuf) < 5)
         return;
      double atrNow = atrBuf[4];
      if(atrNow <= 0.0)
         return;

      double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      if(point <= 0.0) point = 0.01;

      // 1. Detect newly confirmed Swing Pivot at shift = pivotShift
      int halfSpan   = MathMax(2, SwingLookback / 3);
      int pivotShift = halfSpan + 1;
      bool isPivotHigh = true;
      bool isPivotLow  = true;

      for(int k = 1; k <= halfSpan; k++)
      {
         if(rates[pivotShift].high <= rates[pivotShift - k].high ||
            rates[pivotShift].high <  rates[pivotShift + k].high)
            isPivotHigh = false;

         if(rates[pivotShift].low >= rates[pivotShift - k].low ||
            rates[pivotShift].low >  rates[pivotShift + k].low)
            isPivotLow = false;
      }

      if(isPivotHigh)
      {
         bool exists = false;
         double lastHighPrice = 0.0;
         for(int i = ArraySize(m_swings) - 1; i >= 0; i--)
         {
            if(m_swings[i].time == rates[pivotShift].time && m_swings[i].isHigh)
            { exists = true; break; }
            if(m_swings[i].isHigh && lastHighPrice == 0.0)
               lastHighPrice = m_swings[i].price;
         }
         if(!exists && (lastHighPrice == 0.0 || MathAbs(rates[pivotShift].high - lastHighPrice) >= MinSwingDistanceATR * atrNow * 0.25))
         {
            SSwingPoint sp;
            sp.price    = rates[pivotShift].high;
            sp.time     = rates[pivotShift].time;
            sp.barIndex = pivotShift;
            sp.isHigh   = true;
            sp.isSwept  = false;
            PushSwing(sp);
         }
      }

      if(isPivotLow)
      {
         bool exists = false;
         double lastLowPrice = 0.0;
         for(int i = ArraySize(m_swings) - 1; i >= 0; i--)
         {
            if(m_swings[i].time == rates[pivotShift].time && !m_swings[i].isHigh)
            { exists = true; break; }
            if(!m_swings[i].isHigh && lastLowPrice == 0.0)
               lastLowPrice = m_swings[i].price;
         }
         if(!exists && (lastLowPrice == 0.0 || MathAbs(rates[pivotShift].low - lastLowPrice) >= MinSwingDistanceATR * atrNow * 0.25))
         {
            SSwingPoint sp;
            sp.price    = rates[pivotShift].low;
            sp.time     = rates[pivotShift].time;
            sp.barIndex = pivotShift;
            sp.isHigh   = false;
            sp.isSwept  = false;
            PushSwing(sp);
         }
      }

      // 2. Detect 3-Candle Fair Value Gap (bars 3, 2, 1 where bar 1 just closed)
      double bullGap = rates[1].low  - rates[3].high;
      double bearGap = rates[3].low  - rates[1].high;

      if(bullGap >= FVG_MinSizeATR * atrNow)
      {
         bool exists = false;
         for(int i = ArraySize(m_fvgs) - 1; i >= 0; i--)
            if(m_fvgs[i].createdTime == rates[2].time) { exists = true; break; }
         if(!exists)
         {
            SFairValueGap fvg;
            fvg.top         = rates[1].low;
            fvg.bottom      = rates[3].high;
            fvg.midPoint    = (fvg.top + fvg.bottom) * 0.5;
            fvg.createdTime = rates[2].time;
            fvg.isBullish   = true;
            fvg.isMitigated = false;
            fvg.sizePoints  = bullGap / point;
            PushFVG(fvg);
         }
      }
      else if(bearGap >= FVG_MinSizeATR * atrNow)
      {
         bool exists = false;
         for(int i = ArraySize(m_fvgs) - 1; i >= 0; i--)
            if(m_fvgs[i].createdTime == rates[2].time) { exists = true; break; }
         if(!exists)
         {
            SFairValueGap fvg;
            fvg.top         = rates[3].low;
            fvg.bottom      = rates[1].high;
            fvg.midPoint    = (fvg.top + fvg.bottom) * 0.5;
            fvg.createdTime = rates[2].time;
            fvg.isBullish   = false;
            fvg.isMitigated = false;
            fvg.sizePoints  = bearGap / point;
            PushFVG(fvg);
         }
      }

      // Update FVG mitigation & age status
      int barSec = PeriodSeconds(m_execTF);
      if(barSec <= 0) barSec = 60;
      for(int i = 0; i < ArraySize(m_fvgs); i++)
      {
         int ageBars = (int)((rates[1].time - m_fvgs[i].createdTime) / barSec);
         if(ageBars > FVG_MaxAgeBars)
            m_fvgs[i].isMitigated = true;
         else if(m_fvgs[i].isBullish && rates[1].close < m_fvgs[i].bottom)
            m_fvgs[i].isMitigated = true;
         else if(!m_fvgs[i].isBullish && rates[1].close > m_fvgs[i].top)
            m_fvgs[i].isMitigated = true;
      }

      // 3. Detect Institutional Order Block (last opposite candle before high-volume displacement)
      double avgTickVol = 0.0;
      for(int v = 2; v < 22; v++)
         avgTickVol += (double)rates[v].tick_volume;
      avgTickVol /= 20.0;

      double dispBody = MathAbs(rates[1].close - rates[1].open);
      double volRatio = (avgTickVol > 0.0) ? ((double)rates[1].tick_volume / avgTickVol) : 1.0;

      // Bullish Order Block: bar[2] bearish followed by bar[1] strong bullish displacement
      if(rates[2].close < rates[2].open && rates[1].close > rates[1].open &&
         dispBody >= 0.65 * atrNow && volRatio >= OB_VolumeMultiplier)
      {
         bool exists = false;
         for(int i = ArraySize(m_orderBlocks) - 1; i >= 0; i--)
            if(m_orderBlocks[i].createdTime == rates[2].time) { exists = true; break; }
         if(!exists)
         {
            SOrderBlock ob;
            ob.high           = rates[2].high;
            ob.low            = rates[2].low;
            ob.open           = rates[2].open;
            ob.close          = rates[2].close;
            ob.createdTime    = rates[2].time;
            ob.isBullish      = true;
            ob.isTested       = false;
            ob.volumeStrength = volRatio;
            PushOrderBlock(ob);
         }
      }
      // Bearish Order Block: bar[2] bullish followed by bar[1] strong bearish displacement
      else if(rates[2].close > rates[2].open && rates[1].close < rates[1].open &&
              dispBody >= 0.65 * atrNow && volRatio >= OB_VolumeMultiplier)
      {
         bool exists = false;
         for(int i = ArraySize(m_orderBlocks) - 1; i >= 0; i--)
            if(m_orderBlocks[i].createdTime == rates[2].time) { exists = true; break; }
         if(!exists)
         {
            SOrderBlock ob;
            ob.high           = rates[2].high;
            ob.low            = rates[2].low;
            ob.open           = rates[2].open;
            ob.close          = rates[2].close;
            ob.createdTime    = rates[2].time;
            ob.isBullish      = false;
            ob.isTested       = false;
            ob.volumeStrength = volRatio;
            PushOrderBlock(ob);
         }
      }

      // Invalidate broken Order Blocks
      for(int i = 0; i < ArraySize(m_orderBlocks); i++)
      {
         if(m_orderBlocks[i].isBullish && rates[1].close < m_orderBlocks[i].low)
            m_orderBlocks[i].isTested = true;
         else if(!m_orderBlocks[i].isBullish && rates[1].close > m_orderBlocks[i].high)
            m_orderBlocks[i].isTested = true;
      }
   }

   //--- Evaluate full SMC + Quantitative Momentum confluence & build 3-Tier STradeSignal
   bool GenerateSignal(const ENUM_MARKET_REGIME regime,
                       const int htfBias,
                       STradeSignal &outSignal)
   {
      outSignal.Reset();
      UpdateStructures();

      if(regime == REGIME_HIGH_VOL_SPIKE || regime == REGIME_DEAD_MARKET)
      {
         m_lastEvaluatedSignal = outSignal;
         return false;
      }

      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      if(CopyRates(m_symbol, m_execTF, 0, 40, rates) < 35)
         return false;

      double atrBuf[2], rsiBuf[2], emaFastBuf[2], emaSlowBuf[2];
      if(CopyBuffer(m_hExecAtr,     0, 1, 2, atrBuf)     < 2 ||
         CopyBuffer(m_hExecRsi,     0, 1, 2, rsiBuf)     < 2 ||
         CopyBuffer(m_hExecEmaFast, 0, 1, 2, emaFastBuf) < 2 ||
         CopyBuffer(m_hExecEmaSlow, 0, 1, 2, emaSlowBuf) < 2)
         return false;

      double atrNow  = atrBuf[1];
      double rsiNow  = rsiBuf[1];
      double emaFast = emaFastBuf[1];
      double emaSlow = emaSlowBuf[1];
      double point   = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      int    digits  = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
      if(atrNow <= 0.0 || point <= 0.0)
         return false;

      // Dealing range 50% Equilibrium on Structure_TF over SwingLookback bars
      double structHighs[], structLows[];
      ArraySetAsSeries(structHighs, true);
      ArraySetAsSeries(structLows,  true);
      if(CopyHigh(m_symbol, m_structTF, 1, SwingLookback, structHighs) < SwingLookback ||
         CopyLow(m_symbol,  m_structTF, 1, SwingLookback, structLows)  < SwingLookback)
         return false;

      double rangeHigh = structHighs[ArrayMaximum(structHighs)];
      double rangeLow  = structLows[ArrayMinimum(structLows)];
      double eqMid     = (rangeHigh + rangeLow) * 0.5;
      double close1    = rates[1].close;

      // Detect Liquidity Sweep (Stop Hunt) within last 1-3 bars
      bool   bullSweep     = false;
      bool   bearSweep     = false;
      double sweptLowPrice = rates[1].low;
      double sweptHiPrice  = rates[1].high;

      for(int i = ArraySize(m_swings) - 1; i >= 0; i--)
      {
         if(m_swings[i].time >= rates[3].time)
            continue;

         if(!m_swings[i].isHigh && !m_swings[i].isSwept)
         {
            // Wick below prior swing low, close back above prior swing low within 1-2 bars
            bool swept1 = (rates[1].low < m_swings[i].price && rates[1].close > m_swings[i].price);
            bool swept2 = (rates[2].low < m_swings[i].price && rates[1].close > m_swings[i].price);
            if(swept1 || swept2)
            {
               bullSweep            = true;
               sweptLowPrice        = MathMin(rates[1].low, rates[2].low);
               m_lastBullSweepTime  = rates[1].time;
               m_lastBullSweepPrice = sweptLowPrice;
               m_swings[i].isSwept  = true;
               break;
            }
         }
      }

      int sweepMemorySec = PeriodSeconds(m_execTF) * 5;
      if(!bullSweep && m_lastBullSweepTime > 0 && (rates[1].time - m_lastBullSweepTime) <= sweepMemorySec)
      {
         bullSweep     = true;
         sweptLowPrice = m_lastBullSweepPrice;
      }

      for(int i = ArraySize(m_swings) - 1; i >= 0; i--)
      {
         if(m_swings[i].time >= rates[3].time)
            continue;

         if(m_swings[i].isHigh && !m_swings[i].isSwept)
         {
            bool swept1 = (rates[1].high > m_swings[i].price && rates[1].close < m_swings[i].price);
            bool swept2 = (rates[2].high > m_swings[i].price && rates[1].close < m_swings[i].price);
            if(swept1 || swept2)
            {
               bearSweep            = true;
               sweptHiPrice         = MathMax(rates[1].high, rates[2].high);
               m_lastBearSweepTime  = rates[1].time;
               m_lastBearSweepPrice = sweptHiPrice;
               m_swings[i].isSwept  = true;
               break;
            }
         }
      }

      if(!bearSweep && m_lastBearSweepTime > 0 && (rates[1].time - m_lastBearSweepTime) <= sweepMemorySec)
      {
         bearSweep    = true;
         sweptHiPrice = m_lastBearSweepPrice;
      }

      // Check active unmitigated Bullish / Bearish FVG or Order Block proximity
      bool bullFvgOb = false;
      bool bearFvgOb = false;

      for(int i = ArraySize(m_fvgs) - 1; i >= 0; i--)
      {
         if(m_fvgs[i].isMitigated) continue;
         if(m_fvgs[i].isBullish && rates[1].low <= m_fvgs[i].top + 0.35 * atrNow && close1 >= m_fvgs[i].bottom)
            bullFvgOb = true;
         if(!m_fvgs[i].isBullish && rates[1].high >= m_fvgs[i].bottom - 0.35 * atrNow && close1 <= m_fvgs[i].top)
            bearFvgOb = true;
      }

      for(int i = ArraySize(m_orderBlocks) - 1; i >= 0; i--)
      {
         if(m_orderBlocks[i].isTested) continue;
         if(m_orderBlocks[i].isBullish && rates[1].low <= m_orderBlocks[i].high + 0.25 * atrNow && close1 >= m_orderBlocks[i].low)
            bullFvgOb = true;
         if(!m_orderBlocks[i].isBullish && rates[1].high >= m_orderBlocks[i].low - 0.25 * atrNow && close1 <= m_orderBlocks[i].high)
            bearFvgOb = true;
      }

      // Market Structure Shift (MSS): strong displacement breaking micro structure high/low
      double microHigh = MathMax(rates[2].high, MathMax(rates[3].high, rates[4].high));
      double microLow  = MathMin(rates[2].low,  MathMin(rates[3].low,  rates[4].low));
      bool   bullMSS   = (close1 > microHigh && (close1 - rates[1].open) >= 0.35 * atrNow);
      bool   bearMSS   = (close1 < microLow  && (rates[1].open - close1) >= 0.35 * atrNow);

      // Evaluate LONG Confluence Score (0-100)
      int  longScore = 0;
      bool longBias  = (htfBias == 1 || regime == REGIME_TRENDING_BULL);
      bool longDisc  = (close1 <= eqMid + 0.15 * atrNow);
      bool longRsi   = (rsiNow >= RSI_BullZoneMin && rsiNow <= RSI_BullZoneMax);
      bool longEma   = (emaFast >= emaSlow || close1 > emaFast);

      if(longBias)  longScore += 25;
      if(bullSweep) longScore += 25;
      if(bullFvgOb) longScore += 20;
      if(bullMSS)   longScore += 15;
      if(longDisc)  longScore += 10;
      if(longRsi && longEma) longScore += 10;
      if(longScore > 100) longScore = 100;

      // Evaluate SHORT Confluence Score (0-100)
      int  shortScore = 0;
      bool shortBias  = (htfBias == -1 || regime == REGIME_TRENDING_BEAR);
      bool shortPrem  = (close1 >= eqMid - 0.15 * atrNow);
      bool shortRsi   = (rsiNow >= RSI_BearZoneMin && rsiNow <= RSI_BearZoneMax);
      bool shortEma   = (emaFast <= emaSlow || close1 < emaFast);

      if(shortBias)  shortScore += 25;
      if(bearSweep) shortScore += 25;
      if(bearFvgOb) shortScore += 20;
      if(bearMSS)   shortScore += 15;
      if(shortPrem) shortScore += 10;
      if(shortRsi && shortEma) shortScore += 10;
      if(shortScore > 100) shortScore = 100;

      // Enforce mandatory institutional filters
      bool longValid  = (!RequireLiquiditySweep || bullSweep) && (!RequireMSS || bullMSS) && (htfBias >= 0);
      bool shortValid = (!RequireLiquiditySweep || bearSweep) && (!RequireMSS || bearMSS) && (htfBias <= 0);

      if(longScore >= shortScore)
      {
         outSignal.confluenceScore   = longScore;
         outSignal.htfBiasAligned    = longBias;
         outSignal.liquiditySwept    = bullSweep;
         outSignal.fvgOrObAligned    = bullFvgOb;
         outSignal.discountPremiumOk = longDisc;
         outSignal.mssConfirmed      = bullMSS;

         if(longValid && longScore >= MinConfluenceScore)
         {
            double ask       = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
            double structLow = MathMin(sweptLowPrice, MathMin(rates[1].low, rates[2].low));
            double rawSL     = structLow - SL_BufferATR * atrNow;
            double slDistPts = (ask - rawSL) / point;

            slDistPts = MathMax((double)MinSL_Points, MathMin((double)MaxSL_Points, slDistPts));
            double finalDist = slDistPts * point;

            outSignal.direction   = 1;
            outSignal.entryPrice  = NormalizeDouble(ask, digits);
            outSignal.stopLoss    = NormalizeDouble(ask - finalDist, digits);
            outSignal.tp1Price    = NormalizeDouble(ask + finalDist * TP1_RR, digits);
            outSignal.tp2Price    = NormalizeDouble(ask + finalDist * TP2_RR, digits);
            outSignal.tp3Price    = NormalizeDouble(ask + finalDist * TP3_RR, digits);
            outSignal.setupReason = StringFormat("SMC_LONG[S:%d|Sweep:%d|MSS:%d|FVGOB:%d]",
                                                 longScore, bullSweep ? 1 : 0, bullMSS ? 1 : 0, bullFvgOb ? 1 : 0);
            m_lastEvaluatedSignal = outSignal;
            return true;
         }
         else if(longScore >= MinConfluenceScore)
         {
            if(RequireLiquiditySweep && !bullSweep) outSignal.setupReason = "BLOCK:NO_BULL_SWEEP";
            else if(RequireMSS && !bullMSS)         outSignal.setupReason = "BLOCK:NO_BULL_MSS";
            else if(htfBias < 0)                    outSignal.setupReason = "BLOCK:HTF_BIAS_BEAR";
         }
      }
      else
      {
         outSignal.confluenceScore   = shortScore;
         outSignal.htfBiasAligned    = shortBias;
         outSignal.liquiditySwept    = bearSweep;
         outSignal.fvgOrObAligned    = bearFvgOb;
         outSignal.discountPremiumOk = shortPrem;
         outSignal.mssConfirmed      = bearMSS;

         if(shortValid && shortScore >= MinConfluenceScore)
         {
            double bid      = SymbolInfoDouble(m_symbol, SYMBOL_BID);
            double structHi = MathMax(sweptHiPrice, MathMax(rates[1].high, rates[2].high));
            double rawSL    = structHi + SL_BufferATR * atrNow;
            double slDistPts = (rawSL - bid) / point;

            slDistPts = MathMax((double)MinSL_Points, MathMin((double)MaxSL_Points, slDistPts));
            double finalDist = slDistPts * point;

            outSignal.direction   = -1;
            outSignal.entryPrice  = NormalizeDouble(bid, digits);
            outSignal.stopLoss    = NormalizeDouble(bid + finalDist, digits);
            outSignal.tp1Price    = NormalizeDouble(bid - finalDist * TP1_RR, digits);
            outSignal.tp2Price    = NormalizeDouble(bid - finalDist * TP2_RR, digits);
            outSignal.tp3Price    = NormalizeDouble(bid - finalDist * TP3_RR, digits);
            outSignal.setupReason = StringFormat("SMC_SHORT[S:%d|Sweep:%d|MSS:%d|FVGOB:%d]",
                                                 shortScore, bearSweep ? 1 : 0, bearMSS ? 1 : 0, bearFvgOb ? 1 : 0);
            m_lastEvaluatedSignal = outSignal;
            return true;
         }
         else if(shortScore >= MinConfluenceScore)
         {
            if(RequireLiquiditySweep && !bearSweep) outSignal.setupReason = "BLOCK:NO_BEAR_SWEEP";
            else if(RequireMSS && !bearMSS)         outSignal.setupReason = "BLOCK:NO_BEAR_MSS";
            else if(htfBias > 0)                    outSignal.setupReason = "BLOCK:HTF_BIAS_BULL";
         }
      }

      m_lastEvaluatedSignal = outSignal;
      return false;
   }
};

//+------------------------------------------------------------------+
//| CLASS 3: CRiskAndCapitalManager                                  |
//| Persistent GlobalVariable High-Water Mark, Total & Daily DD      |
//| Circuit Breakers, Cooldown Timer, Spread/ATR Guard, and          |
//| Clamped Fractional Kelly Criterion + Margin-Validated Lot Sizing |
//+------------------------------------------------------------------+
class CRiskAndCapitalManager
{
private:
   string              m_symbol;
   ulong               m_magic;
   string              m_gvPeakKey;
   string              m_gvDailyKey;
   string              m_gvDayNumKey;
   CAccountInfo        m_account;
   CSymbolInfo         m_symInfo;
   ENUM_SYSTEM_STATUS  m_systemStatus;
   double              m_lastActiveRiskPct;

public:
   CRiskAndCapitalManager()
   {
      m_symbol            = _Symbol;
      m_magic             = 888999;
      m_systemStatus      = SYS_STATUS_ACTIVE;
      m_lastActiveRiskPct = BaseRiskPercent;
   }

   bool Init(const string symbol, const ulong magic, SPerformanceMetrics &metrics)
   {
      m_symbol = symbol;
      m_magic  = magic;
      if(!m_symInfo.Name(m_symbol))
         return false;
      m_symInfo.Refresh();

      long acctLogin = m_account.Login();
      m_gvPeakKey   = StringFormat("QSMC_HWM_%I64d_%I64u",   acctLogin, m_magic);
      m_gvDailyKey  = StringFormat("QSMC_DSTART_%I64d_%I64u", acctLogin, m_magic);
      m_gvDayNumKey = StringFormat("QSMC_DAY_%I64d_%I64u",   acctLogin, m_magic);

      double curEq = m_account.Equity();
      metrics.Reset(curEq);

      if(GlobalVariableCheck(m_gvPeakKey))
      {
         double savedPeak = GlobalVariableGet(m_gvPeakKey);
         if(savedPeak > curEq)
            metrics.peakEquity = savedPeak;
      }
      GlobalVariableSet(m_gvPeakKey, metrics.peakEquity);

      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      if(GlobalVariableCheck(m_gvDayNumKey) && (int)GlobalVariableGet(m_gvDayNumKey) == dt.day_of_year &&
         GlobalVariableCheck(m_gvDailyKey))
      {
         metrics.dailyStartEquity   = GlobalVariableGet(m_gvDailyKey);
         metrics.lastResetDayOfYear = dt.day_of_year;
      }
      else
      {
         metrics.dailyStartEquity   = curEq;
         metrics.lastResetDayOfYear = dt.day_of_year;
         GlobalVariableSet(m_gvDailyKey,  curEq);
         GlobalVariableSet(m_gvDayNumKey, (double)dt.day_of_year);
      }

      m_lastActiveRiskPct = BaseRiskPercent;
      return true;
   }

   void PersistState(const SPerformanceMetrics &metrics)
   {
      GlobalVariableSet(m_gvPeakKey,   metrics.peakEquity);
      GlobalVariableSet(m_gvDailyKey,  metrics.dailyStartEquity);
      GlobalVariableSet(m_gvDayNumKey, (double)metrics.lastResetDayOfYear);
   }

   ENUM_SYSTEM_STATUS GetSystemStatus()    const { return m_systemStatus; }
   double             GetActiveRiskPct()   const { return m_lastActiveRiskPct; }

   double GetCurrentDrawdownPct(const SPerformanceMetrics &metrics) const
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      if(metrics.peakEquity <= 0.0 || eq >= metrics.peakEquity)
         return 0.0;
      return ((metrics.peakEquity - eq) / metrics.peakEquity) * 100.0;
   }

   double GetDailyPnLPct(const SPerformanceMetrics &metrics) const
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      if(metrics.dailyStartEquity <= 0.0)
         return 0.0;
      return ((eq - metrics.dailyStartEquity) / metrics.dailyStartEquity) * 100.0;
   }

   //--- Tick-level circuit breaker verification; returns true if emergency flatten needed
   bool CheckCircuitBreakers(SPerformanceMetrics &metrics, bool &outEmergencyCloseAll)
   {
      outEmergencyCloseAll = false;
      double eq = m_account.Equity();

      // Update High-Water Mark
      if(eq > metrics.peakEquity)
      {
         metrics.peakEquity = eq;
         GlobalVariableSet(m_gvPeakKey, metrics.peakEquity);
      }

      // Rollover daily equity reset on new server day
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      if(dt.day_of_year != metrics.lastResetDayOfYear)
      {
         metrics.lastResetDayOfYear = dt.day_of_year;
         metrics.dailyStartEquity   = eq;
         metrics.dailyTradesCount   = 0;
         GlobalVariableSet(m_gvDailyKey,  eq);
         GlobalVariableSet(m_gvDayNumKey, (double)dt.day_of_year);
         if(m_systemStatus == SYS_STATUS_PAUSED_DAY)
            m_systemStatus = SYS_STATUS_ACTIVE;
      }

      double curDD = GetCurrentDrawdownPct(metrics);
      if(curDD > metrics.maxDrawdownReached)
         metrics.maxDrawdownReached = curDD;

      // 1. Hard Total Drawdown Circuit Breaker
      if(curDD >= MaxTotalDrawdownPercent)
      {
         m_systemStatus       = SYS_STATUS_HALTED_DD;
         outEmergencyCloseAll = true;
         return false;
      }
      if(m_systemStatus == SYS_STATUS_HALTED_DD)
         return false;

      // 2. Daily Loss Circuit Breaker & Daily Trade Cap
      double dailyPnL = GetDailyPnLPct(metrics);
      if(dailyPnL <= -MaxDailyLossPercent || metrics.dailyTradesCount >= MaxDailyTrades)
      {
         m_systemStatus = SYS_STATUS_PAUSED_DAY;
         return false;
      }

      // 3. Consecutive Loss Cooldown Timer
      if(metrics.currentLossStreak >= MaxConsecutiveLosses && metrics.lastLossTime > 0)
      {
         int elapsedSec = (int)(TimeCurrent() - metrics.lastLossTime);
         if(elapsedSec < CooldownMinutesAfterLoss * 60)
         {
            m_systemStatus = SYS_STATUS_COOLDOWN;
            return false;
         }
         else
         {
            // Cooldown elapsed: reset streak so system resumes cleanly
            metrics.currentLossStreak = 0;
         }
      }

      m_systemStatus = SYS_STATUS_ACTIVE;
      return true;
   }

   //--- Validate microstructure spread, spread-to-ATR ratio, and candle spike guard
   bool IsMicrostructureSafe(const double execAtr, string &outBlockReason)
   {
      outBlockReason = "";
      m_symInfo.RefreshRates();
      int spreadPts = m_symInfo.Spread();
      double point  = m_symInfo.Point();

      if(spreadPts > MaxSpreadPoints)
      {
         outBlockReason = StringFormat("BLOCK:SPREAD(%d>%d)", spreadPts, MaxSpreadPoints);
         return false;
      }

      if(execAtr > 0.0 && point > 0.0)
      {
         double spreadPrice = (double)spreadPts * point;
         double ratio = spreadPrice / execAtr;
         if(ratio > MaxSpreadToATR_Ratio)
         {
            outBlockReason = StringFormat("BLOCK:SPR/ATR(%.2f>%.2f)", ratio, MaxSpreadToATR_Ratio);
            return false;
         }

         double prevRange = iHigh(m_symbol, Execution_TF, 1) - iLow(m_symbol, Execution_TF, 1);
         if(prevRange > VolatilitySpikeATR_Mult * execAtr)
         {
            outBlockReason = "BLOCK:VOL_SPIKE";
            return false;
         }
      }
      return true;
   }

   //--- Compute dynamic Risk % (Fixed or Clamped Fractional Kelly)
   double ComputeEffectiveRiskPercent(const SPerformanceMetrics &metrics)
   {
      if(RiskMode == RISK_FIXED_PERCENT || metrics.totalTrades < 10 ||
         metrics.winCount <= 0 || metrics.lossCount <= 0 || metrics.grossLoss <= 0.0)
      {
         m_lastActiveRiskPct = MathMin(BaseRiskPercent, MaxRiskPercent);
         return m_lastActiveRiskPct;
      }

      double winProb = (double)metrics.winCount / (double)metrics.totalTrades;
      double avgWin  = metrics.grossProfit / (double)metrics.winCount;
      double avgLoss = MathAbs(metrics.grossLoss) / (double)metrics.lossCount;

      if(avgLoss <= 0.0)
      {
         m_lastActiveRiskPct = MathMin(BaseRiskPercent, MaxRiskPercent);
         return m_lastActiveRiskPct;
      }

      double payoffRatio = avgWin / avgLoss;
      // Full Kelly formula: f* = W - (1 - W) / R
      double fullKellyPct = (winProb - ((1.0 - winProb) / payoffRatio)) * 100.0;
      if(fullKellyPct <= 0.0)
      {
         // Edge temporarily below threshold -> fall back to defensive half-base risk
         m_lastActiveRiskPct = MathMax(0.25, BaseRiskPercent * 0.5);
         return m_lastActiveRiskPct;
      }

      double fracKellyPct = fullKellyPct * KellyFraction;
      m_lastActiveRiskPct = MathMax(0.25, MathMin(MaxRiskPercent, fracKellyPct));
      return m_lastActiveRiskPct;
   }

   //--- Calculate exact broker-normalized & margin-safe Lot Size
   double CalculateOptimalLots(const int direction,
                               const double entryPrice,
                               const double stopLoss,
                               const SPerformanceMetrics &metrics)
   {
      m_symInfo.Refresh();
      m_symInfo.RefreshRates();

      double slDist = MathAbs(entryPrice - stopLoss);
      if(slDist <= 0.0)
         return 0.0;

      double riskPct   = ComputeEffectiveRiskPercent(metrics);
      double equity    = m_account.Equity();
      double riskMoney = equity * (riskPct / 100.0);

      double tickVal   = m_symInfo.TickValue();
      double tickSize  = m_symInfo.TickSize();
      double minVol    = m_symInfo.LotsMin();
      double maxVol    = m_symInfo.LotsMax();
      double volStep   = m_symInfo.LotsStep();

      if(tickVal <= 0.0 || tickSize <= 0.0 || volStep <= 0.0)
         return 0.0;

      // Use broker's exact OrderCalcProfit() for 1.0 lot so non-standard contract/tick sizes
      // (e.g. 3-digit XAUUSD with 10x contract size) never oversize lots by 10x
      ENUM_ORDER_TYPE ordType = (direction > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      double lossPerLot = 0.0;
      double calcProfit = 0.0;
      if(OrderCalcProfit(ordType, m_symbol, 1.0, entryPrice, stopLoss, calcProfit) && calcProfit < 0.0)
         lossPerLot = MathAbs(calcProfit);
      else
         lossPerLot = (slDist / tickSize) * tickVal;

      if(lossPerLot <= 0.0)
         return 0.0;

      double rawLots = riskMoney / lossPerLot;
      double lots    = MathFloor(rawLots / volStep) * volStep;
      lots = MathMax(minVol, MathMin(maxVol, lots));

      // Verify free margin safety via OrderCalcMargin()
      double marginRequired   = 0.0;
      double freeMargin       = m_account.FreeMargin();

      if(OrderCalcMargin(ordType, m_symbol, lots, entryPrice, marginRequired))
      {
         // Cap margin usage at 80% of available FreeMargin
         if(marginRequired > freeMargin * 0.80 && marginRequired > 0.0)
         {
            double scale = (freeMargin * 0.80) / marginRequired;
            lots = MathFloor((lots * scale) / volStep) * volStep;
            if(lots < minVol)
               return 0.0;
         }
      }

      int volDigits = 2;
      if(volStep >= 1.0)       volDigits = 0;
      else if(volStep >= 0.1)  volDigits = 1;
      else if(volStep >= 0.01) volDigits = 2;
      else                     volDigits = 3;

      return NormalizeDouble(lots, volDigits);
   }
};

//+------------------------------------------------------------------+
//| Cross-build compatibility guard for busy-context retcode         |
//+------------------------------------------------------------------+
#ifndef TRADE_RETCODE_CONTEXT_BUSY
   #define TRADE_RETCODE_CONTEXT_BUSY 10024
#endif

//+------------------------------------------------------------------+
//| CLASS 4: CExecutionEngine                                        |
//| Institutional CTrade wrapper with 5-attempt retry loop,          |
//| StopsLevel & FreezeLevel compliance, and SPositionTracker array  |
//+------------------------------------------------------------------+
class CExecutionEngine
{
private:
   string           m_symbol;
   ulong            m_magic;
   ulong            m_deviation;
   CTrade           m_trade;
   CPositionInfo    m_posInfo;
   CSymbolInfo      m_symInfo;
   SPositionTracker m_trackers[];

   bool IsTransientRetcode(const uint retcode) const
   {
      return (retcode == TRADE_RETCODE_REQUOTE       ||
              retcode == TRADE_RETCODE_PRICE_CHANGED ||
              retcode == TRADE_RETCODE_PRICE_OFF     ||
              retcode == TRADE_RETCODE_CONTEXT_BUSY  ||
              retcode == TRADE_RETCODE_TIMEOUT       ||
              retcode == TRADE_RETCODE_CONNECTION);
   }

public:
   CExecutionEngine()
   {
      m_symbol    = _Symbol;
      m_magic     = 888999;
      m_deviation = 15;
   }

   bool Init(const string symbol, const ulong magic, const ulong maxSlippagePts)
   {
      m_symbol    = symbol;
      m_magic     = magic;
      m_deviation = maxSlippagePts;

      if(!m_symInfo.Name(m_symbol))
         return false;
      m_symInfo.Refresh();

      m_trade.SetExpertMagicNumber(m_magic);
      m_trade.SetDeviationInPoints(m_deviation);
      m_trade.SetAsyncMode(false);

      // Select appropriate filling mode supported by symbol
      uint filling = (uint)SymbolInfoInteger(m_symbol, SYMBOL_FILLING_MODE);
      if((filling & SYMBOL_FILLING_FOK) != 0)
         m_trade.SetTypeFilling(ORDER_FILLING_FOK);
      else if((filling & SYMBOL_FILLING_IOC) != 0)
         m_trade.SetTypeFilling(ORDER_FILLING_IOC);
      else
         m_trade.SetTypeFilling(ORDER_FILLING_RETURN);

      ArrayResize(m_trackers, 0);
      ReconcileOpenPositions();
      return true;
   }

   //--- Rebuild tracker state for surviving positions after terminal restart
   void ReconcileOpenPositions()
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(!m_posInfo.SelectByIndex(i))
            continue;
         if(m_posInfo.Symbol() != m_symbol || m_posInfo.Magic() != (long)m_magic)
            continue;

         ulong tkt = m_posInfo.Ticket();
         if(FindTrackerIndex(tkt) >= 0)
            continue;

         SPositionTracker tr;
         tr.Reset();
         tr.ticket          = tkt;
         tr.direction       = (m_posInfo.PositionType() == POSITION_TYPE_BUY) ? 1 : -1;
         tr.entryPrice      = m_posInfo.PriceOpen();
         tr.initialSL       = m_posInfo.StopLoss();
         tr.initialRiskDist = (tr.initialSL > 0.0) ? MathAbs(tr.entryPrice - tr.initialSL)
                                                   : (MinSL_Points * m_symInfo.Point());
         tr.initialVolume   = m_posInfo.Volume();
         tr.tp1Price        = tr.entryPrice + tr.direction * tr.initialRiskDist * TP1_RR;
         tr.tp2Price        = tr.entryPrice + tr.direction * tr.initialRiskDist * TP2_RR;
         tr.tp3Price        = (m_posInfo.TakeProfit() > 0.0) ? m_posInfo.TakeProfit()
                                                             : (tr.entryPrice + tr.direction * tr.initialRiskDist * TP3_RR);
         tr.confluenceScore = MinConfluenceScore;
         tr.openTime        = m_posInfo.Time();
         tr.openBarCount    = 0;
         tr.entryRegime     = REGIME_TRENDING_BULL;

         int n = ArraySize(m_trackers);
         ArrayResize(m_trackers, n + 1);
         m_trackers[n] = tr;
      }
   }

   int GetTrackerCount() const { return ArraySize(m_trackers); }

   int FindTrackerIndex(const ulong ticket) const
   {
      int n = ArraySize(m_trackers);
      for(int i = 0; i < n; i++)
         if(m_trackers[i].ticket == ticket)
            return i;
      return -1;
   }

   bool GetTrackerByTicket(const ulong ticket, SPositionTracker &outTracker) const
   {
      int idx = FindTrackerIndex(ticket);
      if(idx < 0)
         return false;
      outTracker = m_trackers[idx];
      return true;
   }

   bool GetTrackerByIndex(const int idx, SPositionTracker &outTracker) const
   {
      if(idx < 0 || idx >= ArraySize(m_trackers))
         return false;
      outTracker = m_trackers[idx];
      return true;
   }

   void UpdateTrackerAtIndex(const int idx, const SPositionTracker &updated)
   {
      if(idx >= 0 && idx < ArraySize(m_trackers))
         m_trackers[idx] = updated;
   }

   void RemoveTrackerByTicket(const ulong ticket)
   {
      int idx = FindTrackerIndex(ticket);
      if(idx < 0)
         return;
      int n = ArraySize(m_trackers);
      for(int i = idx + 1; i < n; i++)
         m_trackers[i - 1] = m_trackers[i];
      ArrayResize(m_trackers, n - 1);
   }

   void PruneClosedTrackers()
   {
      for(int i = ArraySize(m_trackers) - 1; i >= 0; i--)
      {
         if(!PositionSelectByTicket(m_trackers[i].ticket))
            RemoveTrackerByTicket(m_trackers[i].ticket);
      }
   }

   bool HasActiveSymbolPosition()
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(!m_posInfo.SelectByIndex(i))
            continue;
         if(m_posInfo.Symbol() == m_symbol && m_posInfo.Magic() == (long)m_magic)
            return true;
      }
      return false;
   }

   //--- Validate StopsLevel & FreezeLevel compliance before sending/modifying
   bool ValidateStopsAndFreeze(const int direction,
                               const double currentRefPrice,
                               double &ioStopLoss,
                               double &ioTakeProfit)
   {
      m_symInfo.Refresh();
      m_symInfo.RefreshRates();

      double point       = m_symInfo.Point();
      int    digits      = m_symInfo.Digits();
      int    stopsPts    = (int)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_STOPS_LEVEL);
      int    freezePts   = (int)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_FREEZE_LEVEL);
      double minStopDist = (double)MathMax(stopsPts + 2, freezePts + 2) * point;

      double bid = m_symInfo.Bid();
      double ask = m_symInfo.Ask();

      if(direction > 0)
      {
         // Long position stops validate against Bid
         if(ioStopLoss > 0.0 && (bid - ioStopLoss) < minStopDist)
            ioStopLoss = NormalizeDouble(bid - minStopDist, digits);
         if(ioTakeProfit > 0.0 && (ioTakeProfit - ask) < minStopDist)
            ioTakeProfit = NormalizeDouble(ask + minStopDist, digits);
      }
      else if(direction < 0)
      {
         // Short position stops validate against Ask
         if(ioStopLoss > 0.0 && (ioStopLoss - ask) < minStopDist)
            ioStopLoss = NormalizeDouble(ask + minStopDist, digits);
         if(ioTakeProfit > 0.0 && (bid - ioTakeProfit) < minStopDist)
            ioTakeProfit = NormalizeDouble(bid - minStopDist, digits);
      }

      if(freezePts > 0 && currentRefPrice > 0.0)
      {
         double freezeDist = (double)freezePts * point;
         if(ioStopLoss > 0.0 && MathAbs(currentRefPrice - ioStopLoss) <= freezeDist)
            return false;
         if(ioTakeProfit > 0.0 && MathAbs(currentRefPrice - ioTakeProfit) <= freezeDist)
            return false;
      }
      return true;
   }

   //--- Execute new institutional order with 5-attempt transient fault retry
   bool ExecuteSignal(const STradeSignal &sig,
                      const double lots,
                      const ENUM_MARKET_REGIME entryRegime,
                      ulong &outTicket)
   {
      outTicket = 0;
      if(sig.direction == 0 || lots <= 0.0)
         return false;

      int    digits = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
      string tag    = StringFormat("%s|S%d", TradeComment, sig.confluenceScore);

      for(int attempt = 1; attempt <= 5; attempt++)
      {
         m_symInfo.RefreshRates();
         double execPrice = (sig.direction > 0) ? m_symInfo.Ask() : m_symInfo.Bid();
         double riskDist  = MathAbs(sig.entryPrice - sig.stopLoss);
         double sl        = (sig.direction > 0) ? NormalizeDouble(execPrice - riskDist, digits)
                                                : NormalizeDouble(execPrice + riskDist, digits);
         double tp3       = (sig.direction > 0) ? NormalizeDouble(execPrice + riskDist * TP3_RR, digits)
                                                : NormalizeDouble(execPrice - riskDist * TP3_RR, digits);

         if(!ValidateStopsAndFreeze(sig.direction, execPrice, sl, tp3))
         {
            Sleep(50);
            continue;
         }

         bool ok = false;
         if(sig.direction > 0)
            ok = m_trade.Buy(lots, m_symbol, execPrice, sl, tp3, tag);
         else
            ok = m_trade.Sell(lots, m_symbol, execPrice, sl, tp3, tag);

         uint ret = m_trade.ResultRetcode();
         if(ok && (ret == TRADE_RETCODE_DONE || ret == TRADE_RETCODE_DONE_PARTIAL || ret == TRADE_RETCODE_PLACED))
         {
            // Resolve resulting position ticket
            ulong dealId  = m_trade.ResultDeal();
            ulong orderId = m_trade.ResultOrder();
            ulong posTkt  = orderId;

            if(dealId > 0 && HistoryDealSelect(dealId))
            {
               long posId = HistoryDealGetInteger(dealId, DEAL_POSITION_ID);
               if(posId > 0)
                  posTkt = (ulong)posId;
            }

            // Fallback scan if broker maps position ticket lazily
            if(!PositionSelectByTicket(posTkt))
            {
               for(int p = PositionsTotal() - 1; p >= 0; p--)
               {
                  if(m_posInfo.SelectByIndex(p) &&
                     m_posInfo.Symbol() == m_symbol &&
                     m_posInfo.Magic() == (long)m_magic)
                  {
                     posTkt = m_posInfo.Ticket();
                     break;
                  }
               }
            }

            outTicket = posTkt;
            double actualEntry = (m_trade.ResultPrice() > 0.0) ? m_trade.ResultPrice() : execPrice;

            SPositionTracker tr;
            tr.Reset();
            tr.ticket          = outTicket;
            tr.direction       = sig.direction;
            tr.entryPrice      = actualEntry;
            tr.initialSL       = sl;
            tr.initialRiskDist = MathAbs(actualEntry - sl);
            tr.initialVolume   = lots;
            tr.tp1Price        = NormalizeDouble(actualEntry + sig.direction * tr.initialRiskDist * TP1_RR, digits);
            tr.tp2Price        = NormalizeDouble(actualEntry + sig.direction * tr.initialRiskDist * TP2_RR, digits);
            tr.tp3Price        = tp3;
            tr.confluenceScore = sig.confluenceScore;
            tr.tp1Hit          = false;
            tr.tp2Hit          = false;
            tr.stagnationApplied = false;
            tr.openTime        = TimeCurrent();
            tr.openBarCount    = 0;
            tr.entryRegime     = entryRegime;

            int n = ArraySize(m_trackers);
            ArrayResize(m_trackers, n + 1);
            m_trackers[n] = tr;
            return true;
         }

         if(IsTransientRetcode(ret))
         {
            Sleep(75 * attempt);
            continue;
         }
         else
         {
            PrintFormat("[CExecutionEngine] Order rejected (attempt %d, retcode=%u: %s)",
                        attempt, ret, m_trade.ResultRetcodeDescription());
            return false;
         }
      }
      return false;
   }

   //--- Modify Position SL/TP with 5-attempt retry & freeze-level validation
   bool ModifyPositionStops(const ulong ticket, const int direction, double newSL, double newTP)
   {
      if(!PositionSelectByTicket(ticket))
         return false;

      int    digits = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
      double curSL  = PositionGetDouble(POSITION_SL);
      double curTP  = PositionGetDouble(POSITION_TP);
      double point  = SymbolInfoDouble(m_symbol, SYMBOL_POINT);

      newSL = (newSL > 0.0) ? NormalizeDouble(newSL, digits) : curSL;
      newTP = (newTP > 0.0) ? NormalizeDouble(newTP, digits) : curTP;

      if(MathAbs(newSL - curSL) < point * 0.5 && MathAbs(newTP - curTP) < point * 0.5)
         return true;

      for(int attempt = 1; attempt <= 5; attempt++)
      {
         m_symInfo.RefreshRates();
         double refPrice = (direction > 0) ? m_symInfo.Bid() : m_symInfo.Ask();
         double modSL    = newSL;
         double modTP    = newTP;

         if(!ValidateStopsAndFreeze(direction, refPrice, modSL, modTP))
            return false;

         if(m_trade.PositionModify(ticket, modSL, modTP))
            return true;

         uint ret = m_trade.ResultRetcode();
         if(IsTransientRetcode(ret))
         {
            Sleep(60 * attempt);
            continue;
         }
         break;
      }
      return false;
   }

   //--- Partial position close with volume normalization & 5-attempt retry
   bool ClosePartialPosition(const ulong ticket, double closeVolume)
   {
      if(!PositionSelectByTicket(ticket))
         return false;

      double curVol  = PositionGetDouble(POSITION_VOLUME);
      double minVol  = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
      double volStep = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
      if(volStep <= 0.0) volStep = 0.01;

      closeVolume = MathFloor(closeVolume / volStep) * volStep;
      if(closeVolume < minVol)
         return false;

      // Ensure remaining volume does not violate broker minimum lot
      if((curVol - closeVolume) < minVol && (curVol - closeVolume) > 0.000001)
         closeVolume = MathFloor((curVol - minVol) / volStep) * volStep;

      if(closeVolume < minVol)
         return false;

      int volDigits = (volStep >= 0.1) ? 1 : ((volStep >= 0.01) ? 2 : 3);
      closeVolume = NormalizeDouble(closeVolume, volDigits);

      for(int attempt = 1; attempt <= 5; attempt++)
      {
         if(m_trade.PositionClosePartial(ticket, closeVolume, m_deviation))
            return true;

         uint ret = m_trade.ResultRetcode();
         if(IsTransientRetcode(ret))
         {
            Sleep(60 * attempt);
            continue;
         }
         break;
      }
      return false;
   }

   //--- Emergency / Weekend flatten all positions owned by this EA
   void CloseAllPositions(const string reason)
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(!m_posInfo.SelectByIndex(i))
            continue;
         if(m_posInfo.Symbol() != m_symbol || m_posInfo.Magic() != (long)m_magic)
            continue;

         ulong tkt = m_posInfo.Ticket();
         for(int attempt = 1; attempt <= 5; attempt++)
         {
            if(m_trade.PositionClose(tkt, m_deviation))
            {
               PrintFormat("[CExecutionEngine] Closed position #%I64u (%s)", tkt, reason);
               break;
            }
            if(!IsTransientRetcode(m_trade.ResultRetcode()))
               break;
            Sleep(60 * attempt);
         }
      }
      PruneClosedTrackers();
   }
};

//+------------------------------------------------------------------+
//| CLASS 5: CTradeManagementEngine (3-Tier High-RR Scaling)         |
//| Tick-level TP1 (40% + BE), TP2 (40% + 1.2R lock), TP3 ATR        |
//| Chandelier Runner (20%), Time-Based Stagnation, & Friday Flatten |
//+------------------------------------------------------------------+
class CTradeManagementEngine
{
private:
   string m_symbol;

public:
   CTradeManagementEngine()
   {
      m_symbol = _Symbol;
   }

   void Init(const string symbol)
   {
      m_symbol = symbol;
   }

   string GetActiveRunnerSummary(const CExecutionEngine &exec) const
   {
      int count = exec.GetTrackerCount();
      if(count == 0)
         return "FLAT [NO ACTIVE POSITION]";

      SPositionTracker tr;
      if(!exec.GetTrackerByIndex(0, tr))
         return "FLAT";

      if(tr.tp2Hit) return StringFormat("#%I64u RUNNER [TP2 HIT | CHANDELIER TRAIL]", tr.ticket);
      if(tr.tp1Hit) return StringFormat("#%I64u RISK-FREE [TP1 HIT | BE LOCKED]", tr.ticket);
      return StringFormat("#%I64u TIER-1 ACTIVE [BARS:%d]", tr.ticket, tr.openBarCount);
   }

   void ManageOpenPositions(CExecutionEngine &exec, const double currentAtr)
   {
      exec.PruneClosedTrackers();

      // Friday Weekend Flatten Check
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      if(dt.day_of_week == 5 && dt.hour >= FridayCloseHour)
      {
         if(exec.HasActiveSymbolPosition())
            exec.CloseAllPositions("FridayCloseHour Weekend Flatten");
         return;
      }

      double point     = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      int    digits    = (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS);
      int    spreadPts = (int)SymbolInfoInteger(m_symbol, SYMBOL_SPREAD);
      double bid       = SymbolInfoDouble(m_symbol, SYMBOL_BID);
      double ask       = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
      int    barSec    = PeriodSeconds(Execution_TF);
      if(barSec <= 0) barSec = 60;

      int totalTrackers = exec.GetTrackerCount();
      for(int i = totalTrackers - 1; i >= 0; i--)
      {
         SPositionTracker tr;
         if(!exec.GetTrackerByIndex(i, tr))
            continue;

         if(!PositionSelectByTicket(tr.ticket))
         {
            exec.RemoveTrackerByTicket(tr.ticket);
            continue;
         }

         double curSL      = PositionGetDouble(POSITION_SL);
         double curTP      = PositionGetDouble(POSITION_TP);
         double curVol     = PositionGetDouble(POSITION_VOLUME);
         double mktPrice   = (tr.direction > 0) ? bid : ask;
         double signedMove = (tr.direction > 0) ? (mktPrice - tr.entryPrice) : (tr.entryPrice - mktPrice);
         double currentRR  = (tr.initialRiskDist > 0.0) ? (signedMove / tr.initialRiskDist) : 0.0;

         tr.openBarCount = (int)((TimeCurrent() - tr.openTime) / barSec);

         // --- TIER 1: Reach TP1_RR -> Close TP1_ClosePct (40%) & Move SL to BE + Spread + 2 pts ---
         if(!tr.tp1Hit && currentRR >= TP1_RR)
         {
            double volToClose = tr.initialVolume * (TP1_ClosePct / 100.0);
            exec.ClosePartialPosition(tr.ticket, volToClose);

            double beOffset = (double)(spreadPts + 2) * point;
            double beSL     = (tr.direction > 0) ? NormalizeDouble(tr.entryPrice + beOffset, digits)
                                                 : NormalizeDouble(tr.entryPrice - beOffset, digits);

            bool improveSL = (tr.direction > 0) ? (beSL > curSL) : (curSL == 0.0 || beSL < curSL);
            if(improveSL)
               exec.ModifyPositionStops(tr.ticket, tr.direction, beSL, curTP);

            tr.tp1Hit = true;
            exec.UpdateTrackerAtIndex(i, tr);
            continue;
         }

         // --- TIER 2: Reach TP2_RR -> Close TP2_ClosePct (40%) & Lock SL at +1.2R ---
         if(tr.tp1Hit && !tr.tp2Hit && currentRR >= TP2_RR)
         {
            double volToClose = tr.initialVolume * (TP2_ClosePct / 100.0);
            exec.ClosePartialPosition(tr.ticket, volToClose);

            double lockDist = tr.initialRiskDist * 1.2;
            double lockSL   = (tr.direction > 0) ? NormalizeDouble(tr.entryPrice + lockDist, digits)
                                                 : NormalizeDouble(tr.entryPrice - lockDist, digits);

            bool improveSL = (tr.direction > 0) ? (lockSL > curSL) : (curSL == 0.0 || lockSL < curSL);
            if(improveSL)
               exec.ModifyPositionStops(tr.ticket, tr.direction, lockSL, curTP);

            tr.tp2Hit = true;
            exec.UpdateTrackerAtIndex(i, tr);
            continue;
         }

         // --- TIER 3 RUNNER: ATR Chandelier Trailing Stop once TrailActivationRR reached ---
         if(currentRR >= TrailActivationRR && currentAtr > 0.0)
         {
            double chandelierDist = TrailStepATR * currentAtr;
            if(tr.direction > 0)
            {
               double highestHigh = MathMax(iHigh(m_symbol, Execution_TF, 0), iHigh(m_symbol, Execution_TF, 1));
               double trailSL     = NormalizeDouble(highestHigh - chandelierDist, digits);
               if(trailSL > curSL && trailSL < bid)
                  exec.ModifyPositionStops(tr.ticket, tr.direction, trailSL, curTP);
            }
            else
            {
               double lowestLow = MathMin(iLow(m_symbol, Execution_TF, 0), iLow(m_symbol, Execution_TF, 1));
               double trailSL   = NormalizeDouble(lowestLow + chandelierDist, digits);
               if((curSL == 0.0 || trailSL < curSL) && trailSL > ask)
                  exec.ModifyPositionStops(tr.ticket, tr.direction, trailSL, curTP);
            }
         }

         // --- TIME-BASED STAGNATION EXIT: Fails to reach +0.5R within MaxTradeDurationBars ---
         if(!tr.tp1Hit && !tr.stagnationApplied &&
            tr.openBarCount >= MaxTradeDurationBars && currentRR < 0.5)
         {
            double cutVol = curVol * 0.50;
            bool closedHalf = exec.ClosePartialPosition(tr.ticket, cutVol);

            // Tighten remaining stop loss to 0.40R to cap stagnant exposure
            double tightDist = tr.initialRiskDist * 0.40;
            double tightSL   = (tr.direction > 0) ? NormalizeDouble(tr.entryPrice - tightDist, digits)
                                                  : NormalizeDouble(tr.entryPrice + tightDist, digits);

            bool canTighten = (tr.direction > 0) ? (tightSL > curSL && tightSL < bid)
                                                 : ((curSL == 0.0 || tightSL < curSL) && tightSL > ask);
            if(canTighten || closedHalf)
               exec.ModifyPositionStops(tr.ticket, tr.direction, tightSL, curTP);

            tr.stagnationApplied = true;
            exec.UpdateTrackerAtIndex(i, tr);
         }
         else
         {
            exec.UpdateTrackerAtIndex(i, tr);
         }
      }
   }
};

//+------------------------------------------------------------------+
//| CLASS 6: CQuantDashboardHUD                                      |
//| Flicker-free Institutional Dark Cyber HUD on Chart               |
//+------------------------------------------------------------------+
class CQuantDashboardHUD
{
private:
   long   m_chartId;
   string m_prefix;
   ulong  m_lastRenderMs;

   void UpsertRect(const string name,
                   const int x,
                   const int y,
                   const int w,
                   const int h,
                   const color bgCol,
                   const color borderCol)
   {
      string fullName = m_prefix + name;
      if(ObjectFind(m_chartId, fullName) < 0)
      {
         ObjectCreate(m_chartId, fullName, OBJ_RECTANGLE_LABEL, 0, 0, 0);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_BACK, false);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_HIDDEN, true);
      }
      ObjectSetInteger(m_chartId, fullName, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(m_chartId, fullName, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(m_chartId, fullName, OBJPROP_XSIZE, w);
      ObjectSetInteger(m_chartId, fullName, OBJPROP_YSIZE, h);
      ObjectSetInteger(m_chartId, fullName, OBJPROP_BGCOLOR, bgCol);
      ObjectSetInteger(m_chartId, fullName, OBJPROP_COLOR, borderCol);
   }

   void UpsertLabel(const string name,
                    const int x,
                    const int y,
                    const string text,
                    const color clr,
                    const int fontSize = 8,
                    const string fontName = "Consolas")
   {
      string fullName = m_prefix + name;
      if(ObjectFind(m_chartId, fullName) < 0)
      {
         ObjectCreate(m_chartId, fullName, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chartId, fullName, OBJPROP_HIDDEN, true);
         ObjectSetString(m_chartId,  fullName, OBJPROP_FONT, fontName);
      }
      if(ObjectGetInteger(m_chartId, fullName, OBJPROP_XDISTANCE) != x)
         ObjectSetInteger(m_chartId, fullName, OBJPROP_XDISTANCE, x);
      if(ObjectGetInteger(m_chartId, fullName, OBJPROP_YDISTANCE) != y)
         ObjectSetInteger(m_chartId, fullName, OBJPROP_YDISTANCE, y);
      if(ObjectGetInteger(m_chartId, fullName, OBJPROP_FONTSIZE) != fontSize)
         ObjectSetInteger(m_chartId, fullName, OBJPROP_FONTSIZE, fontSize);
      if((color)ObjectGetInteger(m_chartId, fullName, OBJPROP_COLOR) != clr)
         ObjectSetInteger(m_chartId, fullName, OBJPROP_COLOR, clr);
      if(ObjectGetString(m_chartId, fullName, OBJPROP_TEXT) != text)
         ObjectSetString(m_chartId, fullName, OBJPROP_TEXT, text);
   }

public:
   CQuantDashboardHUD()
   {
      m_chartId      = 0;
      m_prefix       = "QSMC_HUD_";
      m_lastRenderMs = 0;
   }

   void Init(const long chartId, const ulong magic)
   {
      m_chartId = chartId;
      m_prefix  = StringFormat("QSMC_%I64u_", magic);
      UpsertRect("BG_MAIN",   14, 22, 390, 342, C'13,17,23',  C'0,245,212');
      UpsertRect("BG_HEADER", 14, 22, 390, 28,  C'22,27,34',  C'0,245,212');
      ChartRedraw(m_chartId);
   }

   void Render(const ENUM_SYSTEM_STATUS sysStatus,
               const ENUM_MARKET_REGIME regime,
               const ENUM_SESSION_TYPE session,
               const double ticksPerSec,
               const STradeSignal &lastSig,
               const SPerformanceMetrics &metrics,
               const double currentDDPct,
               const double dailyPnLPct,
               const double activeRiskPct,
               const string runnerStatus,
               const bool forceRedraw = false)
   {
      ulong nowMs = GetTickCount64();
      if(!forceRedraw && (nowMs - m_lastRenderMs) < 250)
         return;
      m_lastRenderMs = nowMs;

      int    spreadPts = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
      double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
      double equity    = AccountInfoDouble(ACCOUNT_EQUITY);

      double winRate   = (metrics.totalTrades > 0)
                         ? ((double)metrics.winCount / (double)metrics.totalTrades * 100.0) : 0.0;
      double profFact  = (MathAbs(metrics.grossLoss) > 0.0)
                         ? (metrics.grossProfit / MathAbs(metrics.grossLoss)) : 0.0;
      double avgRR     = (metrics.totalTrades > 0)
                         ? (metrics.cumulativeRR / (double)metrics.totalTrades) : 0.0;

      color stCol = C'0,245,212';
      if(sysStatus == SYS_STATUS_COOLDOWN || sysStatus == SYS_STATUS_PAUSED_DAY) stCol = C'255,209,102';
      else if(sysStatus == SYS_STATUS_HALTED_DD)                                 stCol = C'255,77,109';

      UpsertLabel("TITLE",   24, 28, "QUANTSMC INSTITUTIONAL HFT SCALPER v4.0", C'0,245,212', 9);
      UpsertLabel("STATUS",  24, 58, StringFormat("STATUS   : %s", StatusToString(sysStatus)), stCol, 8);
      UpsertLabel("REGIME",  24, 76, StringFormat("REGIME   : %-16s | %s", RegimeToString(regime), SessionToString(session)), C'201,209,217', 8);
      UpsertLabel("MICRO",   24, 94, StringFormat("SPREAD   : %2d pts           | VELOCITY : %.2f t/s", spreadPts, ticksPerSec), C'139,148,158', 8);

      UpsertLabel("SEP1",    24, 112, "---------------- SMC CONFLUENCE MATRIX ----------------", C'123,44,191', 8);
      string chkHTF   = lastSig.htfBiasAligned    ? "[✓]" : "[✗]";
      string chkSwp   = lastSig.liquiditySwept    ? "[✓]" : "[✗]";
      string chkFvg   = lastSig.fvgOrObAligned    ? "[✓]" : "[✗]";
      string chkEq    = lastSig.discountPremiumOk ? "[✓]" : "[✗]";
      string chkMss   = lastSig.mssConfirmed      ? "[✓]" : "[✗]";

      UpsertLabel("SMC1",    24, 130, StringFormat("%s HTF Bias   %s Liq Sweep   %s FVG/OB", chkHTF, chkSwp, chkFvg), C'201,209,217', 8);
      UpsertLabel("SMC2",    24, 148, StringFormat("%s Eq 50%%     %s MSS Shift   SCORE: %d / %d", chkEq, chkMss, lastSig.confluenceScore, MinConfluenceScore),
                  (lastSig.confluenceScore >= MinConfluenceScore) ? C'0,245,212' : C'255,209,102', 8);

      UpsertLabel("SEP2",    24, 168, "---------------- CAPITAL & CIRCUIT GUARD --------------", C'123,44,191', 8);
      UpsertLabel("CAP1",    24, 186, StringFormat("BALANCE  : $%9.2f   | EQUITY : $%9.2f", balance, equity), C'201,209,217', 8);
      UpsertLabel("CAP2",    24, 204, StringFormat("PEAK HWM : $%9.2f   | DD     : %5.2f%% / %.1f%%", metrics.peakEquity, currentDDPct, MaxTotalDrawdownPercent),
                  (currentDDPct >= MaxTotalDrawdownPercent * 0.75) ? C'255,77,109' : C'0,245,212', 8);
      UpsertLabel("CAP3",    24, 222, StringFormat("DAILY PL : %+6.2f%%       | RISK   : %.2f%% (%s)",
                  dailyPnLPct, activeRiskPct, (RiskMode == RISK_FRACTIONAL_KELLY) ? "KELLY" : "FIXED"),
                  (dailyPnLPct >= 0.0) ? C'0,245,212' : C'255,77,109', 8);

      UpsertLabel("SEP3",    24, 242, "---------------- LIVE TELEMETRY & RUNNER --------------", C'123,44,191', 8);
      UpsertLabel("PERF1",   24, 260, StringFormat("TRADES   : %3d (W:%d/L:%d) | WINRATE: %5.1f%%",
                  metrics.totalTrades, metrics.winCount, metrics.lossCount, winRate), C'201,209,217', 8);
      UpsertLabel("PERF2",   24, 278, StringFormat("PF       : %5.2f          | AVG RR : %+5.2fR", profFact, avgRR), C'201,209,217', 8);
      UpsertLabel("PERF3",   24, 296, StringFormat("L-STREAK : %d / %d          | DAY TRD: %d / %d",
                  metrics.currentLossStreak, MaxConsecutiveLosses, metrics.dailyTradesCount, MaxDailyTrades), C'139,148,158', 8);
      UpsertLabel("RUNNER",  24, 318, StringFormat("POS      : %s", runnerStatus), C'0,245,212', 8);

      ChartRedraw(m_chartId);
   }

   void Destroy()
   {
      ObjectsDeleteAll(m_chartId, m_prefix);
      ChartRedraw(m_chartId);
   }
};

//+------------------------------------------------------------------+
//| CLASS 7: CTradeJournalLogger                                     |
//| Institutional CSV Audit Trail in MQL5\Files\                     |
//+------------------------------------------------------------------+
class CTradeJournalLogger
{
private:
   string m_fileName;

public:
   CTradeJournalLogger()
   {
      m_fileName = "QuantSMC_Scalper_Journal.csv";
   }

   bool Init(const string symbol, const ulong magic)
   {
      m_fileName = StringFormat("QuantSMC_Journal_%s_%I64u.csv", symbol, magic);
      int handle = FileOpen(m_fileName, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE, ',');
      if(handle == INVALID_HANDLE)
      {
         PrintFormat("[CTradeJournalLogger] ERROR: Cannot open %s (err=%d)", m_fileName, GetLastError());
         return false;
      }
      if(FileSize(handle) == 0)
      {
         FileWrite(handle,
                   "TradeTime",
                   "Symbol",
                   "Direction",
                   "ConfluenceScore",
                   "Entry",
                   "SL",
                   "Exit",
                   "LotSize",
                   "Profit",
                   "RR_Achieved",
                   "DrawdownAtExit",
                   "Regime");
      }
      FileClose(handle);
      return true;
   }

   void LogClosedDeal(const datetime tradeTime,
                      const string symbol,
                      const int direction,
                      const int confluenceScore,
                      const double entryPrice,
                      const double stopLoss,
                      const double exitPrice,
                      const double lotSize,
                      const double netProfit,
                      const double rrAchieved,
                      const double ddAtExitPct,
                      const ENUM_MARKET_REGIME regime)
   {
      int handle = FileOpen(m_fileName, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE, ',');
      if(handle == INVALID_HANDLE)
         return;

      FileSeek(handle, 0, SEEK_END);
      int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
      string dirStr = (direction > 0) ? "LONG" : "SHORT";

      FileWrite(handle,
                TimeToString(tradeTime, TIME_DATE | TIME_SECONDS),
                symbol,
                dirStr,
                IntegerToString(confluenceScore),
                DoubleToString(entryPrice, digits),
                DoubleToString(stopLoss, digits),
                DoubleToString(exitPrice, digits),
                DoubleToString(lotSize, 2),
                DoubleToString(netProfit, 2),
                DoubleToString(rrAchieved, 2),
                DoubleToString(ddAtExitPct, 2),
                RegimeToString(regime));

      FileClose(handle);
   }
};

//+------------------------------------------------------------------+
//| MODULE 3: GLOBAL INSTANCES & MAIN EVENT HANDLERS                 |
//+------------------------------------------------------------------+
CMarketRegimeEngine       *g_regimeEngine = NULL;
CInstitutionalPriceAction *g_priceAction  = NULL;
CRiskAndCapitalManager    *g_riskManager  = NULL;
CExecutionEngine          *g_execEngine   = NULL;
CTradeManagementEngine    *g_tradeManager = NULL;
CQuantDashboardHUD        *g_hud          = NULL;
CTradeJournalLogger       *g_logger       = NULL;
string                     g_lastBlockReason = "";

SPerformanceMetrics        g_metrics;
datetime                   g_lastExecBarTime = 0;

//+------------------------------------------------------------------+
//| Detect new bar open on Execution_TF                              |
//+------------------------------------------------------------------+
bool IsNewExecutionBar()
{
   datetime barTime = iTime(_Symbol, Execution_TF, 0);
   if(barTime == 0 || barTime == g_lastExecBarTime)
      return false;
   g_lastExecBarTime = barTime;
   return true;
}

//+------------------------------------------------------------------+
//| Safely free all dynamically allocated OOP engine instances       |
//+------------------------------------------------------------------+
void CleanupEngines()
{
   if(CheckPointer(g_hud) == POINTER_DYNAMIC)
   {
      g_hud.Destroy();
      delete g_hud;
      g_hud = NULL;
   }
   if(CheckPointer(g_regimeEngine) == POINTER_DYNAMIC) { delete g_regimeEngine; g_regimeEngine = NULL; }
   if(CheckPointer(g_priceAction)  == POINTER_DYNAMIC) { delete g_priceAction;  g_priceAction  = NULL; }
   if(CheckPointer(g_riskManager)  == POINTER_DYNAMIC) { delete g_riskManager;  g_riskManager  = NULL; }
   if(CheckPointer(g_execEngine)   == POINTER_DYNAMIC) { delete g_execEngine;   g_execEngine   = NULL; }
   if(CheckPointer(g_tradeManager) == POINTER_DYNAMIC) { delete g_tradeManager; g_tradeManager = NULL; }
   if(CheckPointer(g_logger)       == POINTER_DYNAMIC) { delete g_logger;       g_logger       = NULL; }
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!SymbolSelect(_Symbol, true))
   {
      Print("[OnInit] ERROR: Failed to select symbol ", _Symbol);
      return(INIT_FAILED);
   }

   if(MinSL_Points <= 0 || MaxSL_Points < MinSL_Points || BaseRiskPercent <= 0.0)
   {
      Print("[OnInit] ERROR: Invalid risk or stop-loss input configuration.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   g_regimeEngine = new CMarketRegimeEngine();
   g_priceAction  = new CInstitutionalPriceAction();
   g_riskManager  = new CRiskAndCapitalManager();
   g_execEngine   = new CExecutionEngine();
   g_tradeManager = new CTradeManagementEngine();
   g_hud          = new CQuantDashboardHUD();
   g_logger       = new CTradeJournalLogger();

   if(!g_regimeEngine.Init(_Symbol, Macro_TF, Structure_TF, Execution_TF, EMA_Macro, EMA_Fast, EMA_Slow, ADX_Period) ||
      !g_priceAction.Init(_Symbol, Execution_TF, Structure_TF, RSI_Period, EMA_Fast, EMA_Slow) ||
      !g_riskManager.Init(_Symbol, MagicNumber, g_metrics) ||
      !g_execEngine.Init(_Symbol, MagicNumber, MaxSlippagePoints) ||
      !g_logger.Init(_Symbol, MagicNumber))
   {
      CleanupEngines();
      return(INIT_FAILED);
   }

   g_tradeManager.Init(_Symbol);
   g_hud.Init(ChartID(), MagicNumber);

   STradeSignal emptySig;
   emptySig.Reset();
   bool kzOk = false;
   ENUM_SESSION_TYPE sess = g_regimeEngine.EvaluateSession(kzOk);
   g_hud.Render(g_riskManager.GetSystemStatus(),
                g_regimeEngine.GetRegime(),
                sess,
                0.0,
                emptySig,
                g_metrics,
                g_riskManager.GetCurrentDrawdownPct(g_metrics),
                g_riskManager.GetDailyPnLPct(g_metrics),
                g_riskManager.GetActiveRiskPct(),
                g_tradeManager.GetActiveRunnerSummary(g_execEngine),
                true);

   PrintFormat("[QuantSMC_Scalper] Initialized on %s | Magic=%I64u | HWM=$%.2f",
               _Symbol, MagicNumber, g_metrics.peakEquity);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(CheckPointer(g_riskManager) == POINTER_DYNAMIC)
      g_riskManager.PersistState(g_metrics);

   CleanupEngines();
   PrintFormat("[QuantSMC_Scalper] Deinitialized (reason=%d).", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if(CheckPointer(g_regimeEngine) == POINTER_INVALID ||
      CheckPointer(g_riskManager)  == POINTER_INVALID ||
      CheckPointer(g_execEngine)   == POINTER_INVALID ||
      CheckPointer(g_tradeManager) == POINTER_INVALID)
      return;

   // 1. Update live tick arrival ring buffer
   g_regimeEngine.OnIncomingTick();
   double execAtr = g_regimeEngine.GetExecutionATR();

   // 2. Enforce tick-level risk & High-Water Mark circuit breakers first
   bool emergencyFlatten = false;
   bool canOpenNewTrades = g_riskManager.CheckCircuitBreakers(g_metrics, emergencyFlatten);

   if(emergencyFlatten)
   {
      g_execEngine.CloseAllPositions("MaxTotalDrawdownPercent Hard Circuit Breaker");
   }

   // 3. Run tick-level 3-Tier Partial Scaling, BE Lock, ATR Chandelier, & Stagnation Engine
   g_tradeManager.ManageOpenPositions(g_execEngine, execAtr);

   // 4. Evaluate new-bar institutional SMC + Microstructure entries
   bool killzoneTradable = false;
   ENUM_SESSION_TYPE session = g_regimeEngine.EvaluateSession(killzoneTradable);

   if(IsNewExecutionBar())
   {
      ENUM_MARKET_REGIME regime = g_regimeEngine.EvaluateRegime();
      int htfBias = g_regimeEngine.GetHTFBias();

      STradeSignal signal;
      bool hasValidSetup = g_priceAction.GenerateSignal(regime, htfBias, signal);

      string microBlock = "";
      bool microSafe    = g_riskManager.IsMicrostructureSafe(execAtr, microBlock);
      bool hasOpenPos   = g_execEngine.HasActiveSymbolPosition();

      if(canOpenNewTrades &&
         killzoneTradable &&
         hasValidSetup &&
         signal.confluenceScore >= MinConfluenceScore &&
         !hasOpenPos &&
         microSafe)
      {
         double lots = g_riskManager.CalculateOptimalLots(signal.direction,
                                                          signal.entryPrice,
                                                          signal.stopLoss,
                                                          g_metrics);
         if(lots > 0.0)
         {
            ulong openedTicket = 0;
            if(g_execEngine.ExecuteSignal(signal, lots, regime, openedTicket))
            {
               g_lastBlockReason = "";
               g_metrics.dailyTradesCount++;
               PrintFormat("[QuantSMC_Scalper] Executed %s | Lots=%.2f | Ticket=#%I64u | %s",
                           (signal.direction > 0) ? "LONG" : "SHORT",
                           lots, openedTicket, signal.setupReason);
            }
            else
            {
               g_lastBlockReason = "BLOCK:ORDER_REJECTED";
            }
         }
         else
         {
            g_lastBlockReason = "BLOCK:LOTS_ZERO(MARGIN/SL)";
            PrintFormat("[QuantSMC_Scalper] %s | Score=%d", g_lastBlockReason, signal.confluenceScore);
         }
      }
      else if(signal.confluenceScore >= MinConfluenceScore && !hasOpenPos)
      {
         string newReason = "";
         if(!canOpenNewTrades)      newReason = "BLOCK:CIRCUIT_GUARD";
         else if(!killzoneTradable) newReason = "BLOCK:OUTSIDE_KILLZONE";
         else if(!hasValidSetup)    newReason = (signal.setupReason != "" && signal.setupReason != "NONE") ? signal.setupReason : "BLOCK:SETUP_INVALID";
         else if(!microSafe)        newReason = microBlock;

         if(newReason != g_lastBlockReason)
         {
            g_lastBlockReason = newReason;
            PrintFormat("[QuantSMC_Scalper] Entry Skipped (Score=%d/%d): %s",
                        signal.confluenceScore, MinConfluenceScore, g_lastBlockReason);
         }
      }
      else if(hasOpenPos)
      {
         g_lastBlockReason = "";
      }
   }

   // 5. Refresh flicker-free Quant HUD
   STradeSignal lastSig;
   g_priceAction.GetLastSignal(lastSig);
   string posSummary = g_tradeManager.GetActiveRunnerSummary(g_execEngine);
   if(!g_execEngine.HasActiveSymbolPosition() && g_lastBlockReason != "")
      posSummary = g_lastBlockReason;

   g_hud.Render(g_riskManager.GetSystemStatus(),
                g_regimeEngine.GetRegime(),
                session,
                g_regimeEngine.GetTicksPerSecond(),
                lastSig,
                g_metrics,
                g_riskManager.GetCurrentDrawdownPct(g_metrics),
                g_riskManager.GetDailyPnLPct(g_metrics),
                g_riskManager.GetActiveRiskPct(),
                posSummary);
}

//+------------------------------------------------------------------+
//| TradeTransaction listener for deal-out metrics, Kelly & CSV log  |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD)
      return;

   ulong dealTicket = trans.deal;
   if(dealTicket == 0 || !HistoryDealSelect(dealTicket))
      return;

   string dealSymbol = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
   long   dealMagic  = HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
   long   dealEntry  = HistoryDealGetInteger(dealTicket, DEAL_ENTRY);

   if(dealSymbol != _Symbol || dealMagic != (long)MagicNumber)
      return;

   if(dealEntry != DEAL_ENTRY_OUT && dealEntry != DEAL_ENTRY_OUT_BY && dealEntry != DEAL_ENTRY_INOUT)
      return;

   double profit     = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
   double commission = HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
   double swap       = HistoryDealGetDouble(dealTicket, DEAL_SWAP);
   double fee        = HistoryDealGetDouble(dealTicket, DEAL_FEE);
   double netPnL     = profit + commission + swap + fee;

   double exitPrice  = HistoryDealGetDouble(dealTicket, DEAL_PRICE);
   double closedLots = HistoryDealGetDouble(dealTicket, DEAL_VOLUME);
   long   dealType   = HistoryDealGetInteger(dealTicket, DEAL_TYPE);
   long   posId      = HistoryDealGetInteger(dealTicket, DEAL_POSITION_ID);
   datetime dealTime = (datetime)HistoryDealGetInteger(dealTicket, DEAL_TIME);

   // Closing a LONG position executes a DEAL_TYPE_SELL; closing a SHORT executes a DEAL_TYPE_BUY
   int closedDir = (dealType == DEAL_TYPE_SELL) ? 1 : -1;

   double entryPrice      = exitPrice;
   double initialSL       = 0.0;
   double riskDist        = 0.0;
   int    confluenceScore = MinConfluenceScore;
   ENUM_MARKET_REGIME reg = (CheckPointer(g_regimeEngine) != POINTER_INVALID)
                            ? g_regimeEngine.GetRegime() : REGIME_RANGING_CHOP;

   SPositionTracker tr;
   if(CheckPointer(g_execEngine) != POINTER_INVALID && g_execEngine.GetTrackerByTicket((ulong)posId, tr))
   {
      entryPrice      = tr.entryPrice;
      initialSL       = tr.initialSL;
      riskDist        = tr.initialRiskDist;
      confluenceScore = tr.confluenceScore;
      reg             = tr.entryRegime;
      closedDir       = tr.direction;
   }
   else if(HistorySelectByPosition(posId))
   {
      int totalDeals = HistoryDealsTotal();
      for(int i = 0; i < totalDeals; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
         {
            entryPrice = HistoryDealGetDouble(d, DEAL_PRICE);
            break;
         }
      }
   }

   double rrAchieved = 0.0;
   if(riskDist > 0.0)
   {
      double signedMove = (closedDir > 0) ? (exitPrice - entryPrice) : (entryPrice - exitPrice);
      rrAchieved = signedMove / riskDist;
   }

   // Update rolling performance metrics for Fractional Kelly & Cooldown engine
   g_metrics.totalTrades++;
   g_metrics.cumulativeRR += rrAchieved;

   if(netPnL >= 0.0)
   {
      g_metrics.winCount++;
      g_metrics.grossProfit += netPnL;
      g_metrics.currentLossStreak = 0;
   }
   else
   {
      g_metrics.lossCount++;
      g_metrics.grossLoss += MathAbs(netPnL);
      g_metrics.currentLossStreak++;
      g_metrics.lastLossTime = dealTime;
   }

   double ddAtExit = 0.0;
   if(CheckPointer(g_riskManager) != POINTER_INVALID)
   {
      ddAtExit = g_riskManager.GetCurrentDrawdownPct(g_metrics);
      g_riskManager.PersistState(g_metrics);
   }

   if(CheckPointer(g_logger) != POINTER_INVALID)
   {
      g_logger.LogClosedDeal(dealTime,
                             _Symbol,
                             closedDir,
                             confluenceScore,
                             entryPrice,
                             initialSL,
                             exitPrice,
                             closedLots,
                             netPnL,
                             rrAchieved,
                             ddAtExit,
                             reg);
   }

   // Remove tracker once position is completely closed
   if(CheckPointer(g_execEngine) != POINTER_INVALID && !PositionSelectByTicket((ulong)posId))
   {
      g_execEngine.RemoveTrackerByTicket((ulong)posId);
   }
}
//+------------------------------------------------------------------+
