-- Power BI import views for the refreshed final report. Run only against the rebuilt database.
CREATE OR ALTER VIEW rpt.[pbi_Dim_CostCategory] AS SELECT Category AS CostCategory FROM rpt.brd_DimCostCategory;
GO
CREATE OR ALTER VIEW rpt.[pbi_Dim_Date] AS SELECT [Date],[Year],MonthNumber,LEFT(DATENAME(month,[Date]),3) AS [Month],YearMonth,WeekStart,DayType,ExpectedSlots AS ExpectedPeriods FROM rpt.brd_DimDate;
GO
CREATE OR ALTER VIEW rpt.[pbi_Dim_Fuel] AS SELECT Fuel,FuelLabel FROM rpt.brd_DimFuel;
GO
CREATE OR ALTER VIEW rpt.[pbi_Dim_SettlementPeriod] AS SELECT Period,CONCAT('SP',RIGHT(CONCAT('0',Period),2)) AS PeriodLabel,CASE WHEN Period<=48 THEN CONVERT(char(5),DATEADD(minute,(Period-1)*30,CONVERT(datetime2,'19000101')),108) END AS NominalClock48 FROM rpt.brd_DimSettlementPeriod;
GO
CREATE OR ALTER VIEW rpt.[pbi_Fact_BalancingCost] AS SELECT [Date],Period,Category AS CostCategory,CostGBP FROM rpt.brd_FactBalancingCost;
GO
CREATE OR ALTER VIEW rpt.[pbi_Fact_Demand] AS WITH T AS (
 SELECT TRY_CONVERT(date,SETTLEMENT_DATE) AS [Date],TRY_CONVERT(int,SETTLEMENT_PERIOD) AS Period,
  ND AS DemandMW,TSD AS TransmissionDemandMW,EMBEDDED_WIND_GENERATION AS EmbeddedWindMW,EMBEDDED_SOLAR_GENERATION AS EmbeddedSolarMW
 FROM stg.demand
), D AS (
 SELECT t.*, DATEADD(minute,(Period-1)*30,
  CAST(SWITCHOFFSET(CAST(t.[Date] AS datetime2) AT TIME ZONE 'GMT Standard Time','+00:00') AS datetime2)) AS StartUTC
 FROM T t WHERE t.[Date]>='20250101' AND t.[Date]<'20260101' AND Period BETWEEN 1 AND 50
), L AS (
 SELECT *, CAST((StartUTC AT TIME ZONE 'UTC') AT TIME ZONE 'GMT Standard Time' AS datetime2) AS LocalStart FROM D
)
SELECT [Date],Period,StartUTC,DATEADD(minute,30,StartUTC) AS EndUTC,CONVERT(char(5),LocalStart,108) AS LocalClock,
 CASE WHEN DATEPART(hour,LocalStart)<7 THEN 'Overnight' WHEN DATEPART(hour,LocalStart)<10 THEN 'Morning'
 WHEN DATEPART(hour,LocalStart)<16 THEN 'Daytime' WHEN DATEPART(hour,LocalStart)<20 THEN 'Evening' ELSE 'Late Evening' END AS TimeBand,
 DemandMW,TRY_CONVERT(decimal(19,4),DemandMW)*0.5 AS DemandMWh,TransmissionDemandMW,EmbeddedWindMW,EmbeddedSolarMW
FROM L;
GO
CREATE OR ALTER VIEW rpt.[pbi_Fact_EveningPeakForecast] AS SELECT [Date],CAST(SWITCHOFFSET(IssuedAt,'+00:00') AS datetime2) AS IssuedUTC,ForecastMW,ActualMW,MatchedSlots,ErrorMW,AbsErrorMW,CAST(ErrorMW AS float)*ErrorMW AS SquaredError,CAST(AbsErrorMW AS float)/NULLIF(ActualMW,0) AS AbsolutePctError,
CASE WHEN ErrorMW < -500 THEN 'Under by >500 MW' WHEN ErrorMW > 500 THEN 'Over by >500 MW' WHEN ErrorMW IS NOT NULL THEN 'Within 500 MW' END AS ErrorBand
FROM rpt.brd_FactEveningPeakForecast;
GO
CREATE OR ALTER VIEW rpt.[pbi_Fact_Generation] AS WITH T AS (
SELECT CAST(SWITCHOFFSET(TRY_CONVERT(datetimeoffset(0),[DATETIME]),'+00:00') AS datetime2) AS StartUTC, GENERATION,RENEWABLE,FOSSIL,IMPORTS,GAS,WIND,WIND_EMB,SOLAR,HYDRO,COAL,NUCLEAR,BIOMASS,[OTHER],STORAGE,CARBON_INTENSITY
FROM stg.generation_mix
), L AS (
SELECT *,CAST((StartUTC AT TIME ZONE 'UTC') AT TIME ZONE 'GMT Standard Time' AS datetime2) AS LocalStart FROM T
), K AS (
SELECT *,CONVERT(date,LocalStart) AS [Date],CONVERT(char(5),LocalStart,108) AS LocalClock,DATEPART(hour,LocalStart) AS H
FROM L
), P AS (
SELECT *,1+DATEDIFF(minute,CAST(SWITCHOFFSET(CAST([Date] AS datetime2) AT TIME ZONE 'GMT Standard Time','+00:00') AS datetime2),StartUTC)/30 AS Period,
 CASE WHEN H<7 THEN 'Overnight' WHEN H<10 THEN 'Morning' WHEN H<16 THEN 'Daytime' WHEN H<20 THEN 'Evening' ELSE 'Late Evening' END AS TimeBand
FROM K WHERE [Date]>='20250101' AND [Date]<'20260101'
)
SELECT [Date],Period,StartUTC,LocalClock,TimeBand,
TRY_CONVERT(decimal(19,4),GENERATION)*.5 AS GenerationMWh,TRY_CONVERT(decimal(19,4),RENEWABLE)*.5 AS RenewableMWh,
(TRY_CONVERT(decimal(19,4),WIND)+TRY_CONVERT(decimal(19,4),WIND_EMB)+TRY_CONVERT(decimal(19,4),SOLAR)+TRY_CONVERT(decimal(19,4),HYDRO))*.5 AS StrictRenewableMWh,
TRY_CONVERT(decimal(19,4),FOSSIL)*.5 AS FossilMWh,TRY_CONVERT(decimal(19,4),IMPORTS)*.5 AS ImportMWh,TRY_CONVERT(decimal(19,4),GAS)*.5 AS GasMWh,
TRY_CONVERT(decimal(19,4),CARBON_INTENSITY) AS CARBON_INTENSITY,
TRY_CONVERT(decimal(19,4),CARBON_INTENSITY)*TRY_CONVERT(decimal(19,4),GENERATION)*.5 AS CarbonWeight
FROM P;
GO
CREATE OR ALTER VIEW rpt.[pbi_Fact_GenerationByFuel] AS WITH T AS (
SELECT CAST(SWITCHOFFSET(TRY_CONVERT(datetimeoffset(0),[DATETIME]),'+00:00') AS datetime2) AS StartUTC, GENERATION,RENEWABLE,FOSSIL,IMPORTS,GAS,WIND,WIND_EMB,SOLAR,HYDRO,COAL,NUCLEAR,BIOMASS,[OTHER],STORAGE,CARBON_INTENSITY
FROM stg.generation_mix
), L AS (
SELECT *,CAST((StartUTC AT TIME ZONE 'UTC') AT TIME ZONE 'GMT Standard Time' AS datetime2) AS LocalStart FROM T
), K AS (
SELECT *,CONVERT(date,LocalStart) AS [Date],CONVERT(char(5),LocalStart,108) AS LocalClock,DATEPART(hour,LocalStart) AS H
FROM L
), P AS (
SELECT *,1+DATEDIFF(minute,CAST(SWITCHOFFSET(CAST([Date] AS datetime2) AT TIME ZONE 'GMT Standard Time','+00:00') AS datetime2),StartUTC)/30 AS Period,
 CASE WHEN H<7 THEN 'Overnight' WHEN H<10 THEN 'Morning' WHEN H<16 THEN 'Daytime' WHEN H<20 THEN 'Evening' ELSE 'Late Evening' END AS TimeBand
FROM K WHERE [Date]>='20250101' AND [Date]<'20260101'
)
SELECT p.[Date],p.Period,v.Fuel,TRY_CONVERT(decimal(19,4),v.OutputMW) AS OutputMW,TRY_CONVERT(decimal(19,4),v.OutputMW)*.5 AS EnergyMWh
FROM P p CROSS APPLY (VALUES ('GAS',GAS),('COAL',COAL),('NUCLEAR',NUCLEAR),('WIND',WIND),('WIND_EMB',WIND_EMB),('HYDRO',HYDRO),('IMPORTS',IMPORTS),('BIOMASS',BIOMASS),('OTHER',[OTHER]),('SOLAR',SOLAR),('STORAGE',STORAGE)) v(Fuel,OutputMW);
GO
