"""Reproduce the full-grain 2025 analytical inputs from the four-sheet source workbook."""
from pathlib import Path
import sys
import json
import pandas as pd
import numpy as np

src=Path(sys.argv[1])
out=Path(sys.argv[2]) if len(sys.argv)>2 else Path(__file__).with_name('data')
out.mkdir(parents=True,exist_ok=True)
raw=pd.read_excel(src,sheet_name=None,keep_default_na=False)
d,f,g,c=(raw[next(k for k in raw if k.startswith(p))].copy() for p in ('01_','02_','03_','04_'))
raw_stats=[{'Sheet':k,'Rows':len(v),'Columns':len(v.columns),'EmptyCells':int(v.eq('').sum().sum()),'ExactDuplicateRows':int(v.duplicated().sum())} for k,v in raw.items()]
assert list(map(len,(d,f,g,c)))==[17520,4229,17520,17518]
cats=['Energy Imbalance','Frequency Control','Positive Reserve','Constraints','Negative Reserve','Other']
fuels=['GAS','COAL','NUCLEAR','WIND','WIND_EMB','HYDRO','IMPORTS','BIOMASS','OTHER','SOLAR','STORAGE']
d=d.rename(columns={'SETTLEMENT_DATE':'Date','SETTLEMENT_PERIOD':'Period','ND':'DemandMW','TSD':'TransmissionDemandMW'})
d['Date']=pd.to_datetime(d.Date).dt.normalize()
d['Period']=pd.to_numeric(d.Period,errors='raise')
d['DemandMW']=pd.to_numeric(d.DemandMW,errors='raise')
d['DemandMWh']=d.DemandMW*0.5
assert not d.duplicated(['Date','Period']).any() and d.DemandMW.notna().all()
t0=d.Date.dt.tz_localize('Europe/London').dt.tz_convert('UTC')
d['StartUTC']=t0+pd.to_timedelta((d.Period-1)*30,'min')
d['EndUTC']=d.StartUTC+pd.Timedelta(minutes=30)
end_local=d.EndUTC.dt.tz_convert('Europe/London').dt.tz_localize(None)
d['EndMinute']=(end_local-d.Date).dt.total_seconds()/60
start_hour=d.StartUTC.dt.tz_convert('Europe/London').dt.hour
d['LocalClock']=d.StartUTC.dt.tz_convert('Europe/London').dt.strftime('%H:%M')
d['TimeBand']=np.select([start_hour.lt(7),start_hour.lt(10),start_hour.lt(16),start_hour.lt(20)],['Overnight','Morning','Daytime','Evening'],default='Late Evening')
d['EmbeddedWindMW']=pd.to_numeric(d.EMBEDDED_WIND_GENERATION,errors='raise')
d['EmbeddedSolarMW']=pd.to_numeric(d.EMBEDDED_SOLAR_GENERATION,errors='raise')
# Validate the supplied snapshot independently before using its UTC interval-start convention.
g['StartUTC']=pd.to_datetime(g.DATETIME,utc=True)
assert not g.StartUTC.duplicated().any()
assert g.StartUTC.sort_values().diff().dropna().eq(pd.Timedelta(minutes=30)).all()
ga=d[['Date','Period','StartUTC','EmbeddedSolarMW','EmbeddedWindMW','LocalClock','TimeBand']].merge(g,on='StartUTC',how='inner',validate='one_to_one')
assert len(ga)==17520 and ga.SOLAR.eq(ga.EmbeddedSolarMW).all()
num=['GENERATION','RENEWABLE','FOSSIL','CARBON_INTENSITY','LOW_CARBON','ZERO_CARBON']+fuels
ga[num]=ga[num].apply(pd.to_numeric,errors='raise')
ga['GenerationMWh']=ga.GENERATION*0.5
ga['RenewableMWh']=ga.RENEWABLE*0.5
ga['StrictRenewableMWh']=ga[['WIND','WIND_EMB','HYDRO','SOLAR']].sum(axis=1)*0.5
ga['FossilMWh']=ga.FOSSIL*0.5
ga['ImportMWh']=ga.IMPORTS*0.5
ga['CarbonWeight']=ga.CARBON_INTENSITY*ga.GenerationMWh
ga['GasMWh']=ga.GAS*0.5
max_mix_delta=float((ga.GENERATION-ga[fuels].sum(axis=1)).abs().max())
assert max_mix_delta<=2.01
gf=ga[['Date','Period']+fuels].melt(id_vars=['Date','Period'],value_vars=fuels,var_name='Fuel',value_name='OutputMW')
gf['EnergyMWh']=gf.OutputMW*0.5
assert len(gf)==192720 and not gf.duplicated(['Date','Period','Fuel']).any()
c=c.rename(columns={'SETT_DATE':'Date','SETT_PERIOD':'Period'})
c['Date']=pd.to_datetime(c.Date).dt.normalize()
c['Period']=pd.to_numeric(c.Period,errors='raise')
c[cats]=c[cats].apply(pd.to_numeric,errors='raise')
assert not c.duplicated(['Date','Period']).any() and c[cats].notna().all().all()
coverage=d[['Date','Period']].merge(c[['Date','Period']],on=['Date','Period'],how='outer',indicator=True,validate='one_to_one')
missing=coverage.loc[coverage._merge.ne('both')]
assert len(missing)==2 and missing.Date.eq(pd.Timestamp('2025-10-14')).all() and set(missing.Period)=={20,21} and missing._merge.eq('left_only').all()
c['NetCostGBP']=c[cats].sum(axis=1)
cl=c[['Date','Period']+cats].melt(id_vars=['Date','Period'],value_vars=cats,var_name='CostCategory',value_name='CostGBP')
assert len(cl)==105108 and not cl.duplicated(['Date','Period','CostCategory']).any()
f['Date']=pd.to_datetime(f.TARGETDATE,utc=True).dt.tz_localize(None).dt.normalize()
f['IssuedUTC']=pd.to_datetime(f.FORECAST_TIMESTAMP,utc=True,format='mixed')
f['ForecastMW']=pd.to_numeric(f.FORECASTDEMAND,errors='raise')
em=f.loc[f.F_Point.eq('EM') & pd.to_numeric(f.DAYSAHEAD).eq(1)].copy()
issued=em.IssuedUTC.dt.tz_convert('Europe/London').dt.tz_localize(None).dt.normalize()
prior=em.loc[issued.eq(em.Date-pd.Timedelta(days=1))].copy()
assert not prior.duplicated(['Date','IssuedUTC']).any()
selected=prior.sort_values('IssuedUTC').drop_duplicates('Date',keep='last')
def peaks(low,high,inclusive='both'):
    return (d.loc[d.EndMinute.between(low,high,inclusive=inclusive)]
        .groupby('Date',as_index=False).agg(ActualMW=('DemandMW','max'),MatchedSlots=('DemandMW','size')))
def scores(x):
    e=x.ForecastMW-x.ActualMW
    return {'Days':len(x),'MAE_MW':e.abs().mean(),'RMSE_MW':(e.pow(2).mean())**.5,
            'MAPE_Pct':(e.abs().div(x.ActualMW).mean()*100),'Bias_MW':e.mean(),
            'Within_2Pct_Pct':100*e.abs().div(x.ActualMW).le(.02).mean()}
ff=selected[['Date','IssuedUTC','ForecastMW']].merge(peaks(1020,1440),on='Date',validate='one_to_one')
assert len(ff)==365 and ff.MatchedSlots.eq(15).all()
ff['ErrorMW']=ff.ForecastMW-ff.ActualMW
ff['AbsErrorMW']=ff.ErrorMW.abs(); ff['SquaredError']=ff.ErrorMW.pow(2); ff['AbsolutePctError']=ff.AbsErrorMW.div(ff.ActualMW)
ff['ErrorBand']=np.select([ff.ErrorMW.lt(-500),ff.ErrorMW.gt(500)],['Under by >500 MW','Over by >500 MW'],default='Within 500 MW')
variants=[]
for name,lo,hi,inc in [('Full evening',1020,1440,'both'),('Exclusive end',1020,1440,'left'),('Fixed 16:00–21:00',960,1260,'both')]:
    s=selected[['Date','ForecastMW']].merge(peaks(lo,hi,inc),on='Date',validate='one_to_one')
    variants.append({'Window':name,**scores(s)})
ds=d.groupby('Date').agg(DemandSlots=('Period','size'),AvgDemandMW=('DemandMW','mean'),PeakDemandMW=('DemandMW','max'),MinDemandMW=('DemandMW','min'),DemandMWh=('DemandMWh','sum'))
peakrow=d.sort_values(['Date','DemandMW','Period'],ascending=[True,False,True]).drop_duplicates('Date').set_index('Date')
ds=ds.join(peakrow[['Period','LocalClock']].rename(columns={'Period':'PeakPeriod','LocalClock':'PeakIntervalStart'}))
cs=c.groupby('Date').agg(RecordedCostSlots=('Period','size'),NetCostGBP=('NetCostGBP','sum'))
gs=ga.groupby('Date').agg(GenerationMWh=('GenerationMWh','sum'),RenewableMWh=('RenewableMWh','sum'),StrictRenewableMWh=('StrictRenewableMWh','sum'),CarbonArithmetic=('CARBON_INTENSITY','mean'),CarbonWeight=('CarbonWeight','sum'),GasMWh=('GasMWh','sum'))
daily=ds.join(cs).join(gs).join(ff.set_index('Date').drop(columns='IssuedUTC'))
daily['MissingCostSlots']=daily.DemandSlots-daily.RecordedCostSlots
daily['CarbonWeighted']=daily.CarbonWeight.div(daily.GenerationMWh)
daily['RenewableShare']=daily.RenewableMWh.div(daily.GenerationMWh)
daily['GasShare']=daily.GasMWh.div(daily.GenerationMWh)
daily['Demand7D_MW']=daily.AvgDemandMW.rolling(7,min_periods=7).mean()
daily['RecordedCost7D_GBP']=daily.NetCostGBP.rolling(7,min_periods=7).mean()
daily['CompleteCost7D_GBP']=daily.NetCostGBP.where(daily.MissingCostSlots.eq(0)).rolling(7,min_periods=7).mean()
date=pd.DataFrame({'Date':pd.date_range('2025-01-01','2025-12-31')})
date['Year']=date.Date.dt.year; date['MonthNumber']=date.Date.dt.month
date['Month']=date.Date.dt.strftime('%b'); date['YearMonth']=date.Date.dt.strftime('%Y-%m')
date['WeekStart']=date.Date-pd.to_timedelta(date.Date.dt.dayofweek,unit='D')
date['DayType']=np.where(date.Date.dt.dayofweek.lt(5),'Weekday','Weekend')
date['ExpectedPeriods']=date.Date.map(ds.DemandSlots)
weekly=(daily.reset_index().merge(date[['Date','WeekStart']],on='Date',validate='one_to_one').groupby('WeekStart')
    .agg(Days=('Date','size'),DemandMWh=('DemandMWh','sum'),Slots=('DemandSlots','sum'),RecordedCostGBP=('NetCostGBP','sum'),MissingCostSlots=('MissingCostSlots','sum')))
weekly['AvgDemandMW']=weekly.DemandMWh.div(weekly.Slots*0.5)
weekly['CompleteDemandWeek']=weekly.Days.eq(7)
weekly['CompleteCostWeek']=weekly.Days.eq(7)&weekly.MissingCostSlots.eq(0)
for value,flag,output in [('AvgDemandMW','CompleteDemandWeek','DemandWoW'),('RecordedCostGBP','CompleteCostWeek','CostWoW')]:
    series=weekly[value].where(weekly[flag])
    weekly[output]=series.div(series.shift())-1
assert weekly.iloc[[0,-1]].CompleteDemandWeek.eq(False).all()
complete=daily.loc[daily.MissingCostSlots.eq(0)].copy()
cutoff=complete.NetCostGBP.quantile(.95); complete['HighCostDay']=complete.NetCostGBP.ge(cutoff)
diag=[]
for name,x,y in [('Demand vs net cost','PeakDemandMW','NetCostGBP'),('Forecast error vs net cost','AbsErrorMW','NetCostGBP'),('Renewable share vs net cost','RenewableShare','NetCostGBP'),('Carbon intensity vs net cost','CarbonWeighted','NetCostGBP'),('Renewable share vs carbon intensity','RenewableShare','CarbonWeighted'),('Gas share vs carbon intensity','GasShare','CarbonWeighted')]:
    df=complete if y=='NetCostGBP' else daily
    q=df[[x,y]].dropna()
    diag.append({'Comparison':name,'Days':len(q),'Pearson_r':q[x].corr(q[y]),'Spearman_r':q[x].rank().corr(q[y].rank())})
period=pd.DataFrame({'Period':range(1,51)})
period['PeriodLabel']=period.Period.map(lambda x:f'SP{x:02d}')
period['NominalClock48']=period.Period.map(lambda x:f'{((x-1)//2)%24:02d}:{((x-1)%2)*30:02d}' if x<=48 else None)
fuel_labels=['Gas','Coal','Nuclear','Wind','Embedded wind','Hydro','Imports','Biomass','Other','Solar','Storage']
fuel_dim=pd.DataFrame({'Fuel':fuels,'FuelLabel':fuel_labels})
cost_dim=pd.DataFrame({'CostCategory':cats})
peak=d.loc[d.DemandMW.idxmax()]
mw=float(d.DemandMW.mean()); cov=float(len(c)/len(d))
checks={'SourceRows':raw_stats,'DemandYearAverageMW':mw,'DemandYearPeakMW':float(peak.DemandMW),'PeakDate':str(peak.Date.date()),
'PeakPeriod':int(peak.Period),'DemandDSTCounts':{str(k.date()):int(v) for k,v in ds.DemandSlots.items() if v!=48},
'MissingCostRecords':[{'Date':str(k.Date.date()),'Period':int(k.Period)} for k in missing.itertuples()],
'CostCoverage':cov,'RecordedCostGBP':float(c.NetCostGBP.sum()),'TotalGenerationMWh':float(ga.GenerationMWh.sum()),
'RenewableShare':float(ga.RenewableMWh.sum()/ga.GenerationMWh.sum()),'CarbonArithmetic':float(ga.CARBON_INTENSITY.mean()),
'CarbonWeighted':float(ga.CarbonWeight.sum()/ga.GenerationMWh.sum()),'MaxFuelDeltaMW':max_mix_delta,
'GenerationSolarExactMatches':int(ga.SOLAR.eq(ga.EmbeddedSolarMW).sum()),'GenerationJoinRows':len(ga),'EMRawRows':len(em),
'Forecast':scores(ff),'HighCostDayP95GBPCompleteDays':float(cutoff),'CompleteCostDays':len(complete)}
outputs={'Dim_Date':date,'Dim_SettlementPeriod':period,'Dim_Fuel':fuel_dim,'Dim_CostCategory':cost_dim,
'Fact_Demand':d[['Date','Period','StartUTC','EndUTC','LocalClock','TimeBand','DemandMW','DemandMWh','TransmissionDemandMW','EmbeddedWindMW','EmbeddedSolarMW']],
'Fact_Generation':ga[['Date','Period','StartUTC','LocalClock','TimeBand','GenerationMWh','RenewableMWh','StrictRenewableMWh','FossilMWh','ImportMWh','GasMWh','CARBON_INTENSITY','CarbonWeight']],
'Fact_GenerationByFuel':gf,'Fact_BalancingCost':cl,'Fact_EveningPeakForecast':ff,
'Analysis_Daily':daily.reset_index(),'Analysis_Weekly':weekly.reset_index(),'Analysis_HighCostDays':complete.sort_values('NetCostGBP',ascending=False).head(25).reset_index(),
'Analysis_ForecastWindows':pd.DataFrame(variants),'Analysis_Diagnostics':pd.DataFrame(diag),'Analysis_Profile':pd.DataFrame(raw_stats),'Analysis_MissingCostSlots':missing.drop(columns='_merge')}
for name,frame in outputs.items(): frame.to_csv(out/f'{name}.csv',index=False,date_format='%Y-%m-%d' if not any(str(frame[k].dtype).endswith('UTC]') for k in frame) else None)
(out/'Validation.json').write_text(json.dumps(checks,indent=2,ensure_ascii=False),encoding='utf-8')
print(json.dumps(checks,indent=2,ensure_ascii=False))
