/// Task 1 for BI tools: one row per supply shipment (SC_Data.SupplyShipment) with its supplier and
/// its delivery status against the committed time of arrival, as in the CrunchCoSupplierDelivery
/// cube. On-time rate = "On time" / ("On time" + "Late"); "Pending" shipments are not due yet.
Class CrunchCo.Views.SupplierShipment [ ClassType = view, CompileAfter = CrunchCo.Views.Fn, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = SupplierShipment, ViewQuery = {
SELECT s.uid AS ShipmentId,
       s.supplierId AS SupplierId,
       COALESCE(sup.name, s.supplierId) AS Supplier,
       s.purchaseOrder AS PurchaseOrder,
       s.status AS ShipmentStatus,
       s.transportMode AS TransportMode,
       s.requestedTimeOfArrival AS RequestedArrival,
       s.committedTimeOfArrival AS CommittedArrival,
       s.actualTimeOfArrival AS ActualArrival,
       CAST(s.committedTimeOfArrival AS DATE) AS CommittedDate,
       CrunchCo_Views.HoursLate(s.committedTimeOfArrival, s.actualTimeOfArrival) AS HoursLate,
       CrunchCo_Views.DeliveryStatus(s.committedTimeOfArrival, s.actualTimeOfArrival) AS DeliveryStatus,
       CrunchCo_Views.DeliveryStatus(s.requestedTimeOfArrival, s.actualTimeOfArrival) AS StatusVsRequested,
       CASE WHEN s.actualTimeOfArrival IS NULL THEN 'No' ELSE 'Yes' END AS Arrived
FROM SC_Data.SupplyShipment s
LEFT JOIN SC_Data.Supplier sup ON sup.uid = s.supplierId
} ]
{

}
