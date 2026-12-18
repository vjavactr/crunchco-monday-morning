/// Orders at risk and component outlook (step "Monday morning extras").
/// <p>Loads the SCO data (open store orders, bills of materials, stock lots, open purchase orders and
/// shipments in transit, demand plan), runs CrunchCo.Planning.Allocator and CrunchCo.Planning.Outlook,
/// stores the per-order result in CrunchCo.Planning.OrderRisk and the full result in
/// ^CrunchCo.Planning("last").</p>
/// <p>Expected arrival of supply, weighted by supplier reliability:</p>
/// <ul>
/// <li>in transit: estimated time of arrival (not before the day after the as-of date) plus the
/// supplier's average delay;</li>
/// <li>ordered, not shipped: requested delivery date, or the as-of date plus the supplier's average
/// transit time when later, plus the supplier's average delay.</li>
/// </ul>
Class CrunchCo.Planning.Service [ Abstract ]
{

/// Days after the as-of date covered by the plan (the dataset ends on 2027-01-31)
Parameter HORIZONDAYS = 52;

/// Runs the plan and returns the result (also stored as the last result).
ClassMethod Run(Output pResult As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        kill %CrunchCoLookup
        set tAsOfH = ##class(CrunchCo.Util.Config).AsOfH()
        set tMinShelf = ##class(CrunchCo.Util.Config).Get("MinShelfLifeDays", 21)
        set tHorizonH = tAsOfH + ..#HORIZONDAYS
        set tLocation = ##class(CrunchCo.Util.Config).Get("WarehouseLocationId")

        set tSC = ..SupplierStats(.tSuppliers)
        quit:$$$ISERR(tSC)
        set tSC = ..LoadBom(.tBom)
        quit:$$$ISERR(tSC)
        set tSC = ..LoadLots(tLocation, tAsOfH, .tLots)
        quit:$$$ISERR(tSC)
        set tSC = ..LoadInbound(tAsOfH, .tSuppliers, .tInbound)
        quit:$$$ISERR(tSC)
        set tSC = ..LoadOrders(tAsOfH, .tOrders)
        quit:$$$ISERR(tSC)

        // Orders at risk (the engine consumes its copies of lots and supply)
        merge tLotsA = tLots, tInboundA = tInbound
        set tPlan = ##class(CrunchCo.Planning.Allocator).Run(.tOrders, .tBom, .tLotsA, .tInboundA, tAsOfH, tMinShelf, tHorizonH)
        do ..Describe(tPlan, .tInbound, .tSuppliers)

        // Component outlook on the demand plan
        set tSC = ..LoadDemand(tAsOfH, tHorizonH, .tBom, .tWeeks, .tDemand)
        quit:$$$ISERR(tSC)
        set tOutlook = []
        set tPart = ""
        for {
            set tPart = $order(tBom("byPart", tPart))
            quit:tPart=""
            set tRow = ##class(CrunchCo.Planning.Outlook).Project(tPart, .tWeeks, .tDemand, .tLots, .tInbound, tMinShelf)
            do ..SuggestOrder(tRow, tAsOfH, .tSuppliers)
            do tOutlook.%Push(tRow)
        }

        set pResult = {
            "asOf": ($zdate(tAsOfH, 3)),
            "runAt": ($zdatetime($horolog, 3)),
            "horizon": ($zdate(tHorizonH, 3)),
            "assumptions": {
                "minShelfLifeDays": (+tMinShelf),
                "supplyArrival": "estimated arrival or requested delivery date, plus the supplier average delay",
                "orderPriority": "committed ship date"
            },
            "suppliers": (..SuppliersJSON(.tSuppliers)),
            "ordersAtRisk": (tPlan),
            "outlook": (tOutlook)
        }
        set tSC = ..Store(tPlan)
        quit:$$$ISERR(tSC)
        set ^CrunchCo.Planning("last") = pResult.%ToJSON()
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// The last stored result, computed if there is none yet.
ClassMethod Last(Output pResult As %DynamicObject) As %Status
{
    if $data(^CrunchCo.Planning("last"), tJSON) {
        set pResult = ##class(%DynamicObject).%FromJSON(tJSON)
        quit $$$OK
    }
    quit ..Run(.pResult)
}

/// Runs the plan and rebuilds the store order cube, so the KPI and its issues follow.
ClassMethod Refresh() As %Status
{
    set tSC = ..Run()
    quit:$$$ISERR(tSC) tSC
    kill %CrunchCoLookup
    quit ##class(%DeepSee.Utils).%BuildCube("CrunchCoSalesOrders", 0, 0)
}

/// pSuppliers(id) = $lb(name, delayDays, transitDays, leadDays, onTimeRate)
ClassMethod SupplierStats(Output pSuppliers) As %Status
{
    kill pSuppliers
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT s.supplierId, s.committedTimeOfArrival AS due, s.actualTimeOfArrival AS arr, s.actualShipDate AS shipped FROM SC_Data.SupplyShipment s WHERE s.actualTimeOfArrival IS NOT NULL")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set tId = tResult.%Get("supplierId")
        set tLate = ##class(CrunchCo.BI.CubeUtil).HoursLate(tResult.%Get("due"), tResult.%Get("arr"))
        if tLate '= "" {
            set tAgg(tId, "n") = $get(tAgg(tId, "n")) + 1
            set tAgg(tId, "delay") = $get(tAgg(tId, "delay")) + $select(tLate > 0: tLate, 1: 0)
            set:tLate<=24 tAgg(tId, "onTime") = $get(tAgg(tId, "onTime")) + 1
        }
        set tShip = ##class(CrunchCo.Util.Config).ToSeconds(tResult.%Get("shipped"))
        set tArr = ##class(CrunchCo.Util.Config).ToSeconds(tResult.%Get("arr"))
        if (tShip '= "") && (tArr '= "") {
            set tAgg(tId, "tn") = $get(tAgg(tId, "tn")) + 1
            set tAgg(tId, "transit") = $get(tAgg(tId, "transit")) + (tArr - tShip)
        }
    }
    // Lead time: order placed to arrival
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT po.supplierId, po.orderPlacedDate AS placed, MAX(s.actualTimeOfArrival) AS arr FROM SC_Data.PurchaseOrder po JOIN SC_Data.SupplyShipmentLine l ON l.purchaseOrderId = po.uid JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId WHERE s.actualTimeOfArrival IS NOT NULL GROUP BY po.uid")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set tId = tResult.%Get("supplierId")
        set tPlaced = ##class(CrunchCo.Util.Config).ToSeconds(tResult.%Get("placed"))
        set tArr = ##class(CrunchCo.Util.Config).ToSeconds(tResult.%Get("arr"))
        continue:((tPlaced = "") || (tArr = ""))
        set tAgg(tId, "ln") = $get(tAgg(tId, "ln")) + 1
        set tAgg(tId, "lead") = $get(tAgg(tId, "lead")) + (tArr - tPlaced)
    }
    set tId = ""
    for {
        set tId = $order(tAgg(tId))
        quit:tId=""
        set tN = $get(tAgg(tId, "n")), tTN = $get(tAgg(tId, "tn")), tLN = $get(tAgg(tId, "ln"))
        set pSuppliers(tId) = $listbuild(
            ##class(CrunchCo.BI.CubeUtil).SupplierName(tId),
            $select(tN: $normalize(tAgg(tId, "delay") / tN / 24, 1), 1: 0),
            $select(tTN: $normalize(tAgg(tId, "transit") / tTN / 86400, 1), 1: 3),
            $select(tLN: $normalize(tAgg(tId, "lead") / tLN / 86400, 1), 1: 7),
            $select(tN: $normalize($get(tAgg(tId, "onTime")) * 100 / tN, 1), 1: ""))
    }
    quit $$$OK
}

/// pBom(basket, component) = quantity; pBom("byPart", component) = ""
ClassMethod LoadBom(Output pBom) As %Status
{
    kill pBom
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT productId, itemId, quantity FROM SC_Data.BOM")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set pBom(tResult.%Get("productId"), tResult.%Get("itemId")) = +tResult.%Get("quantity")
        set pBom("byPart", tResult.%Get("itemId")) = ""
    }
    quit $$$OK
}

/// In-stock lots not expired at the as-of date: pLots(component, lotId) = $lb(available, expirationH)
ClassMethod LoadLots(pLocationId As %String, pAsOfH As %Integer, Output pLots) As %Status
{
    kill pLots
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, productId, quantity - COALESCE(quantityReserved, 0) AS available, CAST(expirationDate AS DATE) AS expDate FROM SC_Data.ProductInventory WHERE siteLocationId = ? AND quantity - COALESCE(quantityReserved, 0) > 0 AND (expirationDate IS NULL OR CAST(expirationDate AS DATE) > ?)", pLocationId, pAsOfH)
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set pLots(tResult.%Get("productId"), tResult.%Get("uid")) = $listbuild(+tResult.%Get("available"), tResult.%Get("expDate"))
    }
    quit $$$OK
}

/// pInbound(component, key) = $lb(quantity, expectedArrivalH, supplierId, reference, kind)
ClassMethod LoadInbound(pAsOfH As %Integer, ByRef pSuppliers, Output pInbound) As %Status
{
    kill pInbound
    // In transit
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT l.uid, l.productId, l.quantityShipped AS qty, l.purchaseOrderId AS po, s.uid AS shipment, s.supplierId, COALESCE(s.estimatedTimeOfArrival, s.committedTimeOfArrival) AS eta FROM SC_Data.SupplyShipmentLine l JOIN SC_Data.SupplyShipment s ON s.uid = l.supplyShipmentId WHERE s.actualTimeOfArrival IS NULL AND l.quantityShipped > 0")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set tSup = tResult.%Get("supplierId")
        set tBase = ..Day(tResult.%Get("eta")), tFloor = pAsOfH + 1
        set:((tBase = "") || (tBase < tFloor)) tBase = tFloor
        set tDay = tBase + ..Ceiling($listget($get(pSuppliers(tSup)), 2))
        set pInbound(tResult.%Get("productId"), "S:"_tResult.%Get("uid")) = $listbuild(+tResult.%Get("qty"), tDay, tSup, tResult.%Get("shipment"), "inTransit")
    }
    // Ordered, not shipped yet
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT pol.uid, pol.productId, pol.quantity AS qty, po.uid AS po, po.supplierId, po.requestedDeliveryDate AS req FROM SC_Data.PurchaseOrderLine pol JOIN SC_Data.PurchaseOrder po ON po.uid = pol.purchaseOrderId WHERE po.orderStatus IN ('Open', 'PartialShip') AND NOT EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine x WHERE x.purchaseOrderLineId = pol.uid)")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set tSup = tResult.%Get("supplierId"), tStats = $get(pSuppliers(tSup))
        set tBase = ..Day(tResult.%Get("req")), tFloor = pAsOfH + ..Ceiling($listget(tStats, 3, 3))
        set:((tBase = "") || (tBase < tFloor)) tBase = tFloor
        set tDay = tBase + ..Ceiling($listget(tStats, 2))
        set pInbound(tResult.%Get("productId"), "P:"_tResult.%Get("uid")) = $listbuild(+tResult.%Get("qty"), tDay, tSup, tResult.%Get("po"), "ordered")
    }
    quit $$$OK
}

/// Open store orders (all lines) and partly shipped ones (lines with nothing shipped yet), by
/// committed ship date: pOrders(seq) = $lb(orderId, shipH, store), pOrders(seq, "lines", basket) = quantity
ClassMethod LoadOrders(pAsOfH As %Integer, Output pOrders) As %Status
{
    kill pOrders
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT so.uid, so.customerId, so.orderStatus, COALESCE(so.committedShipDate, so.requestedShipDate) AS ship, so.orderPlacedDate AS placed, l.uid AS lineId, l.productId, l.quantity FROM SC_Data.SalesOrder so JOIN SC_Data.SalesOrderLine l ON l.salesOrderId = so.uid WHERE so.orderStatus IN ('Open', 'PartialShip') AND (so.orderStatus = 'Open' OR NOT EXISTS (SELECT 1 FROM SC_Data.SalesShipmentLine x WHERE x.salesOrderLineId = l.uid AND x.quantityShipped > 0)) ORDER BY ship, placed, so.uid")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    set tSeq = 0, tLast = ""
    while tResult.%Next() {
        set tId = tResult.%Get("uid")
        if tId '= tLast {
            set tSeq = tSeq + 1, tLast = tId
            set pOrders(tSeq) = $listbuild(tId, ..Day(tResult.%Get("ship")), ##class(CrunchCo.BI.CubeUtil).CustomerName(tResult.%Get("customerId")))
        }
        set pOrders(tSeq, "lines", tResult.%Get("productId")) = $get(pOrders(tSeq, "lines", tResult.%Get("productId"))) + tResult.%Get("quantity")
    }
    quit $$$OK
}

/// Weeks after the as-of date and the forecast need of each component per week.
/// Each demand plan row (start, length in days, baskets) is spread evenly over its days; only the
/// days after the as-of date count. pWeeks(n) = week start; pDemand(component, n) = units.
ClassMethod LoadDemand(pAsOfH As %Integer, pHorizonH As %Integer, ByRef pBom, Output pWeeks, Output pDemand) As %Status
{
    kill pWeeks, pDemand
    set tFirstH = pAsOfH + 1
    for n = 1:1:((pHorizonH - tFirstH) \ 7 + 1) { set pWeeks(n) = tFirstH + ((n - 1) * 7) }
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT productId, CAST(startDate AS DATE) AS startH, timeFrameDays, quantity FROM SC_Data.DemandPlan")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        set tBasket = tResult.%Get("productId"), tDays = +tResult.%Get("timeFrameDays")
        set:tDays<=0 tDays = 7
        set tPerDay = tResult.%Get("quantity") / tDays
        for tDay = tResult.%Get("startH"):1:(tResult.%Get("startH") + tDays - 1) {
            continue:((tDay < tFirstH) || (tDay > pHorizonH))
            set n = (tDay - tFirstH) \ 7 + 1
            set tPart = ""
            for {
                set tPart = $order(pBom(tBasket, tPart), 1, tPer)
                quit:tPart=""
                set pDemand(tPart, n) = $get(pDemand(tPart, n)) + (tPerDay * tPer)
            }
        }
    }
    // Whole units
    set tPart = ""
    for {
        set tPart = $order(pDemand(tPart))
        quit:tPart=""
        set n = ""
        for {
            set n = $order(pDemand(tPart, n), 1, tQty)
            quit:n=""
            set pDemand(tPart, n) = ..Ceiling(tQty)
        }
    }
    quit $$$OK
}

/// Adds names, the supplier with the best on-time rate for each short component, and the next supply.
ClassMethod Describe(pPlan As %DynamicObject, ByRef pInbound, ByRef pSuppliers)
{
    set tIter = pPlan.orders.%GetIterator()
    while tIter.%GetNext(, .tOrder) {
        set tB = tOrder.blocking.%GetIterator()
        while tB.%GetNext(, .tItem) {
            do tItem.%Set("product", ##class(CrunchCo.BI.CubeUtil).ProductName(tItem.component))
            set tNext = ..NextSupply(tItem.component, .pInbound)
            if tNext '= "" {
                do tItem.%Set("nextSupplier", $listget($get(pSuppliers($listget(tNext, 3))), 1, $listget(tNext, 3)))
                do tItem.%Set("nextSupplyKind", $listget(tNext, 5))
            }
        }
    }
    // Components that block at least one order, with the number of orders blocked
    set tByPart = {}
    set tIter = pPlan.orders.%GetIterator()
    while tIter.%GetNext(, .tOrder) {
        set tB = tOrder.blocking.%GetIterator()
        while tB.%GetNext(, .tItem) {
            set tRow = tByPart.%Get(tItem.component)
            if '$isobject(tRow) {
                set tRow = { "component": (tItem.component), "product": (tItem.product), "ordersBlocked": 0, "firstShipDate": (tOrder.shipDate) }
                do tByPart.%Set(tItem.component, tRow)
            }
            do tRow.%Set("ordersBlocked", tRow.ordersBlocked + 1)
        }
    }
    set tList = [], tIter = tByPart.%GetIterator()
    while tIter.%GetNext(, .tRow) { do tList.%Push(tRow) }
    do pPlan.%Set("blockingComponents", tList)
}

/// Earliest expected supply of a component: $lb(quantity, day, supplierId, reference, kind)
ClassMethod NextSupply(pPart As %String, ByRef pInbound) As %List
{
    set tBest = "", k = ""
    for {
        set k = $order(pInbound(pPart, k), 1, tIn)
        quit:k=""
        set:((tBest = "") || ($listget(tIn, 2) < $listget(tBest, 2))) tBest = tIn
    }
    quit tBest
}

/// For a component that runs short: how much to order, from which supplier, by when, and the
/// options (pRow.supplierOptions, see RankSuppliers): every supplier that delivered the component,
/// the recommended one first. The suggested order is the recommended option.
ClassMethod SuggestOrder(pRow As %DynamicObject, pAsOfH As %Integer, ByRef pSuppliers)
{
    do pRow.%Set("product", ##class(CrunchCo.BI.CubeUtil).ProductName(pRow.component))
    quit:pRow.peakBacklog<=0
    // Suppliers that delivered the component, with their average unit price on those orders
    kill tCandidates
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT po.supplierId, SUM(pol.value) AS amount, SUM(pol.quantity) AS units FROM SC_Data.PurchaseOrderLine pol JOIN SC_Data.PurchaseOrder po ON po.uid = pol.purchaseOrderId WHERE pol.productId = ? GROUP BY po.supplierId", pRow.component)
    while tResult.%Next() {
        set tUnits = +tResult.%Get("units"), tAmount = tResult.%Get("amount")
        set tCandidates(tResult.%Get("supplierId")) = $select((tUnits > 0) && (tAmount '= ""): tAmount / tUnits, 1: "")
    }
    set tNeedH = $zdateh(pRow.firstShortWeek, 3)
    set tOptions = ..RankSuppliers(.tCandidates, pRow.peakBacklog, pAsOfH, tNeedH, .pSuppliers)
    if tOptions.%Size() = 0 {
        // No purchase history for the component: a week of lead time, no supplier named
        set tByH = tNeedH - 7
        set tBest = { "supplierId": "", "supplier": "", "leadTimeDays": 7, "orderBy": ($zdate($select(tByH < pAsOfH: pAsOfH, 1: tByH), 3)) }
        do tBest.%Set("urgent", (tByH <= pAsOfH), "boolean")
    } else {
        set tBest = tOptions.%Get(0)
    }
    set tSuggest = {
        "quantity": (pRow.peakBacklog),
        "supplierId": (tBest.supplierId),
        "supplier": (tBest.supplier),
        "leadTimeDays": (tBest.leadTimeDays),
        "orderBy": (tBest.orderBy)
    }
    do tSuggest.%Set("urgent", tBest.urgent, "boolean")
    do pRow.%Set("suggestedOrder", tSuggest)
    do pRow.%Set("supplierOptions", tOptions)
}

/// Pure (no database access, unit tested). The suppliers of a component that runs short, ranked.
/// <var>pCandidates</var>(supplierId) = average unit price paid ("" when unknown);
/// <var>pSuppliers</var>(supplierId) = $lb(name, delayDays, transitDays, leadDays, onTimeRate) (SupplierStats).
/// An order placed by the as-of date arrives after the supplier's average lead time (order placed to
/// arrival, so its usual delays included). The options that arrive by <var>pNeedH</var> (the first
/// short week) come first, most reliable first (on-time rate, then lead time); then the others,
/// earliest arrival first. The first option is the recommended one.
/// Each option: { supplierId, supplier, onTimeRate, averageDelayDays, leadTimeDays, orderBy, arrivesBy,
/// inTime, urgent, unitPrice, cost, recommended }.
ClassMethod RankSuppliers(ByRef pCandidates, pQuantity As %Numeric, pAsOfH As %Integer, pNeedH As %Integer, ByRef pSuppliers) As %DynamicArray
{
    set tId = ""
    for {
        set tId = $order(pCandidates(tId), 1, tPrice)
        quit:tId=""
        set tStats = $get(pSuppliers(tId))
        set tLead = ..Ceiling($listget(tStats, 4, 7)), tRate = $listget(tStats, 5)
        set tByH = pNeedH - tLead, tInTime = (tByH >= pAsOfH)
        set tRateKey = $select(tRate = "": 1, 1: -tRate)
        set tSort('tInTime, $select(tInTime: tRateKey, 1: tLead), $select(tInTime: tLead, 1: tRateKey), tId) = $listbuild(tStats, tLead, tRate, tByH, tInTime, tPrice)
    }
    set tOut = [], (k1, k2, k3, tId) = ""
    for {
        set k1 = $order(tSort(k1))
        quit:k1=""
        for {
            set k2 = $order(tSort(k1, k2))
            quit:k2=""
            for {
                set k3 = $order(tSort(k1, k2, k3))
                quit:k3=""
                for {
                    set tId = $order(tSort(k1, k2, k3, tId), 1, tV)
                    quit:tId=""
                    set tStats = $listget(tV, 1), tByH = $listget(tV, 4), tPrice = $listget(tV, 6)
                    set tOption = {
                        "supplierId": (tId),
                        "supplier": ($listget(tStats, 1, tId)),
                        "onTimeRate": ($listget(tV, 3)),
                        "averageDelayDays": (+$listget(tStats, 2)),
                        "leadTimeDays": (+$listget(tStats, 4, 7)),
                        "orderBy": ($zdate($select(tByH < pAsOfH: pAsOfH, 1: tByH), 3)),
                        "arrivesBy": ($zdate(pAsOfH + $listget(tV, 2), 3)),
                        "unitPrice": ($select(tPrice = "": "", 1: $normalize(tPrice, 2))),
                        "cost": ($select(tPrice = "": "", 1: $normalize(tPrice * pQuantity, 0)))
                    }
                    do tOption.%Set("inTime", $listget(tV, 5), "boolean")
                    do tOption.%Set("urgent", (tByH <= pAsOfH), "boolean")
                    do tOption.%Set("recommended", (tOut.%Size() = 0), "boolean")
                    do:$listget(tV, 3)="" tOption.%Set("onTimeRate", "", "null")
                    do:tPrice="" tOption.%Set("unitPrice", "", "null"), tOption.%Set("cost", "", "null")
                    do tOut.%Push(tOption)
                }
            }
        }
    }
    quit tOut
}

ClassMethod SuppliersJSON(ByRef pSuppliers) As %DynamicArray
{
    set tOut = [], tId = ""
    for {
        set tId = $order(pSuppliers(tId), 1, tS)
        quit:tId=""
        do tOut.%Push({ "supplierId": (tId), "supplier": ($listget(tS, 1)), "averageDelayDays": (+$listget(tS, 2)), "transitDays": (+$listget(tS, 3)), "leadTimeDays": (+$listget(tS, 4)), "onTimeRate": (+$listget(tS, 5)) })
    }
    quit tOut
}

/// Replaces the stored per-order results.
ClassMethod Store(pPlan As %DynamicObject) As %Status
{
    set tSC = ##class(CrunchCo.Planning.OrderRisk).%KillExtent()
    quit:$$$ISERR(tSC) tSC
    set tNow = $zdatetime($horolog, 3)
    set tIter = pPlan.orders.%GetIterator()
    while tIter.%GetNext(, .tOrder) {
        set tRow = ##class(CrunchCo.Planning.OrderRisk).%New()
        set tRow.OrderId = tOrder.orderId
        set tRow.Status = tOrder.status
        set tRow.ShipDate = $zdateh(tOrder.shipDate, 3)
        set:tOrder.packDate'="" tRow.PackDate = $zdateh(tOrder.packDate, 3)
        set tRow.DaysLate = tOrder.daysLate
        set tParts = "", tB = tOrder.blocking.%GetIterator()
        while tB.%GetNext(, .tItem) { set tParts = tParts_$select(tParts = "": "", 1: ",")_tItem.component }
        set tRow.Blocking = tParts
        set tRow.RunAt = tNow
        set tSC = tRow.%Save()
        quit:$$$ISERR(tSC)
    }
    quit tSC
}

/// Timestamp or date to $horolog day, "" when empty
ClassMethod Day(pValue As %String) As %String
{
    set tSec = ##class(CrunchCo.Util.Config).ToSeconds(pValue)
    quit $select(tSec = "": "", 1: tSec \ 86400)
}

ClassMethod Ceiling(pValue As %Numeric) As %Integer
{
    set tInt = pValue \ 1
    quit $select(pValue > tInt: tInt + 1, 1: tInt)
}

}
