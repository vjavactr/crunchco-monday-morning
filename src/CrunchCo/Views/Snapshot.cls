/// One row with the reference values of the application for BI tools: the as-of date ("today" of
/// the contest snapshot) and the thresholds of the shelf life and humidity rules (^CrunchCo.Config).
Class CrunchCo.Views.Snapshot [ ClassType = view, CompileAfter = CrunchCo.Views.Fn, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = Snapshot, ViewQuery = {
SELECT CrunchCo_Views.AsOfDate() AS AsOfDate,
       CrunchCo_Views.Setting('MinShelfLifeDays') AS MinShelfLifeDays,
       CrunchCo_Views.Setting('HumidityWatchPct') AS HumidityWatchPct,
       CrunchCo_Views.Setting('HumidityHighPct') AS HumidityHighPct
} ]
{

}
