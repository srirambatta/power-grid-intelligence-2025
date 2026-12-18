# KPI and DAX reference
The following names and formulas are from the packaged semantic model. The 42 BRD measures are defined, plus report support measures.
| Measure | DAX |
|---|---|
| Avg Daily Cost (Complete Days) | `CALCULATE(AVERAGE(Analysis_Daily[NetCostGBP]), KEEPFILTERS(Analysis_Daily[MissingCostSlots] = 0))` |
| High-Cost Threshold (P95) | `PERCENTILEX.INC(FILTER(ALLSELECTED(Analysis_Daily),Analysis_Daily[MissingCostSlots] = 0),Analysis_Daily[NetCostGBP],0.95)` |
| High-Cost Days | `VAR t = [High-Cost Threshold (P95)] RETURN COUNTROWS(FILTER(Analysis_Daily, Analysis_Daily[MissingCostSlots] = 0 && Analysis_Daily[NetCostGBP] >= t))` |
| Demand 7-Day Avg (MW) | `SELECTEDVALUE(Analysis_Daily[Demand7D_MW])` |
| Complete Cost 7-Day Avg (GBP) | `SELECTEDVALUE(Analysis_Daily[CompleteCost7D_GBP])` |
| Missing Cost Slots | `SUM(Analysis_Daily[MissingCostSlots])` |
| Days at Peak Period | `COUNTROWS(Analysis_Daily)` |
| Complete Day Cost (GBP million) | `IF([Missing Cost Slots] = 0,[Net Cost (GBP million)])` |
| Demand WoW % | `SELECTEDVALUE(Analysis_Weekly[DemandWoW])` |
| Cost WoW % | `SELECTEDVALUE(Analysis_Weekly[CostWoW])` |
| Weekly Avg Demand (MW) | `SELECTEDVALUE(Analysis_Weekly[AvgDemandMW])` |
| Weekly Recorded Cost (GBP million) | `DIVIDE(SELECTEDVALUE(Analysis_Weekly[RecordedCostGBP]),1000000)` |
| Total Balancing Cost | `SUM(Fact_BalancingCost[CostGBP])` |
| Cost Days | `DISTINCTCOUNT(Fact_BalancingCost[Date])` |
| Avg Daily Balancing Cost | `DIVIDE([Total Balancing Cost], [Cost Days])` |
| Category Contribution % | `DIVIDE([Total Balancing Cost], CALCULATE([Total Balancing Cost], REMOVEFILTERS(Dim_CostCategory)))` |
| Gross Cost | `CALCULATE([Total Balancing Cost], KEEPFILTERS(Fact_BalancingCost[CostGBP] > 0))` |
| Credits | `CALCULATE([Total Balancing Cost], KEEPFILTERS(Fact_BalancingCost[CostGBP] < 0))` |
| Avg Cost per Settlement Period | `DIVIDE([Total Balancing Cost], COUNTROWS(SUMMARIZE(Fact_BalancingCost,Fact_BalancingCost[Date],Fact_BalancingCost[Period])))` |
| Cost Data Completeness % | `DIVIDE(COUNTROWS(SUMMARIZE(Fact_BalancingCost,Fact_BalancingCost[Date],Fact_BalancingCost[Period])), SUM(Dim_Date[ExpectedPeriods]))` |
| Net Cost (GBP million) | `DIVIDE([Total Balancing Cost], 1000000)` |
| Gross Cost (GBP million) | `DIVIDE([Gross Cost], 1000000)` |
| Credits (GBP million) | `DIVIDE([Credits], 1000000)` |
| Avg Demand (MW) | `AVERAGE(Fact_Demand[DemandMW])` |
| Max Demand (MW) | `MAX(Fact_Demand[DemandMW])` |
| Min Demand (MW) | `MIN(Fact_Demand[DemandMW])` |
| Avg Daily Peak Load (MW) | `AVERAGEX(VALUES(Dim_Date[Date]), [Max Demand (MW)])` |
| Peak Demand Date | `VAR p = [Max Demand (MW)] RETURN IF(NOT ISBLANK(p), CALCULATE(MIN(Fact_Demand[Date]), KEEPFILTERS(Fact_Demand[DemandMW] = p)))` |
| Peak Demand Period | `VAR p = [Max Demand (MW)] VAR dt = [Peak Demand Date] RETURN IF(NOT ISBLANK(p), CALCULATE(MIN(Fact_Demand[Period]), KEEPFILTERS(Fact_Demand[DemandMW] = p), KEEPFILTERS(Fact_Demand[Date] = dt)))` |
| Weekday Avg Demand (MW) | `CALCULATE([Avg Demand (MW)], KEEPFILTERS(Dim_Date[DayType] = "Weekday"))` |
| Weekend Avg Demand (MW) | `CALCULATE([Avg Demand (MW)], KEEPFILTERS(Dim_Date[DayType] = "Weekend"))` |
| Demand Variation % | `DIVIDE([Weekday Avg Demand (MW)] - [Weekend Avg Demand (MW)], [Weekday Avg Demand (MW)])` |
| Forecast Days Evaluated | `COUNT(Fact_EveningPeakForecast[ErrorMW])` |
| Forecast Bias (MW) | `AVERAGE(Fact_EveningPeakForecast[ErrorMW])` |
| MAE (MW) | `AVERAGE(Fact_EveningPeakForecast[AbsErrorMW])` |
| RMSE (MW) | `SQRT(AVERAGE(Fact_EveningPeakForecast[SquaredError]))` |
| MAPE % | `AVERAGE(Fact_EveningPeakForecast[AbsolutePctError])` |
| Forecast Bias % | `DIVIDE([Forecast Bias (MW)], AVERAGE(Fact_EveningPeakForecast[ActualMW]))` |
| Within Tolerance % | `VAR t = SELECTEDVALUE(Tolerance[Threshold],0.02) RETURN DIVIDE(COUNTROWS(FILTER(Fact_EveningPeakForecast, NOT ISBLANK(Fact_EveningPeakForecast[AbsolutePctError]) && Fact_EveningPeakForecast[AbsolutePctError] <= t)), [Forecast Days Evaluated])` |
| Forecast Evening Peak (MW) | `AVERAGE(Fact_EveningPeakForecast[ForecastMW])` |
| Actual Evening Peak (MW) | `AVERAGE(Fact_EveningPeakForecast[ActualMW])` |
| Reference Hit Rate | `0.90` |
| Total Generation (MWh) | `SUM(Fact_Generation[GenerationMWh])` |
| Renewable Generation (MWh) | `SUM(Fact_Generation[RenewableMWh])` |
| Renewable Share % | `DIVIDE([Renewable Generation (MWh)], [Total Generation (MWh)])` |
| Non-Renewable Share % | `IF(NOT ISBLANK([Renewable Share %]), 1 - [Renewable Share %])` |
| Strict Renewable Share % | `DIVIDE(SUM(Fact_Generation[StrictRenewableMWh]), [Total Generation (MWh)])` |
| Fossil Share % | `DIVIDE(SUM(Fact_Generation[FossilMWh]), [Total Generation (MWh)])` |
| Imports Share % | `DIVIDE(SUM(Fact_Generation[ImportMWh]), [Total Generation (MWh)])` |
| Avg Carbon Intensity (Simple) | `AVERAGE(Fact_Generation[CARBON_INTENSITY])` |
| Avg Carbon Intensity (Weighted) | `DIVIDE(SUM(Fact_Generation[CarbonWeight]), [Total Generation (MWh)])` |
| Max Carbon Intensity | `MAX(Fact_Generation[CARBON_INTENSITY])` |
| Max CI Timestamp | `VAR p = [Max Carbon Intensity] RETURN IF(NOT ISBLANK(p), CALCULATE(MIN(Fact_Generation[StartUTC]), KEEPFILTERS(Fact_Generation[CARBON_INTENSITY] = p)))` |
| Gas Share % | `DIVIDE(SUM(Fact_Generation[GasMWh]), [Total Generation (MWh)])` |
| Generation by Fuel (MWh) | `SUM(Fact_GenerationByFuel[EnergyMWh])` |
| Fuel Contribution % | `DIVIDE([Generation by Fuel (MWh)], [Total Generation (MWh)])` |
| Wind Output (MWh) | `CALCULATE([Generation by Fuel (MWh)], Dim_Fuel[Fuel] IN {"WIND","WIND_EMB"})` |
