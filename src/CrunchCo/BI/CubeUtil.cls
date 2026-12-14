/// Helpers called from the CrunchCo cube expressions.
/// <p>SCO's own SC.Core.Util.CubeUtil helpers compare with the system date. These compare with the
/// configured as-of date (2026-12-11 for the contest snapshot), so the numbers match what Sam
/// sees on the snapshot day. Lookups use dynamic SQL so a column name mismatch surfaces at cube
/// build time with a clear message instead of breaking compilation.</p>
Class CrunchCo.BI.CubeUtil [ Abstract ]
{

/// Hours between a due time and the actual arrival.
/// Not arrived yet: hours overdue at the end of the as-of day, or "" (pending) when not due yet.
ClassMethod HoursLate(pDue As %String, pActual As %String) As %String
{
    set tDue = ##class(CrunchCo.Util.Config).ToSeconds(pDue)
    quit:tDue="" ""
    set tActual = ##class(CrunchCo.Util.Config).ToSeconds(pActual)
    if tActual = "" {
        set tAsOf = ##class(CrunchCo.Util.Config).AsOfEndSeconds()
        quit:tAsOf<=tDue ""
        set tActual = tAsOf
    }
    quit $normalize((tActual - tDue) / 3600, 1)
}

/// "Yes" when the shipment can be judged on time or late (delivered, or overdue), else "No".
/// Used as the denominator of percentage KPIs: SCO 1.7.3 only accepts single-member KPI
/// conditions, so "OnTime or Late" has to be a member of its own.
ClassMethod IsEvaluated(pDue As %String, pActual As %String) As %String
{
    quit $select(..HoursLate(pDue, pActual) = "": "No", 1: "Yes")
}

/// "Yes" when the shipment has arrived (actual time of arrival set), else "No".
ClassMethod IsArrived(pActual As %String) As %String
{
    quit $select(pActual = "": "No", 1: "Yes")
}

/// Days from the as-of date to an expiration date (negative or 0 = expired).
ClassMethod DaysToExpiry(pExpiration As %String) As %String
{
    set tSeconds = ##class(CrunchCo.Util.Config).ToSeconds(pExpiration)
    quit:tSeconds="" ""
    quit (tSeconds \ 86400) - ##class(CrunchCo.Util.Config).AsOfH()
}

/// "Yes" when quantity minus reserved quantity is positive.
ClassMethod InStock(pQuantity As %String, pReserved As %String) As %String
{
    quit $select((pQuantity - pReserved) > 0: "Yes", 1: "No")
}

/// "Yes" when the product category is listed in HumiditySensitiveCategories.
ClassMethod HumiditySensitive(pProductId As %String) As %String
{
    set tCategory = ..ProductCategory(pProductId)
    set tList = $listfromstring(##class(CrunchCo.Util.Config).Get("HumiditySensitiveCategories"), ",")
    quit $select($listfind(tList, tCategory): "Yes", 1: "No")
}

/// Hours between a weather reading and the latest observation of its location (positive = ahead),
/// "" when the reading does not come from the same source (live weather or the mock) as that observation.
ClassMethod HoursAheadOfLatest(pLocationId As %String, pObservedAt As %String, pSource As %String) As %String
{
    // Latest observation = the observation of the most recent poll, as "timestamp|source"
    set tLatest = ..Lookup("SELECT TOP 1 ObservedAt || '|' || Source FROM CrunchCo_Weather.Reading WHERE LocationId = ? AND IsForecast = 0 ORDER BY FetchedAt DESC, ObservedAt DESC", pLocationId, "")
    quit:$piece(tLatest, "|", 2)'=pSource ""
    set tLatestSec = ##class(CrunchCo.Util.Config).ToSeconds($piece(tLatest, "|"))
    set tSec = ##class(CrunchCo.Util.Config).ToSeconds(pObservedAt)
    quit:((tLatestSec = "") || (tSec = "")) ""
    quit $normalize((tSec - tLatestSec) / 3600, 1)
}

/// "Yes" for the latest observation of the location (the current humidity), else "No".
ClassMethod IsLatestObservation(pLocationId As %String, pObservedAt As %String, pIsForecast As %Boolean, pSource As %String) As %String
{
    quit:pIsForecast "No"
    quit $select(..HoursAheadOfLatest(pLocationId, pObservedAt, pSource) = 0: "Yes", 1: "No")
}

/// "Next48h" for forecast hours in the 48 hours after the latest observation, else "Other".
ClassMethod ForecastWindow(pLocationId As %String, pObservedAt As %String, pIsForecast As %Boolean, pSource As %String) As %String
{
    quit:'pIsForecast "Other"
    set tHours = ..HoursAheadOfLatest(pLocationId, pObservedAt, pSource)
    quit $select(tHours = "": "Other", (tHours > 0) && (tHours <= 48): "Next48h", 1: "Other")
}

/// When a sales order was delivered: latest arrival of its shipments once the order is Closed,
/// "" while it is still open, shipped or in transit.
ClassMethod SalesOrderDeliveredAt(pOrderId As %String, pOrderStatus As %String) As %String
{
    quit:pOrderStatus'="Closed" ""
    quit ..Lookup("SELECT MAX(s.actualTimeOfArrival) FROM SC_Data.SalesShipment s JOIN SC_Data.SalesShipmentLine l ON l.salesShipmentId = s.uid WHERE l.salesOrderId = ?", pOrderId, "")
}

/// Hours late of a sales order against a due date (see HoursLate and SalesOrderDeliveredAt).
ClassMethod SalesOrderHoursLate(pOrderId As %String, pOrderStatus As %String, pDue As %String) As %String
{
    quit ..HoursLate(pDue, ..SalesOrderDeliveredAt(pOrderId, pOrderStatus))
}

/// "Yes" when the order can be judged on time or late against the committed date, else "No".
ClassMethod SalesOrderEvaluated(pOrderId As %String, pOrderStatus As %String, pDue As %String) As %String
{
    quit $select(..SalesOrderHoursLate(pOrderId, pOrderStatus, pDue) = "": "No", 1: "Yes")
}

/// "Yes" when the order is delivered (Closed), else "No".
ClassMethod SalesOrderDelivered(pOrderStatus As %String) As %String
{
    quit $select(pOrderStatus = "Closed": "Yes", 1: "No")
}

/// Number of shipment lines of the order shipped with quantity 0: an item missing from the basket.
ClassMethod MissingItemLines(pOrderId As %String) As %Integer
{
    quit +..Lookup("SELECT COUNT(*) FROM SC_Data.SalesShipmentLine WHERE salesOrderId = ? AND quantityShipped = 0", pOrderId, 0)
}

/// Packing plan status of a store order (CrunchCo.Planning.OrderRisk): onTime, late, noSupply,
/// or notPlanned for orders already shipped or delivered.
ClassMethod PackingRisk(pOrderId As %String) As %String
{
    quit ..Lookup("SELECT Status FROM CrunchCo_Planning.OrderRisk WHERE OrderId = ?", pOrderId, "notPlanned")
}

/// "Yes" when the order cannot be packed on its ship date (late or no supply), else "No".
ClassMethod PackingAtRisk(pOrderId As %String) As %String
{
    set tStatus = ..PackingRisk(pOrderId)
    quit $select((tStatus = "late") || (tStatus = "noSupply"): "Yes", 1: "No")
}

ClassMethod CustomerName(pCustomerId As %String) As %String
{
    quit ..Lookup("SELECT name FROM SC_Data.Customer WHERE uid = ?", pCustomerId, pCustomerId)
}

ClassMethod SalesOrderPlacedDate(pOrderId As %String) As %String
{
    quit ..Lookup("SELECT orderPlacedDate FROM SC_Data.SalesOrder WHERE uid = ?", pOrderId, "")
}

ClassMethod ProductFamily(pProductId As %String) As %String
{
    quit ..Lookup("SELECT productFamily FROM SC_Data.Product WHERE uid = ?", pProductId, "")
}

ClassMethod SupplierName(pSupplierId As %String) As %String
{
    quit ..Lookup("SELECT name FROM SC_Data.Supplier WHERE uid = ?", pSupplierId, pSupplierId)
}

ClassMethod ProductName(pProductId As %String) As %String
{
    quit ..Lookup("SELECT name FROM SC_Data.Product WHERE uid = ?", pProductId, pProductId)
}

ClassMethod ProductCategory(pProductId As %String) As %String
{
    quit ..Lookup("SELECT productCategory FROM SC_Data.Product WHERE uid = ?", pProductId, "")
}

/// Runs a one-column, one-parameter query, cached per process for the duration of a cube build.
ClassMethod Lookup(pSQL As %String, pKey As %String, pDefault As %String = "") As %String
{
    quit:pKey="" pDefault
    if $data(%CrunchCoLookup(pSQL, pKey), tValue) quit tValue
    set tValue = pDefault
    set tResult = ##class(%SQL.Statement).%ExecDirect(, pSQL, pKey)
    if (tResult.%SQLCODE >= 0) && tResult.%Next() {
        set tValue = tResult.%GetData(1)
        set:tValue="" tValue = pDefault
    }
    set %CrunchCoLookup(pSQL, pKey) = tValue
    quit tValue
}

}
