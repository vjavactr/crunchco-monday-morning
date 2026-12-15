/// Warehouse zones for BI tools (CrunchCo.Warehouse.Zone), with the model learnt from their sensors
/// by CrunchCo.Warehouse.ZoneModel (Embedded Python): zone vapor = intercept + slope x outdoor vapor.
/// Key of the zones in InventoryLot.ZoneId and ZoneReading.ZoneId.
Class CrunchCo.Views.Zone [ ClassType = view, CompileAfter = CrunchCo.Views.Fn, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = Zone, ViewQuery = {
SELECT z.ZoneId,
       z.Name AS Zone,
       z.ParentLocation AS WarehouseId,
       CASE WHEN z.DraftExposed = 1 THEN 'Yes' ELSE 'No' END AS DraftExposed,
       z.SensorId,
       z.VaporIntercept,
       z.VaporSlope,
       z.VaporR2,
       z.TempIntercept,
       z.TempSlope,
       z.TempR2,
       z.Samples,
       z.FittedAt
FROM CrunchCo_Warehouse.Zone z
} ]
{

}
