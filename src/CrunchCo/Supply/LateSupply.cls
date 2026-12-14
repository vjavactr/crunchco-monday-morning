/// Task 1 - late supply that can still block baskets, at the as-of date:
/// <ul>
/// <li><b>inTransit</b>: shipments not arrived yet, more than 24 h past their committed arrival time
/// (same rule as the CrunchCoSupplierDelivery cube);</li>
/// <li><b>notShipped</b>: open or partially shipped purchase order lines with no shipment yet,
/// more than 24 h past their requested ship date.</li>
/// </ul>
/// <p>Each item tells Sam which baskets use the product and how much shippable stock is left
/// (FEFO rule of CrunchCo.Inventory.LotFinder), so the critical delays stand out.</p>
Class CrunchCo.Supply.LateSupply [ Abstract ]
{

/// Hours past the due time before an item counts as late
Parameter TOLERANCEHOURS = 24;

ClassMethod List(Output pResult As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        // Supplier and product names are cached per process: start each call with fresh data
        kill %CrunchCoLookup
        set tAsOfH = ##class(CrunchCo.Util.Config).AsOfH()
        set tAsOfEnd = $zdate(tAsOfH, 3)_" 23:59:59"
        set tCount = 0

        set tSQL = "SELECT s.uid AS shipmentId, s.supplierId, s.committedTimeOfArrival AS due, "_
                   "s.estimatedTimeOfArrival AS eta, l.purchaseOrderId, l.productId, l.quantityShipped AS qty "_
                   "FROM SC_Data.SupplyShipment s JOIN SC_Data.SupplyShipmentLine l ON l.supplyShipmentId = s.uid "_
                   "WHERE s.actualTimeOfArrival IS NULL AND s.committedTimeOfArrival < ?"
        set tSC = ..Collect("inTransit", tSQL, tAsOfEnd, .tSorted, .tCount)
        quit:$$$ISERR(tSC)

        set tSQL = "SELECT pol.uid AS lineId, po.uid AS purchaseOrderId, po.supplierId, po.requestedShipDate AS due, "_
                   "pol.productId, pol.quantity AS qty "_
                   "FROM SC_Data.PurchaseOrderLine pol JOIN SC_Data.PurchaseOrder po ON po.uid = pol.purchaseOrderId "_
                   "WHERE po.orderStatus IN ('Open', 'PartialShip') AND po.requestedShipDate < ? "_
                   "AND NOT EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.purchaseOrderLineId = pol.uid)"
        set tSC = ..Collect("notShipped", tSQL, tAsOfEnd, .tSorted, .tCount)
        quit:$$$ISERR(tSC)

        // Most late first
        set tItems = [], (tInTransit, tNotShipped, tStockOut) = 0
        set tKey = ""
        for {
            set tKey = $order(tSorted(tKey))
            quit:tKey=""
            set tSeq = ""
            for {
                set tSeq = $order(tSorted(tKey, tSeq), 1, tItem)
                quit:tSeq=""
                do tItems.%Push(tItem)
                if tItem.type = "inTransit" { set tInTransit = tInTransit + 1 } else { set tNotShipped = tNotShipped + 1 }
                set:tItem.stockOut tStockOut = tStockOut + 1
            }
        }
        set pResult = {
            "asOf": ($zdate(tAsOfH, 3)),
            "toleranceHours": (..#TOLERANCEHOURS),
            "summary": { "inTransitLines": (tInTransit), "notShippedLines": (tNotShipped), "linesWithoutShippableStock": (tStockOut) },
            "items": (tItems)
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Runs one query (one parameter: end of the as-of day), keeps the rows past the tolerance and
/// adds them to <var>pSorted</var>(-hoursLate, n).
ClassMethod Collect(pType As %String, pSQL As %String, pAsOfEnd As %String, ByRef pSorted, ByRef pCount As %Integer) As %Status
{
    set tResult = ##class(%SQL.Statement).%ExecDirect(, pSQL, pAsOfEnd)
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set tDue = tResult.%Get("due")
        set tHours = ##class(CrunchCo.BI.CubeUtil).HoursLate(tDue, "")
        continue:((tHours = "") || (tHours <= ..#TOLERANCEHOURS))
        set tProductId = tResult.%Get("productId")
        set tItem = {
            "type": (pType),
            "supplierId": (tResult.%Get("supplierId")),
            "supplier": (##class(CrunchCo.BI.CubeUtil).SupplierName(tResult.%Get("supplierId"))),
            "purchaseOrderId": (tResult.%Get("purchaseOrderId")),
            "productId": (tProductId),
            "product": (##class(CrunchCo.BI.CubeUtil).ProductName(tProductId)),
            "quantity": (+tResult.%Get("qty")),
            "dueAt": (tDue),
            "daysLate": ($normalize(tHours / 24, 1))
        }
        if pType = "inTransit" {
            do tItem.%Set("shipmentId", tResult.%Get("shipmentId"))
            do tItem.%Set("eta", tResult.%Get("eta"))
        } else {
            do tItem.%Set("purchaseOrderLineId", tResult.%Get("lineId"))
        }
        do tItem.%Set("usedInBaskets", ..Baskets(tProductId))
        set tStock = ..ShippableStock(tProductId)
        do tItem.%Set("shippableStock", tStock, "number")
        do tItem.%Set("stockOut", (tStock <= 0), "boolean")
        set pCount = pCount + 1
        set pSorted(-tHours, pCount) = tItem
    }
    quit $$$OK
}

/// Names of the baskets whose bill of materials uses the product, cached per process.
ClassMethod Baskets(pProductId As %String) As %DynamicArray
{
    if $data(%CrunchCoLookup("baskets", pProductId), tJSON) quit ##class(%DynamicArray).%FromJSON(tJSON)
    set tOut = []
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT b.productId FROM SC_Data.BOM b WHERE b.itemId = ? ORDER BY b.productId", pProductId)
    while tResult.%Next() {
        do tOut.%Push(##class(CrunchCo.BI.CubeUtil).ProductName(tResult.%Get("productId")))
    }
    set %CrunchCoLookup("baskets", pProductId) = tOut.%ToJSON()
    quit tOut
}

/// Shippable quantity of the product at the warehouse, cached per process.
ClassMethod ShippableStock(pProductId As %String) As %Numeric
{
    if $data(%CrunchCoLookup("stock", pProductId), tStock) quit tStock
    set tLocation = ##class(CrunchCo.Util.Config).Get("WarehouseLocationId")
    set tSC = ##class(CrunchCo.Inventory.LotFinder).FetchLots(pProductId, tLocation, .tLots)
    if $$$ISERR(tSC) quit ""
    set tStock = ##class(CrunchCo.Inventory.LotFinder).ShippableQuantity(tLots, ##class(CrunchCo.Util.Config).AsOfH(), ##class(CrunchCo.Util.Config).Get("MinShelfLifeDays", 21))
    set %CrunchCoLookup("stock", pProductId) = tStock
    quit tStock
}

}
