/* Run in the existing [power grid] database. Only creates BRD-prefixed views.
   Read-only against staging. Requires existing stg tables. */
USE [power grid];
GO
IF SCHEMA_ID('rpt') IS NULL EXEC('CREATE SCHEMA rpt AUTHORIZATION dbo;');
GO
CREATE OR ALTER VIEW rpt.brd_DimDate AS
WITH days AS (
 SELECT a.i + 10*b.i + 100*c.i AS n
 FROM (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) a(i)
 CROSS JOIN (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) b(i)
 CROSS JOIN (VALUES(0),(1),(2),(3)) c(i)
)
SELECT [Date], YEAR([Date]) AS [Year], MONTH([Date]) AS MonthNumber,
       CONVERT(char(7),[Date],120) AS YearMonth,
       DATEADD(day,-(DATEDIFF(day,CONVERT(date,'19000101'),[Date])%7),[Date]) AS WeekStart,
       CASE WHEN DATEDIFF(day,CONVERT(date,'19000101'),[Date])%7 < 5 THEN 'Weekday' ELSE 'Weekend' END AS DayType,
       DATEDIFF(minute,
          SWITCHOFFSET(CAST([Date] AS datetime2) AT TIME ZONE 'GMT Standard Time','+00:00'),
          SWITCHOFFSET(CAST(DATEADD(day,1,[Date]) AS datetime2) AT TIME ZONE 'GMT Standard Time','+00:00'))/30 AS ExpectedSlots
FROM days CROSS APPLY (SELECT DATEADD(day,n,CONVERT(date,'20250101')) AS [Date]) d
WHERE n<365;
GO
CREATE OR ALTER VIEW rpt.brd_DimSettlementPeriod AS
SELECT a.i+10*b.i+1 AS Period
FROM (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) a(i)
CROSS JOIN (VALUES(0),(1),(2),(3),(4)) b(i);
GO
CREATE OR ALTER VIEW rpt.brd_DimCostCategory AS
SELECT Category
FROM (VALUES('Energy Imbalance'),('Frequency Control'),('Positive Reserve'),('Constraints'),('Negative Reserve'),('Other')) v(Category);
GO
CREATE OR ALTER VIEW rpt.brd_DimFuel AS
SELECT Fuel,FuelLabel
FROM (VALUES('GAS','Gas'),('COAL','Coal'),('NUCLEAR','Nuclear'),('WIND','Wind'),('WIND_EMB','Embedded wind'),
 ('HYDRO','Hydro'),('IMPORTS','Imports'),('BIOMASS','Biomass'),('OTHER','Other'),('SOLAR','Solar'),('STORAGE','Storage')) v(Fuel,FuelLabel);
GO
CREATE OR ALTER VIEW rpt.brd_FactDemand AS
SELECT x.[Date], x.Period, x.DemandMW, x.DemandMW*0.5 AS DemandMWh,
       z.StartUTC,
       DATEDIFF(minute,CAST(x.[Date] AS datetime2),
          CAST((DATEADD(minute,30,z.StartUTC) AT TIME ZONE 'UTC') AT TIME ZONE 'GMT Standard Time' AS datetime2)) AS EndMinute,
       TRY_CONVERT(decimal(19,4),s.EMBEDDED_SOLAR_GENERATION) AS EmbeddedSolarMW,
       TRY_CONVERT(decimal(19,4),s.EMBEDDED_WIND_GENERATION) AS EmbeddedWindMW
FROM stg.demand s
CROSS APPLY (SELECT TRY_CONVERT(date,s.SETTLEMENT_DATE) AS [Date], TRY_CONVERT(int,s.SETTLEMENT_PERIOD) AS Period,
             TRY_CONVERT(decimal(19,4),s.ND) AS DemandMW) x
JOIN rpt.brd_DimDate cal ON cal.[Date]=x.[Date]
CROSS APPLY (SELECT DATEADD(minute,(x.Period-1)*30,
     CAST(SWITCHOFFSET(CAST(x.[Date] AS datetime2) AT TIME ZONE 'GMT Standard Time','+00:00') AS datetime2)) AS StartUTC) z
WHERE x.Period BETWEEN 1 AND cal.ExpectedSlots;
GO
CREATE OR ALTER VIEW rpt.brd_FactBalancingCost AS
SELECT TRY_CONVERT(date,b.SETT_DATE) AS [Date],TRY_CONVERT(int,b.SETT_PERIOD) AS Period,
       v.Category,TRY_CONVERT(decimal(28,10),v.CostGBP) AS CostGBP
FROM stg.balancing_costs b
CROSS APPLY (VALUES ('Energy Imbalance',b.Energy_Imbalance),('Frequency Control',b.Frequency_Control),
 ('Positive Reserve',b.Positive_Reserve),('Constraints',b.[Constraints]),('Negative Reserve',b.Negative_Reserve),('Other',b.[Other])) v(Category,CostGBP)
WHERE TRY_CONVERT(date,b.SETT_DATE) >= '20250101' AND TRY_CONVERT(date,b.SETT_DATE) < '20260101';
GO
CREATE OR ALTER VIEW rpt.brd_FactGeneration AS
SELECT d.[Date],d.Period,d.StartUTC,
       TRY_CONVERT(decimal(19,4),g.GENERATION)*0.5 AS GenerationMWh,
       TRY_CONVERT(decimal(19,4),g.RENEWABLE)*0.5 AS RenewableMWh,
       (TRY_CONVERT(decimal(19,4),g.WIND)+TRY_CONVERT(decimal(19,4),g.WIND_EMB)
        +TRY_CONVERT(decimal(19,4),g.SOLAR)+TRY_CONVERT(decimal(19,4),g.HYDRO))*0.5 AS StrictRenewableMWh,
       TRY_CONVERT(decimal(19,4),g.FOSSIL)*0.5 AS FossilMWh,
       TRY_CONVERT(decimal(19,4),g.IMPORTS)*0.5 AS ImportMWh,
       TRY_CONVERT(decimal(19,4),g.GAS)*0.5 AS GasMWh,
       TRY_CONVERT(decimal(19,4),g.CARBON_INTENSITY) AS CarbonIntensity,
       TRY_CONVERT(decimal(19,4),g.CARBON_INTENSITY)*TRY_CONVERT(decimal(19,4),g.GENERATION)*0.5 AS CarbonWeight
FROM stg.generation_mix g
JOIN rpt.brd_FactDemand d ON d.StartUTC=CAST(SWITCHOFFSET(TRY_CONVERT(datetimeoffset(0),g.[DATETIME]),'+00:00') AS datetime2);
GO
CREATE OR ALTER VIEW rpt.brd_FactGenerationByFuel AS
SELECT d.[Date],d.Period,v.Fuel,TRY_CONVERT(decimal(19,4),v.OutputMW) AS OutputMW,
       TRY_CONVERT(decimal(19,4),v.OutputMW)*0.5 AS EnergyMWh
FROM stg.generation_mix g
JOIN rpt.brd_FactDemand d ON d.StartUTC=CAST(SWITCHOFFSET(TRY_CONVERT(datetimeoffset(0),g.[DATETIME]),'+00:00') AS datetime2)
CROSS APPLY (VALUES ('GAS',g.GAS),('COAL',g.COAL),('NUCLEAR',g.NUCLEAR),('WIND',g.WIND),
 ('WIND_EMB',g.WIND_EMB),('HYDRO',g.HYDRO),('IMPORTS',g.IMPORTS),('BIOMASS',g.BIOMASS),
 ('OTHER',g.[OTHER]),('SOLAR',g.SOLAR),('STORAGE',g.STORAGE)) v(Fuel,OutputMW);
GO
CREATE OR ALTER VIEW rpt.brd_FactEveningPeakForecast AS
WITH RawForecast AS (
 SELECT TRY_CONVERT(date,TARGETDATE) AS [Date],
        TRY_CONVERT(datetimeoffset(0),FORECAST_TIMESTAMP) AS IssuedAt,
        TRY_CONVERT(decimal(19,4),FORECASTDEMAND) AS ForecastMW
 FROM stg.demand_forecast
 WHERE F_Point COLLATE Latin1_General_100_BIN2='EM' AND TRY_CONVERT(int,DAYSAHEAD)=1
), Ranked AS (
 SELECT *,ROW_NUMBER() OVER(PARTITION BY [Date] ORDER BY IssuedAt DESC,ForecastMW DESC) AS rn
 FROM RawForecast
 WHERE [Date]>='20250101' AND [Date]<'20260101'
   AND CAST(IssuedAt AT TIME ZONE 'GMT Standard Time' AS date)=DATEADD(day,-1,[Date])
), Actuals AS (
 SELECT [Date],MAX(DemandMW) AS ActualMW,COUNT(DemandMW) AS MatchedSlots
 FROM rpt.brd_FactDemand WHERE EndMinute BETWEEN 1020 AND 1440 GROUP BY [Date]
)
SELECT f.[Date],f.IssuedAt,f.ForecastMW,a.ActualMW,a.MatchedSlots,
       CASE WHEN a.MatchedSlots=15 THEN f.ForecastMW-a.ActualMW END AS ErrorMW,
       CASE WHEN a.MatchedSlots=15 THEN ABS(f.ForecastMW-a.ActualMW) END AS AbsErrorMW,
       CASE WHEN a.MatchedSlots=15 THEN ABS(f.ForecastMW-a.ActualMW)/NULLIF(a.ActualMW,0) END AS AbsolutePctError
FROM Ranked f LEFT JOIN Actuals a ON a.[Date]=f.[Date]
WHERE f.rn=1;
GO
CREATE OR ALTER VIEW rpt.brd_Daily AS
WITH d AS (
 SELECT [Date],COUNT(*) AS DemandSlots,AVG(DemandMW) AS AvgDemandMW,MAX(DemandMW) AS PeakDemandMW,
  MIN(DemandMW) AS MinDemandMW,SUM(DemandMWh) AS DemandMWh
 FROM rpt.brd_FactDemand GROUP BY [Date]
), c AS (
 SELECT [Date],COUNT(DISTINCT CASE WHEN CostGBP IS NOT NULL THEN Period END) AS CostSlots,SUM(CostGBP) AS RecordedCostGBP
 FROM rpt.brd_FactBalancingCost GROUP BY [Date]
), g AS (
 SELECT [Date], SUM(GenerationMWh) AS GenerationMWh,SUM(RenewableMWh) AS RenewableMWh,
 AVG(CarbonIntensity) AS CarbonArithmetic,SUM(CarbonWeight)/NULLIF(SUM(GenerationMWh),0) AS CarbonWeighted
 FROM rpt.brd_FactGeneration GROUP BY [Date]
)
SELECT cal.[Date],cal.WeekStart,cal.YearMonth,cal.DayType,d.DemandSlots,d.AvgDemandMW,d.PeakDemandMW,d.MinDemandMW,
 d.DemandMWh,c.CostSlots,c.RecordedCostGBP,cal.ExpectedSlots-COALESCE(c.CostSlots,0) AS MissingCostSlots,
 g.GenerationMWh,g.RenewableMWh,g.CarbonArithmetic,g.CarbonWeighted,f.ForecastMW,f.ActualMW,f.ErrorMW,f.AbsErrorMW,f.AbsolutePctError
FROM rpt.brd_DimDate cal
LEFT JOIN d ON d.[Date]=cal.[Date] LEFT JOIN c ON c.[Date]=cal.[Date]
LEFT JOIN g ON g.[Date]=cal.[Date] LEFT JOIN rpt.brd_FactEveningPeakForecast f ON f.[Date]=cal.[Date];
GO
