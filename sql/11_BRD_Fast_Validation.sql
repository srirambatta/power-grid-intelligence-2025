/* BRD validation retry: worktables live only in this query session. */
USE [power grid];
SET NOCOUNT ON;
SET LOCK_TIMEOUT 5000;
DROP TABLE IF EXISTS #B_Calendar, #B_Demand, #B_Generation, #B_Cost, #B_Forecast, #B_Day;
SELECT [Date], WeekStart, ExpectedSlots,
 CAST(SWITCHOFFSET(CAST([Date] AS datetime2) AT TIME ZONE 'GMT Standard Time','+00:00') AS datetime2) AS MidnightUtc
INTO #B_Calendar FROM rpt.brd_DimDate;
CREATE UNIQUE CLUSTERED INDEX IX_Calendar ON #B_Calendar([Date]);
SELECT c.[Date], x.Period, x.MW, c.ExpectedSlots,
 DATEADD(minute, (x.Period-1)*30, c.MidnightUtc) AS StartUtc
INTO #B_Demand FROM stg.demand AS s
CROSS APPLY (VALUES(TRY_CONVERT(date,s.SETTLEMENT_DATE),TRY_CONVERT(int,s.SETTLEMENT_PERIOD),TRY_CONVERT(decimal(19,4),s.ND))) AS x([Date],Period,MW)
JOIN #B_Calendar c ON c.[Date]=x.[Date]
WHERE x.Period BETWEEN 1 AND c.ExpectedSlots;
CREATE UNIQUE CLUSTERED INDEX IX_Demand_Utc ON #B_Demand(StartUtc);
CREATE UNIQUE INDEX IX_Demand_Period ON #B_Demand([Date],Period);
SELECT x.StartUtc, CONVERT(float,g.GENERATION) AS GenMW, CONVERT(float,g.RENEWABLE) AS RenMW,
 CONVERT(float,g.CARBON_INTENSITY) AS CI, g.GAS, g.COAL, g.NUCLEAR, g.WIND, g.WIND_EMB,
 g.HYDRO, g.IMPORTS, g.BIOMASS, g.[OTHER], g.SOLAR, g.STORAGE
INTO #B_Generation FROM stg.generation_mix g
CROSS APPLY (VALUES(CAST(SWITCHOFFSET(TRY_CONVERT(datetimeoffset(0),g.[DATETIME]),'+00:00') AS datetime2))) AS x(StartUtc)
WHERE x.StartUtc >= '20250101' AND x.StartUtc < '20260101';
CREATE UNIQUE CLUSTERED INDEX IX_Generation_Utc ON #B_Generation(StartUtc);
SELECT [Date], Period, COUNT_BIG(*) AS CategoryRows, COUNT(CostGBP) AS ValidCategories,
 SUM(CostGBP) AS NetCostGBP
INTO #B_Cost FROM rpt.brd_FactBalancingCost GROUP BY [Date], Period;
CREATE UNIQUE CLUSTERED INDEX IX_Cost_Period ON #B_Cost([Date], Period);
WITH ForecastRows AS (
 SELECT TRY_CONVERT(date,TARGETDATE) AS [Date], TRY_CONVERT(datetimeoffset(0),FORECAST_TIMESTAMP) AS IssuedAt,
 TRY_CONVERT(float,FORECASTDEMAND) AS ForecastMW
 FROM stg.demand_forecast WHERE F_Point COLLATE Latin1_General_100_BIN2='EM' AND TRY_CONVERT(int,DAYSAHEAD)=1
), ForecastRanked AS (
 SELECT *, ROW_NUMBER() OVER(PARTITION BY [Date] ORDER BY IssuedAt DESC,ForecastMW DESC) AS rn
 FROM ForecastRows WHERE [Date] >= '20250101' AND [Date] < '20260101'
 AND CAST(IssuedAt AT TIME ZONE 'GMT Standard Time' AS date)=DATEADD(day,-1,[Date])
), Actual AS (
 SELECT [Date], MAX(MW) AS PeakMW,COUNT(MW) AS MatchedSlots FROM #B_Demand
 WHERE Period BETWEEN ExpectedSlots-14 AND ExpectedSlots GROUP BY [Date]
)
SELECT f.[Date], a.PeakMW AS ActualMW, f.ForecastMW-a.PeakMW AS ErrorMW
INTO #B_Forecast FROM ForecastRanked f JOIN Actual a ON a.[Date]=f.[Date]
WHERE f.rn=1 AND a.MatchedSlots=15 AND f.ForecastMW IS NOT NULL;
SELECT d.[Date], MIN(cal.WeekStart) AS WeekStart, COUNT(*) AS Slots,
 COUNT(c.NetCostGBP) AS CostSlots, SUM(d.MW)*0.5 AS DemandMWh, MAX(d.MW) AS PeakMW,
 SUM(c.NetCostGBP) AS NetCostGBP
INTO #B_Day FROM #B_Demand d JOIN #B_Calendar cal ON cal.[Date]=d.[Date]
LEFT JOIN #B_Cost c ON c.[Date]=d.[Date] AND c.Period=d.Period
GROUP BY d.[Date];
SELECT COUNT(*) AS MatchedGenerationSlots,
 CAST(SUM(g.CI*g.GenMW)/NULLIF(SUM(g.GenMW),0) AS decimal(10,2)) AS WeightedCarbon,
 CAST(AVG(g.CI) AS decimal(10,2)) AS SimpleCarbon,
 CAST(100*SUM(g.RenMW)/NULLIF(SUM(g.GenMW),0) AS decimal(10,2)) AS RenewablePct
FROM #B_Demand d JOIN #B_Generation g ON g.StartUtc=d.StartUtc;
SELECT (SELECT COUNT(*) FROM #B_Demand) AS DemandSlots,
 (SELECT COUNT(*) FROM #B_Generation) AS GenerationSlots,
 COUNT(*) AS FuelRows FROM #B_Demand d JOIN #B_Generation g ON g.StartUtc=d.StartUtc
 CROSS APPLY (VALUES(g.GAS),(g.COAL),(g.NUCLEAR),(g.WIND),(g.WIND_EMB),(g.HYDRO),(g.IMPORTS),(g.BIOMASS),(g.[OTHER]),(g.SOLAR),(g.STORAGE)) f(MW);
SELECT COUNT(*) AS ForecastDays,
 CAST(AVG(ABS(ErrorMW)) AS decimal(10,2)) AS MAE_MW,
 CAST(SQRT(AVG(ErrorMW*ErrorMW)) AS decimal(10,2)) AS RMSE_MW,
 CAST(100*AVG(ABS(ErrorMW)/NULLIF(ActualMW,0)) AS decimal(10,2)) AS MAPE_Pct,
 CAST(AVG(ErrorMW) AS decimal(10,2)) AS Bias_MW FROM #B_Forecast;
SELECT d.[Date],d.Period AS MissingCostPeriod FROM #B_Demand d
LEFT JOIN #B_Cost c ON c.[Date]=d.[Date] AND c.Period=d.Period WHERE c.NetCostGBP IS NULL ORDER BY d.[Date],d.Period;
SELECT TOP (10) d.[Date], CAST(d.NetCostGBP AS decimal(18,2)) AS CompleteDayCostGBP,
 d.PeakMW, CAST(ABS(f.ErrorMW) AS decimal(10,2)) AS AbsErrorMW
FROM #B_Day d LEFT JOIN #B_Forecast f ON f.[Date]=d.[Date] WHERE d.Slots=d.CostSlots
ORDER BY d.NetCostGBP DESC,d.[Date];
WITH W AS (
 SELECT WeekStart,COUNT(*) AS DaysObserved,SUM(Slots-CostSlots) AS MissingCostSlots,
 SUM(DemandMWh)/NULLIF(0.5*SUM(Slots),0) AS AvgDemandMW,SUM(NetCostGBP) AS NetCostGBP
 FROM #B_Day GROUP BY WeekStart
), P AS (
 SELECT *,LAG(DaysObserved) OVER(ORDER BY WeekStart) AS PriorDays,
 LAG(MissingCostSlots) OVER(ORDER BY WeekStart) AS PriorMissing,
 LAG(AvgDemandMW) OVER(ORDER BY WeekStart) AS PriorDemand,
 LAG(NetCostGBP) OVER(ORDER BY WeekStart) AS PriorCost FROM W
), WOW AS (
 SELECT *,CASE WHEN DaysObserved=7 AND PriorDays=7 THEN AvgDemandMW/NULLIF(PriorDemand,0)-1 END AS DemandWoW,
 CASE WHEN DaysObserved=7 AND PriorDays=7 AND MissingCostSlots=0 AND PriorMissing=0
 THEN NetCostGBP/NULLIF(PriorCost,0)-1 END AS CostWoW FROM P
)
SELECT COUNT(*) AS WeeksObserved, SUM(CASE WHEN DaysObserved<7 THEN 1 ELSE 0 END) AS PartialWeeks,
 SUM(CASE WHEN MissingCostSlots>0 THEN 1 ELSE 0 END) AS IncompleteCostWeeks,
 COUNT(DemandWoW) AS ValidDemandChanges, COUNT(CostWoW) AS ValidCostChanges
FROM WOW;