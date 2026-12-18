/// Stock against the inventory thresholds of the contest dataset (SC_Data.InventoryThreshold), and
/// the stock by days left before expiry, for the components of the baskets (SC_Data.BOM items; the
/// baskets themselves are packed to order and kept in no stock).
/// <ul>
/// <li>Below its minimum: the <b>shippable</b> stock (lots with at least MinShelfLifeDays left, as the
/// FEFO rule) is under the lower threshold. Covered when that stock plus the supply on its way
/// (purchase orders and shipments in transit, CrunchCo.Planning.Service LoadInbound) reaches it.</li>
/// <li>Over its maximum: the stock not expired is over the upper threshold; the part that expires
/// within MinShelfLifeDays can no longer ship, so it is the first to pack or mark down.</li>
/// <li>Ladder: available units by days left, expired, too soon to ship, or can ship.</li>
/// </ul>
Class CrunchCo.Inventory.StockLevels [ Abstract ]
{

/// Buckets of the ladder: $lb(label, first day, last day) of days left; "" = no expiration date
Parameter BUCKETS = "Expired:-999999:0,1-7 days:1:7,8-14 days:8:14,15-21 days:15:21,22-30 days:22:30,31-60 days:31:60,61-90 days:61:90,Over 90 days:91:999999";

/// { minShelfLifeDays, belowMinimum: [...], overMaximum: [...], ladder: [...] } for a location, see Levels.
ClassMethod Build(pLocationId As %String, pAsOfH As %Integer, pMinDays As %Integer, Output pResult As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        kill tThresholds, tLots, tInbound, tSuppliers
        set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT t.productId, t.quantityLowerThreshold AS lo, t.quantityUpperThreshold AS hi FROM SC_Data.InventoryThreshold t WHERE t.siteLocationId = ? AND EXISTS (SELECT 1 FROM SC_Data.BOM b WHERE b.itemId = t.productId)", pLocationId)
        if tResult.%SQLCODE < 0 { set tSC = ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus() quit }
        while tResult.%Next() {
            set tThresholds(tResult.%Get("productId")) = $listbuild(tResult.%Get("lo"), tResult.%Get("hi"))
        }
        set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT i.uid, i.productId, i.quantity - COALESCE(i.quantityReserved, 0) AS available, CAST(i.expirationDate AS DATE) AS expDate FROM SC_Data.ProductInventory i WHERE i.siteLocationId = ? AND i.quantity - COALESCE(i.quantityReserved, 0) > 0 AND EXISTS (SELECT 1 FROM SC_Data.BOM b WHERE b.itemId = i.productId)", pLocationId)
        if tResult.%SQLCODE < 0 { set tSC = ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus() quit }
        while tResult.%Next() {
            set tLots(tResult.%Get("productId"), tResult.%Get("uid")) = $listbuild(+tResult.%Get("available"), tResult.%Get("expDate"))
        }
        set tSC = ##class(CrunchCo.Planning.Service).SupplierStats(.tSuppliers)
        quit:$$$ISERR(tSC)
        set tSC = ##class(CrunchCo.Planning.Service).LoadInbound(pAsOfH, .tSuppliers, .tInbound)
        quit:$$$ISERR(tSC)
        set pResult = ..Levels(.tThresholds, .tLots, .tInbound, pAsOfH, pMinDays)
        for tList = pResult.belowMinimum, pResult.overMaximum {
            set tIter = tList.%GetIterator()
            while tIter.%GetNext(, .tRow) { do tRow.%Set("product", ##class(CrunchCo.BI.CubeUtil).ProductName(tRow.component)) }
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Pure (no database access, unit tested).
/// <var>pThresholds</var>(component) = $lb(minimum, maximum); <var>pLots</var>(component, lotId) =
/// $lb(available, expirationH or ""); <var>pInbound</var>(component, key) = $lb(quantity, arrivalH, ...).
/// belowMinimum, scarcest first: { component, minimum, maximum, shippable, onTheWay, nextArrival, covered }.
/// overMaximum, largest excess first: { component, minimum, maximum, stock, excess, expiringSoon }.
/// ladder: { label, fromDays, toDays, status (expired, tooSoonToShip, canShip), lots, quantity }.
ClassMethod Levels(ByRef pThresholds, ByRef pLots, ByRef pInbound, pAsOfH As %Integer, pMinDays As %Integer) As %DynamicObject
{
    // Stock of each component: shippable, not expired; units and lots by bucket of the ladder
    set tBuckets = $listfromstring(..#BUCKETS, ",")
    set tPart = ""
    for {
        set tPart = $order(pLots(tPart))
        quit:tPart=""
        set tLot = ""
        for {
            set tLot = $order(pLots(tPart, tLot), 1, tV)
            quit:tLot=""
            set tQty = $listget(tV, 1), tExpH = $listget(tV, 2)
            continue:tQty<=0
            set tDays = $select(tExpH = "": "", 1: tExpH - pAsOfH)
            if (tDays = "") || (tDays > pMinDays) set tStock(tPart, "shippable") = $get(tStock(tPart, "shippable")) + tQty
            if (tDays = "") || (tDays > 0) set tStock(tPart, "usable") = $get(tStock(tPart, "usable")) + tQty
            set b = $select(tDays = "": 0, 1: ..Bucket(tBuckets, tDays))
            set tLadder(b, "lots") = $get(tLadder(b, "lots")) + 1
            set tLadder(b, "quantity") = $get(tLadder(b, "quantity")) + tQty
        }
    }
    set tPart = ""
    for {
        set tPart = $order(pThresholds(tPart), 1, tT)
        quit:tPart=""
        set tMin = $listget(tT, 1), tMax = $listget(tT, 2)
        set tShippable = +$get(tStock(tPart, "shippable")), tUsable = +$get(tStock(tPart, "usable"))
        if (tMin '= "") && (tShippable < tMin) {
            set (tOnTheWay, k) = "", tNextH = ""
            for {
                set k = $order(pInbound(tPart, k), 1, tIn)
                quit:k=""
                set tOnTheWay = tOnTheWay + $listget(tIn, 1)
                set:((tNextH = "") || ($listget(tIn, 2) < tNextH)) tNextH = $listget(tIn, 2)
            }
            set tRow = { "component": (tPart), "minimum": (+tMin), "maximum": ($select(tMax = "": "", 1: +tMax)), "shippable": (tShippable), "onTheWay": (+tOnTheWay), "nextArrival": ($select(tNextH = "": "", 1: $zdate(tNextH, 3))) }
            do tRow.%Set("covered", ((tShippable + tOnTheWay) >= tMin), "boolean")
            do:tNextH="" tRow.%Set("nextArrival", "", "null")
            set tLists("belowMinimum", $normalize(tShippable / tMin, 4), tPart) = tRow
        }
        if (tMax '= "") && (tUsable > tMax) {
            set tRow = { "component": (tPart), "minimum": ($select(tMin = "": "", 1: +tMin)), "maximum": (+tMax), "stock": (tUsable), "excess": (tUsable - tMax), "expiringSoon": (tUsable - tShippable) }
            set tLists("overMaximum", -(tUsable - tMax), tPart) = tRow
        }
    }
    set tResult = { "minShelfLifeDays": (+pMinDays), "belowMinimum": [], "overMaximum": [], "ladder": [] }
    for tName = "belowMinimum", "overMaximum" {
        set tList = tResult.%Get(tName), (k, tPart) = ""
        for {
            set k = $order(tLists(tName, k))
            quit:k=""
            for {
                set tPart = $order(tLists(tName, k, tPart), 1, tRow)
                quit:tPart=""
                do tList.%Push(tRow)
            }
        }
    }
    for b = 1:1:$listlength(tBuckets) {
        set tDef = $listfromstring($listget(tBuckets, b), ":"), tTo = +$listget(tDef, 3)
        do tResult.ladder.%Push({
            "label": ($listget(tDef, 1)), "fromDays": (+$listget(tDef, 2)), "toDays": (tTo),
            "status": ($select(tTo <= 0: "expired", tTo <= pMinDays: "tooSoonToShip", 1: "canShip")),
            "lots": (+$get(tLadder(b, "lots"))), "quantity": (+$get(tLadder(b, "quantity")))
        })
    }
    if $data(tLadder(0)) {
        do tResult.ladder.%Push({ "label": "No date", "fromDays": null, "toDays": null, "status": "canShip", "lots": (tLadder(0, "lots")), "quantity": (tLadder(0, "quantity")) })
    }
    quit tResult
}

/// Position in pBuckets of the bucket that holds pDays (days left, may be 0 or negative)
ClassMethod Bucket(pBuckets As %List, pDays As %Integer) As %Integer [ Private ]
{
    for b = 1:1:$listlength(pBuckets) {
        set tDef = $listfromstring($listget(pBuckets, b), ":")
        return:((pDays >= $listget(tDef, 2)) && (pDays <= $listget(tDef, 3))) b
    }
    quit $listlength(pBuckets)
}

}
