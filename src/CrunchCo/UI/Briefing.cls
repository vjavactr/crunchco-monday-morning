/// The Monday Morning briefing: everything Sam needs on one screen, in one call
/// (GET /crunchco/api/v1/briefing). Actions first, then the KPIs, the charts and the lists.
Class CrunchCo.UI.Briefing [ Abstract ]
{

/// Number of rows of each list sent to the page (the summaries count everything)
Parameter LISTSIZE = 10;

ClassMethod Build(Output pResult As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        kill %CrunchCoLookup
        set tLocation = ##class(CrunchCo.Util.Config).Get("WarehouseLocationId")
        set tAsOfH = ##class(CrunchCo.Util.Config).AsOfH()
        set pResult = {
            "asOf": ($zdate(tAsOfH, 3)),
            "generatedAt": ($zdatetime($horolog, 3)),
            "location": { "id": (tLocation), "name": (..LocationName(tLocation)) }
        }

        // KPIs, read through SCO's KPI engine
        set tKpis = {
            "supplierOnTime": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoSupplierOnTimeRate", "supplier")),
            "lateShipments": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoLateShipmentsInTransit")),
            "storeOnTime": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoSalesOnTimeRate")),
            "lateOrders": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoLateSalesOrders")),
            "missingItems": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoOrdersMissingItems")),
            "ordersAtRisk": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoOrdersAtRisk")),
            "expiringSoon": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoInventoryExpiringSoon", "category")),
            "expiredLots": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoExpiredStock")),
            "humidityNow": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoWarehouseHumidityNow")),
            "humidHours": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoWarehouseHumidityHigh")),
            "revenue": (##class(CrunchCo.UI.KpiReader).Read("CrunchCoRevenue", "product"))
        }
        do pResult.%Set("kpis", tKpis)

        set tSC = ##class(CrunchCo.Weather.Status).Get(tLocation, .tHumidity)
        quit:$$$ISERR(tSC)
        set tSC = ##class(CrunchCo.Weather.Reading).LatestReadings(tLocation, .tReadings)
        quit:$$$ISERR(tSC)
        do tHumidity.%Set("readings", tReadings)
        do pResult.%Set("humidity", tHumidity)

        set tSC = ##class(CrunchCo.Supply.LateSupply).List(.tLate)
        quit:$$$ISERR(tSC)
        do pResult.%Set("lateSupply", tLate)

        set tSC = ..LateOrders(.tLateOrders)
        quit:$$$ISERR(tSC)
        do pResult.%Set("lateOrders", tLateOrders)

        set tSC = ..ExpiredLots(tLocation, tAsOfH, .tExpired)
        quit:$$$ISERR(tSC)
        do pResult.%Set("expiredLots", tExpired)

        set tSC = ..Planning(.tPlanning)
        quit:$$$ISERR(tSC)
        do pResult.%Set("planning", tPlanning)

        // Stock against the inventory thresholds, and stock by days left before expiry
        set tSC = ##class(CrunchCo.Inventory.StockLevels).Build(tLocation, tAsOfH, ##class(CrunchCo.Util.Config).Get("MinShelfLifeDays", 21), .tLevels)
        quit:$$$ISERR(tSC)
        set tIter = tPlanning.reorders.%GetIterator()
        while tIter.%GetNext(, .tR) { set tReorder(tR.component) = "" }
        set tIter = tLevels.belowMinimum.%GetIterator()
        while tIter.%GetNext(, .tRow) { do tRow.%Set("reorderPlanned", $data(tReorder(tRow.component)) > 0, "boolean") }
        do pResult.%Set("stockLevels", tLevels)

        do pResult.%Set("issues", ..OpenIssues())
        do pResult.%Set("actions", ..Actions(pResult))
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// What to do today, most urgent first. Each action: { severity (critical, serious, warning), title, detail, section }.
ClassMethod Actions(pData As %DynamicObject) As %DynamicArray
{
    set tActions = []
    set tHumidity = pData.humidity
    if tHumidity.level = "HIGH" {
        set tA = tHumidity.assessment
        set tZone = $select($isobject(tHumidity.zone): tHumidity.zone.name, 1: "the draft zones")
        set tSafe = tHumidity.safestZone
        // Lots of the zone in alert; zones on watch are named in the detail
        set (tLotCount, tQty) = 0, tWatch = ""
        if $isobject(tHumidity.zone) {
            set tIter = tHumidity.zones.%GetIterator()
            while tIter.%GetNext(, .tZ) {
                if tZ.zoneId = tHumidity.zone.zoneId { set tLotCount = tZ.sensitiveLots, tQty = tZ.sensitiveUnits continue }
                continue:((tZ.assessment.level '= "WATCH") || (tZ.sensitiveLots = 0))
                set tWatch = tWatch_$select(tWatch = "": "", 1: "; ")_tZ.name_" on watch (peak "_tZ.assessment.maxForecastHumidity_"%, "_tZ.sensitiveLots_" lots)"
            }
        } else {
            set tIter = tHumidity.exposedLots.%GetIterator()
            while tIter.%GetNext(, .tLot) { set tLotCount = tLotCount + 1, tQty = tQty + tLot.availableQuantity }
        }
        do tActions.%Push({
            "severity": "critical",
            "title": ("Damp air ahead in "_tZone_": protect "_tLotCount_" cookie and candy lots"),
            "detail": (tA.forecastHoursAboveHigh_" humid hours from "_..When(tA.firstHighHourAt)_", peak "_tA.maxForecastHumidity_"% "_..When(tA.maxForecastAt)_" (zone sensor model). Move "_$fnumber(tQty, ",")_" units "_$select(tSafe = "": "away from the dock doors", 1: "to "_tSafe)_" and pack them first."_$select(tWatch = "": "", 1: " "_tWatch_".")),
            "section": "humidity"
        })
    }
    set tExpired = pData.expiredLots
    if tExpired.count > 0 {
        do tActions.%Push({
            "severity": "critical",
            "title": ("Remove "_tExpired.count_" expired lots from the shelves"),
            "detail": ($fnumber(tExpired.quantity, ",")_" units past their expiration date are still in stock. SCO raised one issue per lot."),
            "section": "expired"
        })
    }
    set tPlan = pData.planning
    if tPlan.reorders.%Size() > 0 {
        set tFirst = tPlan.reorders.%Get(0), tS = tFirst.suggestedOrder
        set tOthers = ""
        for i = 1:1:tPlan.reorders.%Size() - 1 {
            set tR = tPlan.reorders.%Get(i)
            set tOthers = tOthers_$select(tOthers = "": "", 1: "; ")_tR.product_" from "_..DayName(tR.firstShortWeek)
        }
        do tActions.%Push({
            "severity": ($select(tS.urgent: "critical", 1: "serious")),
            "title": ("Order "_$fnumber(tS.quantity, ",")_" "_tFirst.product_" from "_tS.supplier_" by "_..DayName(tS.orderBy)),
            "detail": ("On the demand plan it runs out from the week of "_..DayName(tFirst.firstShortWeek)_"; the supplier needs about "_$fnumber(tS.leadTimeDays, "", 0)_" days."_..OptionsNote(tFirst)_$select(tOthers = "": "", 1: " Also running short by the end of January: "_tOthers_".")),
            "section": "plan"
        })
    }
    if tPlan.summary.atRisk > 0 {
        set tB = tPlan.blockingComponents.%Get(0)
        do tActions.%Push({
            "severity": "serious",
            "title": (tPlan.summary.atRisk_" store orders cannot be packed on their ship date"),
            "detail": ("Short: "_tB.product_" for "_tB.ordersBlocked_" orders"_$select(tPlan.blockingComponents.%Size() > 1: " (and "_(tPlan.blockingComponents.%Size() - 1)_" more components)", 1: "")_". "_$select(tPlan.summary.noSupply > 0: tPlan.summary.noSupply_" have no supply planned yet, the others", 1: "All of them")_" can be packed by "_..DayName(tPlan.summary.lastPackDate)_" with the supply on its way."),
            "section": "plan"
        })
    }
    set tLevels = pData.stockLevels
    if $isobject(tLevels) && (tLevels.belowMinimum.%Size() > 0) {
        set (tOpen, tList) = "", tN = tLevels.belowMinimum.%Size()
        set tIter = tLevels.belowMinimum.%GetIterator()
        while tIter.%GetNext(.tKey, .tRow) {
            set:('tRow.covered && 'tRow.reorderPlanned) tOpen = tOpen + 1
            continue:tKey>3
            set tList = tList_$select(tList = "": "", 1: "; ")_tRow.product_" "_$fnumber(tRow.shippable, ",")_" of "_$fnumber(tRow.minimum, ",")
        }
        if tN > 4 set tList = tList_" and "_(tN - 4)_" more"
        set tFirstArrival = ""
        set tIter = tLevels.belowMinimum.%GetIterator()
        while tIter.%GetNext(, .tRow) { set:((tRow.nextArrival '= "") && ((tFirstArrival = "") || (tRow.nextArrival ']] tFirstArrival))) tFirstArrival = tRow.nextArrival }
        do tActions.%Push({
            "severity": ($select(+tOpen: "serious", 1: "warning")),
            "title": ($select(+tOpen: "Restock "_tOpen_" of "_tN_" components below their minimum stock", 1: tN_" components are below their minimum stock, covered by the supply on its way")),
            "detail": ("Shippable stock ("_tLevels.minShelfLifeDays_" days of shelf life or more) against the minimum of the inventory thresholds: "_tList_"."_$select(+tOpen: " Nothing on the way covers "_$select(tOpen = 1: "one of them", 1: tOpen_" of them")_".", tFirstArrival '= "": " First arrivals "_..DayName(tFirstArrival)_".", 1: "")),
            "section": "levels"
        })
    }
    set tLate = pData.lateSupply
    if tLate.items.%Size() > 0 {
        // The supplier with the most late lines first
        set tIter = tLate.items.%GetIterator()
        while tIter.%GetNext(, .tItem) {
            set tBy(tItem.supplier) = $get(tBy(tItem.supplier)) + 1
            set:tItem.daysLate>$get(tMax(tItem.supplier)) tMax(tItem.supplier) = tItem.daysLate
        }
        set tName = "" for { set tName = $order(tBy(tName), 1, tN) quit:tName=""  set tSort(-tN, tName) = "" }
        set tTop = $order(tSort("")), tSupplier = $order(tSort(tTop, ""))
        do tActions.%Push({
            "severity": "serious",
            "title": ("Chase "_tSupplier_": "_(-tTop)_" late lines, up to "_tMax(tSupplier)_" days"),
            "detail": (tLate.summary.inTransitLines_" lines in transit past their committed arrival and "_tLate.summary.notShippedLines_" order lines not shipped, across all suppliers."),
            "section": "supply"
        })
    }
    set tOrders = pData.lateOrders
    if tOrders.count > 0 {
        do tActions.%Push({
            "severity": "serious",
            "title": (tOrders.count_" store orders are late and not delivered"),
            "detail": (tOrders.notShipped_" of them are not shipped yet; $"_$fnumber(tOrders.value, ",", 0)_" of baskets waiting in total."),
            "section": "orders"
        })
    }
    set tExpiring = pData.kpis.expiringSoon
    if tExpiring.status '= "ok" {
        do tActions.%Push({
            "severity": "warning",
            "title": ("Pack the oldest good stock first: "_$fnumber(tExpiring.value, "", 0)_"% expires within 3 weeks"),
            "detail": ($fnumber(tExpiring.raw, ",")_" units can no longer be shipped after "_$zdate(##class(CrunchCo.Util.Config).AsOfH() + 21, 3)_"."_..OverstockNote(pData.stockLevels)_" Find the next lot to pack below, or with the next-lot API at the packing stations."),
            "section": "stock"
        })
    }
    // Most urgent first; within a severity, the order above
    set tSorted = [], tIter = tActions.%GetIterator()
    while tIter.%GetNext(.tKey, .tA) { set tBy($case(tA.severity, "critical": 1, "serious": 2, : 3), tKey) = tA }
    set (r, tKey) = ""
    for {
        set r = $order(tBy(r))
        quit:r=""
        for {
            set tKey = $order(tBy(r, tKey), 1, tA)
            quit:tKey=""
            do tSorted.%Push(tA)
        }
    }
    quit tSorted
}

/// The packing plan (last planning run): { summary, orders (at risk, first LISTSIZE), blockingComponents,
/// reorders (components that run short, earliest first), projection (weekly projected stock of those components) }
ClassMethod Planning(Output pResult As %DynamicObject) As %Status
{
    set tSC = ##class(CrunchCo.Planning.Service).Last(.tLast)
    quit:$$$ISERR(tSC) tSC
    set tPlan = tLast.ordersAtRisk
    set tOrders = [], tLastPack = ""
    set tIter = tPlan.orders.%GetIterator()
    while tIter.%GetNext(, .tOrder) {
        continue:tOrder.status="onTime"
        set:((tOrder.packDate '= "") && (tOrder.packDate ] tLastPack)) tLastPack = tOrder.packDate
        do:tOrders.%Size()<..#LISTSIZE tOrders.%Push(tOrder)
    }
    // Components that run short, earliest first
    set tIter = tLast.outlook.%GetIterator()
    while tIter.%GetNext(, .tRow) {
        continue:'$isobject(tRow.suggestedOrder)
        set tSort(tRow.firstShortWeek, tRow.component) = tRow
    }
    set tReorders = [], tProjection = [], tKey = ""
    for {
        set tKey = $order(tSort(tKey))
        quit:tKey=""
        set tPart = ""
        for {
            set tPart = $order(tSort(tKey, tPart), 1, tRow)
            quit:tPart=""
            set tReorderRow = { "component": (tRow.component), "product": (tRow.product), "firstShortWeek": (tRow.firstShortWeek), "peakBacklog": (tRow.peakBacklog), "suggestedOrder": (tRow.suggestedOrder) }
            do:$isobject(tRow.supplierOptions) tReorderRow.%Set("supplierOptions", tRow.supplierOptions)
            do tReorders.%Push(tReorderRow)
            set tPoints = [], tW = tRow.weeks.%GetIterator()
            while tW.%GetNext(, .tWeek) { do tPoints.%Push({ "weekStart": (tWeek.weekStart), "projected": (tWeek.stockEnd - tWeek.backlog), "demand": (tWeek.demand), "arrivals": (tWeek.arrivals) }) }
            do tProjection.%Push({ "component": (tRow.component), "product": (tRow.product), "weeks": (tPoints) })
        }
    }
    set tSummary = tPlan.summary
    do tSummary.%Set("atRisk", tSummary.late + tSummary.noSupply)
    do tSummary.%Set("lastPackDate", tLastPack)
    set pResult = {
        "runAt": (tLast.runAt), "horizon": (tLast.horizon), "summary": (tSummary),
        "orders": (tOrders), "blockingComponents": (tPlan.blockingComponents),
        "reorders": (tReorders), "projection": (tProjection), "suppliers": (tLast.suppliers)
    }
    quit $$$OK
}

/// " Recommended among 6 suppliers that delivered it: the most reliable that arrives in time (on time 80.8%)."
ClassMethod OptionsNote(pReorder As %DynamicObject) As %String
{
    set tOptions = pReorder.supplierOptions
    quit:'$isobject(tOptions) ""
    quit:tOptions.%Size()<2 ""
    set tBest = tOptions.%Get(0)
    quit " Recommended among "_tOptions.%Size()_" suppliers that delivered it: "_$select(tBest.inTime: "the most reliable that arrives in time", 1: "none arrives in time, it is the first to arrive")_$select(tBest.onTimeRate = "": ".", 1: " (on time "_tBest.onTimeRate_"%).")
}

/// " Over their maximum stock: Butter Sugar Cookies (12 ct) 28,294 for 9,290, of which 18,894 expire within 21 days."
ClassMethod OverstockNote(pLevels As %DynamicObject) As %String
{
    quit:'$isobject(pLevels) ""
    quit:pLevels.overMaximum.%Size()=0 ""
    set tTop = pLevels.overMaximum.%Get(0), tN = pLevels.overMaximum.%Size()
    quit " Over "_$select(tN = 1: "its", 1: "their")_" maximum stock: "_tTop.product_" "_$fnumber(tTop.stock, ",")_" for "_$fnumber(tTop.maximum, ",")_", of which "_$fnumber(tTop.expiringSoon, ",")_" expire within "_pLevels.minShelfLifeDays_" days"_$select(tN > 1: ", and "_(tN - 1)_" more components", 1: "")_"."
}

/// "2026-12-13" -> "Sun Dec 13"
ClassMethod DayName(pDate As %String) As %String
{
    quit:pDate="" ""
    set tH = $zdateh(pDate, 3, , , , , , , "")
    quit:tH="" pDate
    quit $piece("Sun Mon Tue Wed Thu Fri Sat", " ", $zdate(tH, 10) + 1)_" "_$piece("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", " ", +$piece(pDate, "-", 2))_" "_(+$piece(pDate, "-", 3))
}

/// Store orders more than 24 h past their committed delivery date and not delivered, most late first:
/// { count, notShipped, value, items: [ { orderId, store, status, committedDeliveryDate, daysLate, value } ] }
ClassMethod LateOrders(Output pResult As %DynamicObject) As %Status
{
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, customerId, orderStatus, committedDeliveryDate, orderValue FROM SC_Data.SalesOrder WHERE orderStatus <> 'Closed'")
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    set (tCount, tNotShipped, tValue) = 0
    while tResult.%Next() {
        set tHours = ##class(CrunchCo.BI.CubeUtil).SalesOrderHoursLate(tResult.%Get("uid"), tResult.%Get("orderStatus"), tResult.%Get("committedDeliveryDate"))
        continue:((tHours = "") || (tHours <= 24))
        set tCount = tCount + 1, tValue = tValue + tResult.%Get("orderValue")
        set:tResult.%Get("orderStatus")="Open" tNotShipped = tNotShipped + 1
        set tSort(-tHours, tCount) = {
            "orderId": (tResult.%Get("uid")),
            "store": (##class(CrunchCo.BI.CubeUtil).CustomerName(tResult.%Get("customerId"))),
            "status": (tResult.%Get("orderStatus")),
            "committedDeliveryDate": ($piece(tResult.%Get("committedDeliveryDate"), " ")),
            "daysLate": ($normalize(tHours / 24, 1)),
            "value": (+tResult.%Get("orderValue"))
        }
    }
    set tItems = [], tKey = ""
    for {
        set tKey = $order(tSort(tKey))
        quit:((tKey = "") || (tItems.%Size() >= ..#LISTSIZE))
        set tSeq = ""
        for {
            set tSeq = $order(tSort(tKey, tSeq), 1, tItem)
            quit:((tSeq = "") || (tItems.%Size() >= ..#LISTSIZE))
            do tItems.%Push(tItem)
        }
    }
    set pResult = { "count": (tCount), "notShipped": (tNotShipped), "value": (tValue), "items": (tItems) }
    quit $$$OK
}

/// Expired lots still in stock: { count, quantity, items: [ { lotId, productId, product, quantity, expirationDate, daysExpired } ] }
ClassMethod ExpiredLots(pLocationId As %String, pAsOfH As %Integer, Output pResult As %DynamicObject) As %Status
{
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, productId, quantity - COALESCE(quantityReserved, 0) AS available, CAST(expirationDate AS DATE) AS expDate FROM SC_Data.ProductInventory WHERE siteLocationId = ? AND CAST(expirationDate AS DATE) <= ? AND quantity - COALESCE(quantityReserved, 0) > 0 ORDER BY expirationDate", pLocationId, pAsOfH)
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    set tItems = [], tQuantity = 0
    while tResult.%Next() {
        set tQuantity = tQuantity + tResult.%Get("available")
        do tItems.%Push({
            "lotId": (tResult.%Get("uid")),
            "productId": (tResult.%Get("productId")),
            "product": (##class(CrunchCo.BI.CubeUtil).ProductName(tResult.%Get("productId"))),
            "quantity": (+tResult.%Get("available")),
            "expirationDate": ($zdate(tResult.%Get("expDate"), 3)),
            "daysExpired": (pAsOfH - tResult.%Get("expDate"))
        })
    }
    set pResult = { "count": (tItems.%Size()), "quantity": (tQuantity), "items": (tItems) }
    quit $$$OK
}

/// Issues not closed yet: { open, byKpi: { name: count } }
ClassMethod OpenIssues() As %DynamicObject
{
    set tOut = { "open": 0, "byKpi": {} }
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT triggerObjectId FROM SC_Data.Issue WHERE status <> 'closed'")
    quit:tResult.%SQLCODE<0 tOut
    while tResult.%Next() {
        set tKpi = tResult.%Get("triggerObjectId")
        do tOut.byKpi.%Set(tKpi, tOut.byKpi.%Get(tKpi) + 1, "number")
        do tOut.%Set("open", tOut.open + 1, "number")
    }
    quit tOut
}

ClassMethod LocationName(pLocationId As %String) As %String
{
    quit ##class(CrunchCo.BI.CubeUtil).Lookup("SELECT name FROM SC_Data.Location WHERE uid = ?", pLocationId, pLocationId)
}

/// "2026-12-12 05:00:00" -> "Sat 05:00"
ClassMethod When(pTimeStamp As %String) As %String
{
    quit:pTimeStamp="" ""
    set tH = $zdatetimeh(pTimeStamp, 3, 1, , , , , , -1)
    quit:tH=-1 pTimeStamp
    quit $piece("Sun Mon Tue Wed Thu Fri Sat", " ", $zdate(tH, 10) + 1)_" "_$extract($piece(pTimeStamp, " ", 2), 1, 5)
}

}
