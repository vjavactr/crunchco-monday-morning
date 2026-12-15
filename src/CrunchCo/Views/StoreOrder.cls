/// Store orders for BI tools: one row per sales order (SC_Data.SalesOrder) with its store, its
/// delivery status against the committed delivery date (as in the CrunchCoSalesOrders cube), the
/// shipment lines shipped with quantity 0 (an item missing from the basket) and the result of the
/// last packing plan run (CrunchCo.Planning.OrderRisk), with the names of the blocking components.
Class CrunchCo.Views.StoreOrder [ ClassType = view, CompileAfter = CrunchCo.Views.Fn, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = StoreOrder, ViewQuery = {
SELECT b.OrderId, b.StoreId, b.Store, b.OrderStatus, b.OrderValue, b.Currency, b.OrderPlaced,
       b.RequestedDelivery, b.CommittedShipDate, b.CommittedDelivery, b.CommittedDate, b.DeliveredAt,
       CrunchCo_Views.HoursLate(b.CommittedDelivery, b.DeliveredAt) AS HoursLate,
       CrunchCo_Views.DeliveryStatus(b.CommittedDelivery, b.DeliveredAt) AS DeliveryStatus,
       b.MissingItemLines,
       CASE b.PackingCode WHEN 'onTime' THEN 'On time' WHEN 'late' THEN 'Late' WHEN 'noSupply' THEN 'No supply' ELSE 'Not planned' END AS PackingPlan,
       CASE WHEN b.PackingCode IN ('late', 'noSupply') THEN 'Yes' ELSE 'No' END AS PackingAtRisk,
       b.PlannedShipDate, b.PackDate, b.DaysLate, b.Blocking,
       CrunchCo_Views.ProductNames(b.Blocking) AS BlockingProducts
FROM (SELECT o.uid AS OrderId,
             o.customerId AS StoreId,
             COALESCE(c.name, o.customerId) AS Store,
             o.orderStatus AS OrderStatus,
             o.orderValue AS OrderValue,
             o.orderCurrency AS Currency,
             o.orderPlacedDate AS OrderPlaced,
             o.requestedDeliveryDate AS RequestedDelivery,
             o.committedShipDate AS CommittedShipDate,
             o.committedDeliveryDate AS CommittedDelivery,
             CAST(o.committedDeliveryDate AS DATE) AS CommittedDate,
             CASE WHEN o.orderStatus = 'Closed'
                  THEN (SELECT MAX(s.actualTimeOfArrival) FROM SC_Data.SalesShipment s
                        JOIN SC_Data.SalesShipmentLine l ON l.salesShipmentId = s.uid
                        WHERE l.salesOrderId = o.uid) END AS DeliveredAt,
             (SELECT COUNT(*) FROM SC_Data.SalesShipmentLine m
              WHERE m.salesOrderId = o.uid AND m.quantityShipped = 0) AS MissingItemLines,
             r.Status AS PackingCode,
             r.ShipDate AS PlannedShipDate,
             r.PackDate AS PackDate,
             r.DaysLate AS DaysLate,
             r.Blocking AS Blocking
      FROM SC_Data.SalesOrder o
      LEFT JOIN SC_Data.Customer c ON c.uid = o.customerId
      LEFT JOIN CrunchCo_Planning.OrderRisk r ON r.OrderId = o.uid) b
} ]
{

}
