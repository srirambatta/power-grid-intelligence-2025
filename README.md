# Power Grid Intelligence 2025

An electrical engineering analytics portfolio project covering Great Britain's grid from January through December 2025. It uses 56,787 records across four NESO datasets to examine national demand, day-ahead forecasts, the generation mix, carbon intensity, and grid balancing costs.

## Key findings

| Measure | 2025 result |
|---|---:|
| Peak national demand | 45,924 MW on 9 January |
| Day-ahead evening peak forecast MAE | 598.19 MW across 365 days |
| Average forecast bias (forecast minus actual) | -79.15 MW |
| Renewable share of reported generation | 37.75% |
| Generation-weighted carbon intensity | 129.67 gCO2/kWh |
| Recorded net balancing costs | GBP 2.29 billion |
| Constraints share of recorded net balancing costs | 90.3% |

The forecast comparison uses UK-local half-hours ending 17:00 through 24:00, not the narrower window used in the first progress update. Two missing balancing-cost intervals on 14 October were not treated as zero. Cost figures are recorded totals and do not establish causes or potential savings.

## Workflow

1. **SQL Server:** Load and check the source tables, select the latest prior-day evening forecast, and build reporting views.
2. **Python:** Validate date coverage and data quality, check key metrics, and export analysis tables.
3. **Excel:** Reconcile selected results independently.
4. **Power BI:** Present four data domains in an eight-page report. The demo RLS was tested in Desktop. The report was published privately; public viewing and scheduled refresh are not provided.

## Browse the project

- [SQL scripts](sql/): Reporting views, model imports, validation, and an optional fresh-database setup.
- [Python validation notebook](Power_Grid_BRD_Validation.ipynb) and [data builder](build_brd_data.py).
- [Data dictionary](docs/Data_Dictionary.md) and [KPI and DAX reference](docs/KPI_and_DAX_Reference.md).

## Source data and setup

The original workbook, imported dashboard files and private workspace link are not included. Source data: National Energy System Operator (NESO).

- [Historic Demand Data 2025](https://www.neso.energy/data-portal/historic-demand-data/historic_demand_data_2025)
- [Historic Day-Ahead Demand Forecasts](https://www.neso.energy/data-portal/1-day-ahead-demand-forecast/historic_day_ahead_demand_forecasts)
- [Historic GB Generation Mix](https://www.neso.energy/data-portal/historic-generation-mix/historic_gb_generation_mix)
- [Daily Balancing Costs](https://www.neso.energy/data-portal/daily-balancing-costs-balancing-services-use-system) (combine both financial-year files covering calendar 2025)

To reproduce locally, prepare the four-sheet 2025 workbook in demand, forecast, generation, balancing-cost order with sheet names starting `01_`, `02_`, `03_`, and `04_`. Keep the source headers and store the workbook locally as `raw/power grid intelligence project.xlsx`. This portfolio pack provides project code, not a ready-to-run data bundle.

Install the Python dependencies with `python -m pip install -r requirements.txt`, then run `python build_brd_data.py "raw/power grid intelligence project.xlsx"` or open the notebook from the repository root. For SQL, see [fresh setup](docs/SQL_Fresh_Setup.md); use your own SQL Server instance and a dedicated project database.