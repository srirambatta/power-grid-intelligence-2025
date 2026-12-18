[CmdletBinding(DefaultParameterSetName='DryRun')]
param(
  [Parameter(Mandatory=$true)][string]$Workbook,
  [Parameter(ParameterSetName='Fresh')][Parameter(ParameterSetName='Qa')][string]$Server = '.',
  [Parameter(Mandatory=$true,ParameterSetName='Fresh')][ValidatePattern('^(PowerGridAnalytics|PowerGrid2025_[A-Za-z0-9_]{1,80})$')][string]$NewDatabase,
  [Parameter(Mandatory=$true,ParameterSetName='Qa')][switch]$SqlTestRollback
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Data
Add-Type -ReferencedAssemblies 'System.Runtime','System.Collections','System.Linq','System.Xml.ReaderWriter','System.Xml.XDocument','System.IO.Compression','System.Data.Common','System.ComponentModel.TypeConverter' -TypeDefinition @'
using System;
using System.Data;
using System.Xml;
using System.Xml.Linq;
using System.IO;
using System.IO.Compression;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

public static class Pg2025Workbook {
    static XNamespace ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
    static XNamespace rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
    static readonly CultureInfo Invariant = CultureInfo.InvariantCulture;
    static Stream Entry(ZipArchive zip, string name) {
        var e = zip.GetEntry(name);
        if (e == null) throw new InvalidDataException("Missing workbook part: " + name);
        return e.Open();
    }
    static string TocPath(string target) {
        return new Uri(new Uri("https://workbook.invalid/xl/workbook.xml"), target).AbsolutePath.TrimStart('/');
    }
    static int Ordinal(string reference) {
        int value = 0;
        foreach (char c in reference) {
            if (c < 'A' || c > 'Z') break;
            value = checked(value * 26 + c - 'A' + 1);
        }
        if (value == 0) throw new InvalidDataException("Bad cell reference: " + reference);
        return value - 1;
    }
    static string Decode(XElement cell, List<string> strings) {
        string type = (string)cell.Attribute("t");
        string value = (string)cell.Element(ns+"v");
        if (type == "e") throw new InvalidDataException("Excel error cell: " + cell.Attribute("r"));
        if (cell.Element(ns+"f") != null) throw new InvalidDataException("Unexpected Excel formula: " + cell.Attribute("r"));
        if (type == "inlineStr") return String.Concat(cell.Descendants(ns+"t").Select(t => t.Value));
        if (type == "s") return strings[Int32.Parse(value, Invariant)];
        return value;
    }
    public static DataTable Load(string path, string sheetName, string tableName, string[] expected, string[] kinds, int count) {
        using (var file = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
        using (var zip = new ZipArchive(file, ZipArchiveMode.Read)) {
          List<string> strings = new List<string>();
          var sst = zip.GetEntry("xl/sharedStrings.xml");
          if (sst != null) using (var s = sst.Open())
              strings = XDocument.Load(s).Root.Elements(ns+"si").Select(si => String.Concat(si.Descendants(ns+"t").Select(t => t.Value))).ToList();
          string rid;
          using (var s = Entry(zip,"xl/workbook.xml")) {
              var doc = XDocument.Load(s);
              string date1904 = (string)doc.Root.Element(ns+"workbookPr")?.Attribute("date1904");
              if (date1904 == "1" || date1904 == "true") throw new InvalidDataException("1904 workbook date system not supported.");
              rid = (string)doc.Descendants(ns+"sheet").Single(x => (string)x.Attribute("name") == sheetName).Attribute(rel+"id");
          }
          string target;
          using (var s = Entry(zip,"xl/_rels/workbook.xml.rels"))
              target = (string)XDocument.Load(s).Root.Elements().Single(x => (string)x.Attribute("Id") == rid).Attribute("Target");
          var data = new DataTable(tableName);
          for (int i=0;i<expected.Length;i++) {
              Type type = kinds[i] == "date" ? typeof(DateTime) : kinds[i] == "timestamp" ? typeof(DateTime) :
                kinds[i] == "int" ? typeof(int) : kinds[i].StartsWith("decimal") ? typeof(decimal) : typeof(string);
              data.Columns.Add(expected[i].Replace(' ','_'), type);
          }
          bool header = false;
          using (var s = Entry(zip,TocPath(target)))
          using (var reader = XmlReader.Create(s)) {
              while (reader.Read()) {
                  if (reader.NodeType != XmlNodeType.Element || reader.LocalName != "row") continue;
                  XElement row;
                  using (var sub = reader.ReadSubtree()) row = XElement.Load(sub);
                  object[] values = new object[expected.Length];
                  bool seen = false;
                  foreach (var cell in row.Elements(ns+"c")) {
                      var value = Decode(cell,strings);
                      if (String.IsNullOrEmpty(value)) continue;
                      seen = true;
                      int i = Ordinal((string)cell.Attribute("r"));
                      if (i >= values.Length) throw new InvalidDataException(sheetName + ": unexpected populated column at " + cell.Attribute("r"));
                      if (!header) { values[i] = value; continue; }
                      switch (kinds[i]) {
                          case "date":
                              var date = decimal.TryParse(value, NumberStyles.Number, Invariant, out var serial)
                                ? DateTime.FromOADate((double)serial)
                                : DateTime.ParseExact(value, "yyyy-MM-dd", Invariant);
                              if (date.TimeOfDay != TimeSpan.Zero || date.Year != 2025) throw new InvalidDataException("Date outside scope: " + value);
                              values[i] = date;
                              break;
                          case "timestamp":
                              values[i] = DateTimeOffset.Parse(value, Invariant, DateTimeStyles.AssumeUniversal).UtcDateTime;
                              break;
                          case "int":
                              values[i] = Int32.Parse(value, NumberStyles.Integer, Invariant);
                              break;
                          default:
                              values[i] = kinds[i].StartsWith("decimal") ? (object)Decimal.Parse(value, NumberStyles.Float, Invariant) : value;
                              break;
                      }
                  }
                  if (!seen) continue;
                  if (!header) {
                      for (int i=0;i<expected.Length;i++)
                          if ((string)values[i]!=expected[i]) throw new InvalidDataException(sheetName + ": unexpected header #" + (i+1));
                      header = true;
                  } else data.Rows.Add(values);
              }
          }
          if (!header || data.Rows.Count != count) throw new InvalidDataException(sheetName + ": expected " + count + " rows; found " + data.Rows.Count);
          return data;
        }
    }
}
'@
$spec = @(
  @{Sheet='01_Actual_Demand_2025'; Table='demand'; Count=17520; Headers='SETTLEMENT_DATE|SETTLEMENT_PERIOD|ND|TSD|ENGLAND_WALES_DEMAND|EMBEDDED_WIND_GENERATION|EMBEDDED_WIND_CAPACITY|EMBEDDED_SOLAR_GENERATION|EMBEDDED_SOLAR_CAPACITY|NON_BM_STOR|PUMP_STORAGE_PUMPING|SCOTTISH_TRANSFER|IFA_FLOW|IFA2_FLOW|BRITNED_FLOW|MOYLE_FLOW|EAST_WEST_FLOW|NEMO_FLOW|NSL_FLOW|ELECLINK_FLOW|VIKING_FLOW|GREENLINK_FLOW'; Types=@('date','int')+(@('decimal(19,4)')*20); Key='SETTLEMENT_DATE, SETTLEMENT_PERIOD'},
  @{Sheet='02_Day_Ahead_Demand_Forecast_20'; Table='demand_forecast'; Count=4229; Headers='DAYSAHEAD|TARGETDATE|FORECASTDEMAND|CARDINALPOINT|CP_TYPE|CP_ST_TIME|CP_END_TIME|F_Point|FORECAST_TIMESTAMP'; Types=@('int','date','decimal(19,4)','nvarchar(32)','nvarchar(32)','int','int','nvarchar(16)','timestamp'); Nullable=@('F_Point','CARDINALPOINT','CP_TYPE','CP_ST_TIME','CP_END_TIME'); Key=''},
  @{Sheet='03_Generation_Mix_2025'; Table='generation_mix'; Count=17520; Headers='DATETIME|GAS|COAL|NUCLEAR|WIND|WIND_EMB|HYDRO|IMPORTS|BIOMASS|OTHER|SOLAR|STORAGE|GENERATION|CARBON_INTENSITY|LOW_CARBON|ZERO_CARBON|RENEWABLE|FOSSIL|GAS_perc|COAL_perc|NUCLEAR_perc|WIND_perc|WIND_EMB_perc|HYDRO_perc|IMPORTS_perc|BIOMASS_perc|OTHER_perc|SOLAR_perc|STORAGE_perc|GENERATION_perc|LOW_CARBON_perc|ZERO_CARBON_perc|RENEWABLE_perc|FOSSIL_perc'; Types=@('timestamp')+(@('decimal(19,4)')*33); Key='[DATETIME]'},
  @{Sheet='04_Balancing_Costs_2025'; Table='balancing_costs'; Count=17518; Headers='SETT_DATE|SETT_PERIOD|Energy Imbalance|Frequency Control|Positive Reserve|Constraints|Negative Reserve|Other'; Types=@('date','int')+(@('decimal(28,16)')*6); Key='SETT_DATE, SETT_PERIOD'}
)
$path = (Resolve-Path -LiteralPath $Workbook).ProviderPath
$tables = @{}
foreach ($item in $spec) {
  $data = [Pg2025Workbook]::Load($path,$item.Sheet,$item.Table,($item.Headers -split '\|'),$item.Types,$item.Count)
  $tables[$item.Table] = $data
  Write-Host ("Workbook {0}: {1:N0} rows" -f $item.Table,$data.Rows.Count)
}
if ($PSCmdlet.ParameterSetName -eq 'DryRun') { return }

function Sql-Connection([string]$catalog) {
  $b = [System.Data.SqlClient.SqlConnectionStringBuilder]::new()
  $b['Data Source'] = $Server
  $b['Initial Catalog'] = $catalog
  $b['Integrated Security'] = $true
  $b['Connect Timeout'] = 8
  $b['Application Name'] = 'Power Grid 2025 fresh SQL setup'
  [System.Data.SqlClient.SqlConnection]::new($b.ConnectionString)
}

$scope = if ($SqlTestRollback) { 'tempdb' } else { $NewDatabase }
$views = Get-Content -LiteralPath (Join-Path $PSScriptRoot '09_BRD_Reporting_Views.sql') -Raw
$check = Get-Content -LiteralPath (Join-Path $PSScriptRoot '11_BRD_Fast_Validation.sql') -Raw
foreach ($query in @($views,$check)) {
  if ([regex]::Matches($query,'(?im)^\s*USE \[power grid\];\s*$').Count -ne 1) { throw 'Expected exactly one known original database directive.' }
}
$views = $views -replace '(?im)^\s*USE \[power grid\];\s*$',''
$check = $check -replace '(?im)^\s*USE \[power grid\];\s*$',''
$create = 'CREATE SCHEMA stg AUTHORIZATION dbo;'
if (-not $SqlTestRollback) {
  $master = Sql-Connection 'master'
  try {
    $master.Open()
    $cmd = $master.CreateCommand()
    $cmd.CommandText = "IF DB_ID('$scope') IS NOT NULL THROW 50000, 'Target database already exists. Choose a new name.', 1;"
    [void]$cmd.ExecuteNonQuery()
    $cmd.CommandText = "CREATE DATABASE [$scope];"
    [void]$cmd.ExecuteNonQuery()
  } finally { $master.Dispose() }
}
$con = Sql-Connection $scope
$tx = $null
try {
  $con.Open()
  $tx = $con.BeginTransaction()
  function Run-Sql([string]$sql) {
    $c = $con.CreateCommand()
    try {
      $c.Transaction = $tx
      $c.CommandTimeout = 120
      $c.CommandText = $sql
      [void]$c.ExecuteNonQuery()
    } finally { $c.Dispose() }
  }
  Run-Sql "IF DB_NAME() <> '$scope' OR SCHEMA_ID('stg') IS NOT NULL OR SCHEMA_ID('rpt') IS NOT NULL OR SCHEMA_ID('dw') IS NOT NULL THROW 50001, 'Refusing to modify a database with prior staging or reporting schemas.', 1;"
  Run-Sql $create
  Run-Sql 'CREATE SCHEMA dw AUTHORIZATION dbo;'
  foreach ($item in $spec) {
    $table = $tables[$item.Table]
    $cols = for ($i=0; $i -lt $table.Columns.Count; $i++) {
      $name = $table.Columns[$i].ColumnName
      $type = $item.Types[$i]
      if ($type -eq 'timestamp') { $type = 'datetime2(0)' }
      $nullability = if ($item.ContainsKey('Nullable') -and $name -in $item.Nullable) { 'NULL' } else { 'NOT NULL' }
      "[$name] $type $nullability"
    }
    if ($item.Key) { $cols += "PRIMARY KEY ($($item.Key))" }
    Run-Sql ("CREATE TABLE stg.[$($item.Table)] (" + ($cols -join ', ') + ');')
    $bulk = [System.Data.SqlClient.SqlBulkCopy]::new($con,[System.Data.SqlClient.SqlBulkCopyOptions]::CheckConstraints,$tx)
    try {
      $bulk.DestinationTableName = "stg.[$($item.Table)]"
      $bulk.BulkCopyTimeout = 120
      foreach($col in $table.Columns) { [void]$bulk.ColumnMappings.Add($col.ColumnName,$col.ColumnName) }
      $bulk.WriteToServer($table)
    } finally { $bulk.Dispose() }
    Run-Sql "IF (SELECT COUNT_BIG(*) FROM stg.[$($item.Table)]) <> $($item.Count) THROW 50002, 'SQL row count differs from workbook baseline.', 1;"
  }
  foreach ($batch in ($views -split '(?im)^\s*GO\s*$')) {
    if (-not [string]::IsNullOrWhiteSpace($batch)) { Run-Sql $batch }
  }
  $pbiSql = Get-Content -LiteralPath (Join-Path $PSScriptRoot '10_Power_BI_Import_Views.sql') -Raw
  foreach ($batch in ($pbiSql -split '(?im)^\s*GO\s*$')) {
    if (-not [string]::IsNullOrWhiteSpace($batch)) { Run-Sql $batch }
  }
  foreach ($name in @('DimDate','DimSettlementPeriod','DimCostCategory','DimFuel','FactDemand','FactGeneration','FactGenerationByFuel','FactBalancingCost','FactEveningPeakForecast')) {
    Run-Sql "CREATE VIEW dw.[$name] AS SELECT * FROM rpt.[brd_$name];"
  }
  Run-Sql @'
CREATE VIEW dw.vw_demand_clock AS
SELECT [Date] AS SETTLEMENT_DATE, Period AS SETTLEMENT_PERIOD, DemandMW AS ND, StartUTC,
       (EndMinute/60)*100+EndMinute%60 AS PeriodEndHHMM
FROM dw.FactDemand;
'@
  Run-Sql @'
IF (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('stg.demand_forecast') AND name='FORECAST_TIMESTAMP' AND TYPE_NAME(system_type_id)='datetime2') <> 1
   OR (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('stg.generation_mix') AND name='DATETIME' AND TYPE_NAME(system_type_id)='datetime2') <> 1
   OR (SELECT COUNT(*) FROM sys.views WHERE schema_id=SCHEMA_ID('dw')) <> 10
 THROW 50005, 'BRD typed UTC staging or clean model view validation failed.', 1;
IF EXISTS (
 SELECT SETTLEMENT_DATE, SETTLEMENT_PERIOD FROM stg.demand WHERE ND IS NULL
) OR EXISTS (
 SELECT [DATETIME] FROM stg.generation_mix WHERE GENERATION IS NULL
) THROW 50003, 'Unexpected missing demand or generation values.', 1;
IF EXISTS (
 SELECT SETTLEMENT_DATE, SETTLEMENT_PERIOD FROM stg.demand
 EXCEPT SELECT SETT_DATE, SETT_PERIOD FROM stg.balancing_costs
 EXCEPT SELECT CONVERT(date,'20251014'), Period FROM (VALUES (20),(21)) e(Period)
) OR (SELECT COUNT(*) FROM stg.balancing_costs WHERE SETT_DATE='20251014' AND SETT_PERIOD IN (20,21)) <> 0
 THROW 50004, 'Unexpected missing settlement periods.', 1;
'@
  $c = $con.CreateCommand()
  try {
    $c.Transaction = $tx
    $c.CommandTimeout = 150
    $c.CommandText = $check + "`nSELECT CAST(SUM(CAST(s.Energy_Imbalance AS decimal(28,10))+CAST(s.Frequency_Control AS decimal(28,10))+CAST(s.Positive_Reserve AS decimal(28,10))+CAST(s.[Constraints] AS decimal(28,10))+CAST(s.Negative_Reserve AS decimal(28,10))+CAST(s.[Other] AS decimal(28,10))) AS decimal(18,2)) AS FreshAnnualNetCostGBP FROM stg.balancing_costs s;`nSELECT DISTINCT CAST(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY NetCostGBP) OVER () AS decimal(18,2)) AS FreshCompleteDateP95GBP FROM #B_Day WHERE Slots=CostSlots;"
    $reader = $c.ExecuteReader()
    try {
      do {
        if ($reader.FieldCount -eq 0) { continue }
        $names = for ($j=0;$j -lt $reader.FieldCount;$j++) { $reader.GetName($j) }
        Write-Host ($names -join ' | ')
        while ($reader.Read()) {
          $vals = for ($j=0;$j -lt $reader.FieldCount;$j++) { if ($reader.IsDBNull($j)) {'NULL'} else {$reader.GetValue($j)} }
          if ($names[0] -eq 'MatchedGenerationSlots' -and $vals[0] -ne 17520) { throw 'Generation validation failed.' }
          if ($names[0] -eq 'DemandSlots' -and ($vals[0] -ne 17520 -or $vals[1] -ne 17520 -or $vals[2] -ne 192720)) { throw 'Demand or fuel coverage validation failed.' }
          if ($names[0] -eq 'ForecastDays' -and ($vals[0] -ne 365 -or [string]$vals[1] -ne '598.19' -or [string]$vals[4] -ne '-79.15')) { throw ('Forecast KPI validation failed: ' + ($vals -join ' | ')) }
          if ($names[0] -eq 'FreshAnnualNetCostGBP' -and [string]$vals[0] -ne '2290829575.29') { throw ('Annual cost reconciliation failed: ' + $vals[0]) }
          if ($names[0] -eq 'FreshCompleteDateP95GBP' -and [string]$vals[0] -ne '17103229.85') { throw ('Complete-day P95 reconciliation failed: ' + $vals[0]) }
          Write-Host ($vals -join ' | ')
        }
      } while ($reader.NextResult())
    } finally { $reader.Dispose() }
  } finally { $c.Dispose() }
  if ($SqlTestRollback) {
    $tx.Rollback()
    Write-Host 'SQL validation passed in tempdb; transaction rolled back.'
  } else {
    $tx.Commit()
    Write-Host "Setup validated and committed in [$scope]."
  }
  $tx = $null
} catch {
  if ($null -ne $tx) { try { $tx.Rollback() } catch {} }
  throw
} finally { $con.Dispose() }
