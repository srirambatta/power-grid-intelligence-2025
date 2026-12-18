# Fresh SQL Server setup from the submitted workbook

This is the reproducible route for a **new** SQL database. It does not replace or touch an existing database. Existing reports can keep refreshing from their original source.

## Requirements

- Windows, PowerShell 7, and SQL Server 2016 SP1 or later (the time zone and view setup use SQL Server features available there; the included validation script requires SQL Server 2016 or later). Tested on the project's SQL Server instance; no Excel, Python, Office drivers, or SQL PowerShell module is needed.
- Windows-integrated permission to create a database on the selected SQL instance and create tables/views in it.
- Run these commands from the project root. Replace `YOUR_SQL_SERVER` with your own SQL Server instance.

## 1. Read-only workbook check

```powershell
pwsh -NoProfile -File .\sql\00_Setup_SQL_From_Workbook.ps1 -Workbook '.\raw\power grid intelligence project.xlsx'
```

Expected parsed rows: Demand 17,520; Forecast 4,229; Generation 17,520; Balancing costs 17,518.

## 2. Create, load, and validate a fresh database

```powershell
pwsh -NoProfile -File .\sql\00_Setup_SQL_From_Workbook.ps1 -Workbook '.\raw\power grid intelligence project.xlsx' -Server 'YOUR_SQL_SERVER' -NewDatabase 'PowerGridAnalytics'
```

Use the BRD database name `PowerGridAnalytics`, or an unused QA name beginning with `PowerGrid2025_`. The installer refuses existing names rather than overwriting them. It creates all four typed `stg` tables, reads the workbook directly (not an SSMS Import Wizard inference), bulk loads the full worksheets and applies the packaged reporting views and validation. It strips the two original scripts' legacy `USE [power grid]` lines in memory only. Raw workbook sheets and column names are verified; space-separated cost headers map to underscore-named SQL columns. Source blanks stay null and signed balancing costs stay signed. Both timestamp columns are UTC datetime2(0): forecast offsets are converted to UTC before the offset is dropped, and offset-free generation times are interpreted as UTC per the source convention. The `dw` schema exposes the clean dimension/fact views and `dw.vw_demand_clock`; these are logical model views backed by the same validated transformations exposed to existing consumers under `rpt.brd_*`, not duplicate physical fact tables. The clock uses 2400 for the final interval end. Cost staging uses decimal, not float; reporting views apply their defined decimal scale.

Tables, data and views commit together only after workbook counts and reporting coverage checks. A failure rolls back these changes but may leave an empty, newly created database; use an unused name on a subsequent attempt. The installer never drops a database.

Expected reporting coverage: 17,520 matched demand/generation slots; 192,720 fuel rows; 105,108 signed balancing-cost category rows; 365 valid evening comparisons; missing costs only on 14 Oct 2025, settlement periods 20 and 21, not zero-filled. Expected annual recorded net cost is £2,290,829,575.29, and the continuous P95 of 364 complete cost days is £17,103,229.85. These are verified against the original workbook; legacy single-precision values cannot be recovered by casting. Do not replace the existing PBIX or its data-source settings automatically; when testing a copied report against the rebuilt source, change the server/database and refresh explicitly.

## Optional isolated SQL integration check

Use only on a local development SQL instance during testing, with authority to create objects in tempdb. The command refuses existing `stg`, `dw`, or `rpt` schemas and rolls back all its object/data changes.

```powershell
pwsh -NoProfile -File .\sql\00_Setup_SQL_From_Workbook.ps1 -Workbook '.\raw\power grid intelligence project.xlsx' -Server 'YOUR_SQL_SERVER' -SqlTestRollback
```


## Final PBIX / import views
The setup script applies sql/10_Power_BI_Import_Views.sql; use all files in the extracted package. The nine named rpt.pbi_* views expose the exact fields required by the root PBIX. Set SqlServerName, SqlDatabaseName and DataFolder before refresh on a different machine. The report opens without a database by using its imported snapshot.
