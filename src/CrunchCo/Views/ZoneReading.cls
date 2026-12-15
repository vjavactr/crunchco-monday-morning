/// Task 3 for BI tools: hourly readings of the warehouse sensors (CrunchCo.Warehouse.SensorReading),
/// one per zone and the roof weather station (ZoneId OUTDOOR), with the humidity band of the
/// CrunchCoHumidity cube (thresholds HumidityWatchPct and HumidityHighPct).
Class CrunchCo.Views.ZoneReading [ ClassType = view, CompileAfter = CrunchCo.Views.Fn, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = ZoneReading, ViewQuery = {
SELECT r.ZoneId,
       CASE WHEN r.ZoneId = 'OUTDOOR' THEN 'Outdoor (roof station)' ELSE COALESCE(z.Name, r.ZoneId) END AS Zone,
       CASE WHEN r.ZoneId = 'OUTDOOR' THEN 'Outdoor' WHEN z.DraftExposed = 1 THEN 'Draft exposed' ELSE 'Sheltered' END AS Exposure,
       r.SensorId,
       r.ObservedAt,
       CAST(r.ObservedAt AS DATE) AS ObservedDate,
       r.TemperatureC,
       r.RelativeHumidity,
       CrunchCo_Views.HumidityBand(r.RelativeHumidity) AS HumidityBand
FROM CrunchCo_Warehouse.SensorReading r
LEFT JOIN CrunchCo_Warehouse.Zone z ON z.ZoneId = r.ZoneId
} ]
{

}
