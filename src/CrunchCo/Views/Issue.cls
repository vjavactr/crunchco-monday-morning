/// SCO issues for BI tools (SC_Data.Issue): the issues raised by the CrunchCo KPIs (late shipments
/// in transit, expired stock, orders at risk, high humidity) and any other issue of the namespace.
/// Severity band as in the SCO Workbench: 1-2 High, 3 Medium, 4-5 Low (1 = most critical).
/// Kpi: the label of the Business KPI that raised the issue (its name when it is not a KPI).
Class CrunchCo.Views.Issue [ ClassType = view, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = Issue, ViewQuery = {
SELECT i.uid AS IssueId,
       i.status AS Status,
       i.severity AS Severity,
       CASE WHEN i.severity IN (1, 2) THEN 'High' WHEN i.severity = 3 THEN 'Medium'
            WHEN i.severity IN (4, 5) THEN 'Low' ELSE 'Unknown' END AS SeverityBand,
       i.triggerType AS TriggerType,
       i.triggerObjectId AS TriggeredBy,
       COALESCE(k.label, i.triggerObjectId) AS Kpi,
       i.impactedObjectType AS ImpactedType,
       i.impactedObjectId AS ImpactedId,
       i.description AS Description,
       i.recordCreatedTime AS CreatedAt,
       CAST(i.recordCreatedTime AS DATE) AS CreatedDate,
       i.closeTime AS ClosedAt,
       i.resolutionNote AS ResolutionNote
FROM SC_Data.Issue i
LEFT JOIN SC_Core_Analytics_KPI.KpiDefinition k ON k.name = i.triggerObjectId
} ]
{

}
