WITH T AS (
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
