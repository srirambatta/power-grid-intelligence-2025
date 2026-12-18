# Data dictionary
The grain below applies to each row. Source fields retain NESO definitions; derived labels specify the calculation basis.
| Table | Grain |
|---|---|
| Dim_Date | Calendar day |
| Dim_SettlementPeriod | Settlement period 1–50; clock label is nominal for 48-slot days |
| Dim_CostCategory | One signed cost category |
| Dim_Fuel | One NESO fuel/source category |
| Fact_Demand | One UK date and settlement period |
| Fact_Generation | One aligned UK date and settlement period |
| Fact_GenerationByFuel | One aligned UK date, settlement period and source |
| Fact_BalancingCost | One UK date, settlement period and cost category |
| Fact_EveningPeakForecast | One target date |
| Analysis_Daily | One date, combining separately aggregated facts |
| Analysis_Weekly | One Monday-start week |
| Analysis_HighCostDays | Ranked complete-cost dates; report table is the top ten |
| Analysis_Diagnostics | One correlation comparison |
| Analysis_ForecastWindows | One sensitivity window |
| Analysis_MissingCostSlots | One missing date/period key |
| Analysis_Profile | One original worksheet |

## Dim_Date
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| Year | Year |
| MonthNumber | MonthNumber |
| Month | Month |
| YearMonth | YearMonth |
| WeekStart | Monday starting date |
| DayType | DayType |
| ExpectedPeriods | ExpectedPeriods |

## Dim_SettlementPeriod
| Field | Unit or definition |
|---|---|
| Period | UK settlement-period number |
| PeriodLabel | PeriodLabel |
| NominalClock48 | NominalClock48 |

## Dim_CostCategory
| Field | Unit or definition |
|---|---|
| CostCategory | CostCategory |

## Dim_Fuel
| Field | Unit or definition |
|---|---|
| Fuel | Fuel |
| FuelLabel | FuelLabel |

## Fact_Demand
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| Period | UK settlement-period number |
| StartUTC | UTC timestamp |
| EndUTC | UTC timestamp |
| LocalClock | LocalClock |
| TimeBand | TimeBand |
| DemandMW | MW |
| DemandMWh | MWh; MW × 0.5 hours for half-hour rows |
| TransmissionDemandMW | MW |
| EmbeddedWindMW | MW |
| EmbeddedSolarMW | MW |

## Fact_Generation
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| Period | UK settlement-period number |
| StartUTC | UTC timestamp |
| LocalClock | LocalClock |
| TimeBand | TimeBand |
| GenerationMWh | MWh; MW × 0.5 hours for half-hour rows |
| RenewableMWh | MWh; MW × 0.5 hours for half-hour rows |
| StrictRenewableMWh | MWh; MW × 0.5 hours for half-hour rows |
| FossilMWh | MWh; MW × 0.5 hours for half-hour rows |
| ImportMWh | MWh; MW × 0.5 hours for half-hour rows |
| GasMWh | MWh; MW × 0.5 hours for half-hour rows |
| CARBON_INTENSITY | gCO₂/kWh |
| CarbonWeight | Carbon intensity × supply MWh |

## Fact_GenerationByFuel
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| Period | UK settlement-period number |
| Fuel | Fuel |
| OutputMW | MW |
| EnergyMWh | MWh; MW × 0.5 hours for half-hour rows |

## Fact_BalancingCost
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| Period | UK settlement-period number |
| CostCategory | CostCategory |
| CostGBP | GBP, signed where applicable |

## Fact_EveningPeakForecast
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| IssuedUTC | UTC timestamp |
| ForecastMW | MW |
| ActualMW | MW |
| MatchedSlots | Count |
| ErrorMW | MW |
| AbsErrorMW | MW |
| SquaredError | SquaredError |
| AbsolutePctError | Fraction; format as a percentage |
| ErrorBand | ErrorBand |

## Analysis_Daily
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| DemandSlots | Count |
| AvgDemandMW | MW |
| PeakDemandMW | MW |
| MinDemandMW | MW |
| DemandMWh | MWh; MW × 0.5 hours for half-hour rows |
| PeakPeriod | UK settlement-period number |
| PeakIntervalStart | PeakIntervalStart |
| RecordedCostSlots | Count |
| NetCostGBP | GBP, signed where applicable |
| GenerationMWh | MWh; MW × 0.5 hours for half-hour rows |
| RenewableMWh | MWh; MW × 0.5 hours for half-hour rows |
| StrictRenewableMWh | MWh; MW × 0.5 hours for half-hour rows |
| CarbonArithmetic | gCO₂/kWh |
| CarbonWeight | Carbon intensity × supply MWh |
| GasMWh | MWh; MW × 0.5 hours for half-hour rows |
| ForecastMW | MW |
| ActualMW | MW |
| MatchedSlots | Count |
| ErrorMW | MW |
| AbsErrorMW | MW |
| SquaredError | SquaredError |
| AbsolutePctError | Fraction; format as a percentage |
| ErrorBand | ErrorBand |
| MissingCostSlots | Count |
| CarbonWeighted | gCO₂/kWh |
| RenewableShare | Fraction; format as a percentage |
| GasShare | Fraction; format as a percentage |
| Demand7D_MW | MW |
| RecordedCost7D_GBP | GBP, signed where applicable |
| CompleteCost7D_GBP | GBP, signed where applicable |

## Analysis_Weekly
| Field | Unit or definition |
|---|---|
| WeekStart | Monday starting date |
| Days | Count |
| DemandMWh | MWh; MW × 0.5 hours for half-hour rows |
| Slots | Count |
| RecordedCostGBP | GBP, signed where applicable |
| MissingCostSlots | Count |
| AvgDemandMW | MW |
| CompleteDemandWeek | CompleteDemandWeek |
| CompleteCostWeek | CompleteCostWeek |
| DemandWoW | Fraction; format as a percentage |
| CostWoW | Fraction; format as a percentage |

## Analysis_HighCostDays
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| DemandSlots | Count |
| AvgDemandMW | MW |
| PeakDemandMW | MW |
| MinDemandMW | MW |
| DemandMWh | MWh; MW × 0.5 hours for half-hour rows |
| PeakPeriod | UK settlement-period number |
| PeakIntervalStart | PeakIntervalStart |
| RecordedCostSlots | Count |
| NetCostGBP | GBP, signed where applicable |
| GenerationMWh | MWh; MW × 0.5 hours for half-hour rows |
| RenewableMWh | MWh; MW × 0.5 hours for half-hour rows |
| StrictRenewableMWh | MWh; MW × 0.5 hours for half-hour rows |
| CarbonArithmetic | gCO₂/kWh |
| CarbonWeight | Carbon intensity × supply MWh |
| GasMWh | MWh; MW × 0.5 hours for half-hour rows |
| ForecastMW | MW |
| ActualMW | MW |
| MatchedSlots | Count |
| ErrorMW | MW |
| AbsErrorMW | MW |
| SquaredError | SquaredError |
| AbsolutePctError | Fraction; format as a percentage |
| ErrorBand | ErrorBand |
| MissingCostSlots | Count |
| CarbonWeighted | gCO₂/kWh |
| RenewableShare | Fraction; format as a percentage |
| GasShare | Fraction; format as a percentage |
| Demand7D_MW | MW |
| RecordedCost7D_GBP | GBP, signed where applicable |
| CompleteCost7D_GBP | GBP, signed where applicable |
| HighCostDay | HighCostDay |

## Analysis_Diagnostics
| Field | Unit or definition |
|---|---|
| Comparison | Comparison |
| Days | Count |
| Pearson_r | Pearson r |
| Spearman_r | Spearman r |

## Analysis_ForecastWindows
| Field | Unit or definition |
|---|---|
| Window | Window |
| Days | Count |
| MAE_MW | MW |
| RMSE_MW | MW |
| MAPE_Pct | MAPE Pct |
| Bias_MW | MW |
| Within_2Pct_Pct | Within 2Pct Pct |

## Analysis_MissingCostSlots
| Field | Unit or definition |
|---|---|
| Date | Local calendar date as the reporting key |
| Period | UK settlement-period number |

## Analysis_Profile
| Field | Unit or definition |
|---|---|
| Sheet | Sheet |
| Rows | Count |
| Columns | Count |
| EmptyCells | EmptyCells |
| ExactDuplicateRows | ExactDuplicateRows |
