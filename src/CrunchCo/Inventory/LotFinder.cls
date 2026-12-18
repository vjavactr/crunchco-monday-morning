/// FEFO (first expired, first out) lot selection on SCO inventory (SC_Data.ProductInventory).
/// <p>In the CrunchCo dataset one ProductInventory row is one lot: its uid is the lot id and it
/// carries its own expirationDate.</p>
/// <p>A lot is shippable when its available quantity (quantity - quantityReserved) is positive and it
/// expires strictly after asOf + minShelfLifeDays (21 days by default: the time a basket needs to be
/// packed, shipped and sold).</p>
Class CrunchCo.Inventory.LotFinder [ Abstract ]
{

/// Finds the next shippable lot of an item.
/// <p>Empty arguments fall back to the configuration (CrunchCo.Util.Config).
/// <var>pResult</var> is a %DynamicObject: { item, location, asOf, minShelfLifeDays, shipCutoff,
/// lotsConsidered, lot: {...} or null, skipped: { expired, tooSoonToShip, noStock } }.</p>
ClassMethod NextExpiringLot(pItem As %String, pLocation As %String = "", pAsOfH As %String = "", pMinDays As %String = "", Output pResult As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        set:pAsOfH="" pAsOfH = ##class(CrunchCo.Util.Config).AsOfH()
        set:pMinDays="" pMinDays = ##class(CrunchCo.Util.Config).Get("MinShelfLifeDays", 21)
        set:pLocation="" pLocation = ##class(CrunchCo.Util.Config).Get("WarehouseLocationId")
        set tSC = ..FetchLots(pItem, pLocation, .tLots)
        quit:$$$ISERR(tSC)
        set pResult = ..PickNextLot(tLots, pAsOfH, pMinDays)
        do pResult.%Set("item", pItem)
        do pResult.%Set("location", pLocation)
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Every lot of an item, in FEFO order, each with its status, for the packing team.
/// <p>Same arguments and defaults as NextExpiringLot. <var>pResult</var>: { item, location, asOf,
/// minShelfLifeDays, shipCutoff, summary: { lots, shippable, shippableQuantity, expired,
/// tooSoonToShip, noStock }, lots: [ { lotId, location, zoneId, zone, quantity, reserved,
/// availableQuantity, uom, expirationDate, daysToExpiry, status, next } ] }.</p>
ClassMethod ListLots(pItem As %String, pLocation As %String = "", pAsOfH As %String = "", pMinDays As %String = "", Output pResult As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        set:pAsOfH="" pAsOfH = ##class(CrunchCo.Util.Config).AsOfH()
        set:pMinDays="" pMinDays = ##class(CrunchCo.Util.Config).Get("MinShelfLifeDays", 21)
        set:pLocation="" pLocation = ##class(CrunchCo.Util.Config).Get("WarehouseLocationId")
        set tSC = ..FetchLots(pItem, pLocation, .tLots)
        quit:$$$ISERR(tSC)
        set pResult = ..SortLots(tLots, pAsOfH, pMinDays)
        do pResult.%Set("item", pItem)
        do pResult.%Set("location", pLocation)
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Pure (no database access, unit tested): the lots in FEFO order - by expiration date, lots
/// without date last, then by lot id - with the status of LotStatus. The lot PickNextLot chooses
/// has next = true, so the list and the next-expiring API always agree.
ClassMethod SortLots(pLots As %DynamicArray, pAsOfH As %Integer, pMinDays As %Integer) As %DynamicObject
{
    set tPick = ..PickNextLot(pLots, pAsOfH, pMinDays)
    set tNextId = $select(tPick.%GetTypeOf("lot") = "object": tPick.lot.lotId, 1: "")
    set tIter = pLots.%GetIterator()
    while tIter.%GetNext(.tKey, .tLot) {
        set tSorted($select(tLot.expirationH = "": 999999, 1: tLot.expirationH), tLot.lotId_" ", tKey) = tLot
    }
    set tList = [], (tShippable, tQuantity) = 0
    set (tDate, tId, tKey) = ""
    for {
        set tDate = $order(tSorted(tDate))
        quit:tDate=""
        for {
            set tId = $order(tSorted(tDate, tId))
            quit:tId=""
            for {
                set tKey = $order(tSorted(tDate, tId, tKey), 1, tLot)
                quit:tKey=""
                set tStatus = ..LotStatus(tLot, pAsOfH, pMinDays)
                set tAvailable = tLot.quantity - tLot.reserved
                if tStatus = "shippable" set tShippable = tShippable + 1, tQuantity = tQuantity + tAvailable
                set tRow = {
                    "lotId": (tLot.lotId),
                    "location": (tLot.location),
                    "zoneId": (tLot.zoneId),
                    "zone": (tLot.zone),
                    "quantity": (tLot.quantity),
                    "reserved": (tLot.reserved),
                    "availableQuantity": (tAvailable),
                    "uom": (tLot.uom),
                    "expirationDate": null,
                    "daysToExpiry": null,
                    "status": (tStatus)
                }
                if tLot.expirationH '= "" {
                    do tRow.%Set("expirationDate", $zdate(tLot.expirationH, 3))
                    do tRow.%Set("daysToExpiry", tLot.expirationH - pAsOfH, "number")
                }
                do tRow.%Set("next", (tLot.lotId = tNextId) && (tNextId '= ""), "boolean")
                do tList.%Push(tRow)
            }
        }
    }
    quit {
        "asOf": (tPick.asOf),
        "minShelfLifeDays": (tPick.minShelfLifeDays),
        "shipCutoff": (tPick.shipCutoff),
        "summary": {
            "lots": (pLots.%Size()),
            "shippable": (tShippable),
            "shippableQuantity": (tQuantity),
            "expired": (tPick.skipped.expired),
            "tooSoonToShip": (tPick.skipped.tooSoonToShip),
            "noStock": (tPick.skipped.noStock)
        },
        "lots": (tList)
    }
}

/// Reads all inventory rows of an item at a location, with the warehouse zone of each lot.
ClassMethod FetchLots(pItem As %String, pLocation As %String, Output pLots As %DynamicArray) As %Status
{
    set tSC = $$$OK
    try {
        set pLots = []
        set tSQL = "SELECT i.uid, i.productId, i.siteLocationId, i.quantity, i.quantityReserved, i.quantityUom, "_
                   "CAST(i.expirationDate AS DATE) AS expDate, i.locationNumber AS zoneId, z.Name AS zoneName "_
                   "FROM SC_Data.ProductInventory i LEFT JOIN CrunchCo_Warehouse.Zone z ON z.ZoneId = i.locationNumber "_
                   "WHERE i.productId = ?"
        set tArgs = 1, tArgs(1) = pItem
        if pLocation '= "" {
            set tSQL = tSQL_" AND i.siteLocationId = ?"
            set tArgs = 2, tArgs(2) = pLocation
        }
        set tStatement = ##class(%SQL.Statement).%New()
        set tSC = tStatement.%Prepare(tSQL)
        quit:$$$ISERR(tSC)
        set tResult = tStatement.%Execute(tArgs...)
        if tResult.%SQLCODE < 0 {
            set tSC = ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
            quit
        }
        while tResult.%Next() {
            do pLots.%Push({
                "lotId": (tResult.%Get("uid")),
                "item": (tResult.%Get("productId")),
                "location": (tResult.%Get("siteLocationId")),
                "quantity": (+tResult.%Get("quantity")),
                "reserved": (+tResult.%Get("quantityReserved")),
                "uom": (tResult.%Get("quantityUom")),
                "expirationH": (tResult.%Get("expDate")),
                "zoneId": (tResult.%Get("zoneId")),
                "zone": (tResult.%Get("zoneName"))
            })
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Pure FEFO rule (no database access, unit tested).
/// <var>pLots</var>: array of { lotId, item, location, quantity, reserved, uom, expirationH }.
/// Lots without expiration date are shippable but come after any dated lot.
ClassMethod PickNextLot(pLots As %DynamicArray, pAsOfH As %Integer, pMinDays As %Integer) As %DynamicObject
{
    set tCutoffH = pAsOfH + pMinDays
    set (tExpired, tTooSoon, tNoStock) = 0
    set tBest = ""
    set tIter = pLots.%GetIterator()
    while tIter.%GetNext(, .tLot) {
        set tStatus = ..LotStatus(tLot, pAsOfH, pMinDays)
        if tStatus = "noStock" { set tNoStock = tNoStock + 1  continue }
        if tStatus = "expired" { set tExpired = tExpired + 1  continue }
        if tStatus = "tooSoonToShip" { set tTooSoon = tTooSoon + 1  continue }
        set tExpH = tLot.expirationH, tBestH = $select(tBest = "": "", 1: tBest.expirationH)
        if tBest = "" { set tBest = tLot  continue }
        // Same date (or both undated): the lot id decides, in the order of SortLots (subscript
        // collation, hence ]] on the same "id " strings), so the next lot is the first of the list
        set tFirstId = ((tBest.lotId_" ") ]] (tLot.lotId_" "))
        if tExpH = "" {
            set:((tBestH = "") && tFirstId) tBest = tLot
            continue
        }
        if (tBestH = "") || (tExpH < tBestH) || ((tExpH = tBestH) && tFirstId) set tBest = tLot
    }

    set tResult = {
        "asOf": ($zdate(pAsOfH, 3)),
        "minShelfLifeDays": (+pMinDays),
        "shipCutoff": ($zdate(tCutoffH, 3)),
        "lotsConsidered": (pLots.%Size()),
        "lot": null,
        "skipped": { "expired": (tExpired), "tooSoonToShip": (tTooSoon), "noStock": (tNoStock) }
    }
    if tBest '= "" {
        set tLot = {
            "lotId": (tBest.lotId),
            "item": (tBest.item),
            "location": (tBest.location),
            "availableQuantity": (tBest.quantity - tBest.reserved),
            "uom": (tBest.uom)
        }
        // Where to pick it (CrunchCo warehouse dataset); absent for lots without a zone
        do:tBest.zoneId'="" tLot.%Set("zoneId", tBest.zoneId)
        do:tBest.zone'="" tLot.%Set("zone", tBest.zone)
        if tBest.expirationH '= "" {
            do tLot.%Set("expirationDate", $zdate(tBest.expirationH, 3))
            do tLot.%Set("daysToExpiry", tBest.expirationH - pAsOfH, "number")
        }
        do tResult.%Set("lot", tLot)
    }
    quit tResult
}

/// Status of one lot: noStock, expired, tooSoonToShip or shippable. The single FEFO rule, shared
/// by the next-lot API and the shippable stock figures.
ClassMethod LotStatus(pLot As %DynamicObject, pAsOfH As %Integer, pMinDays As %Integer) As %String
{
    if (pLot.quantity - pLot.reserved) <= 0 quit "noStock"
    set tExpH = pLot.expirationH
    quit:tExpH="" "shippable"
    if tExpH <= pAsOfH quit "expired"
    if tExpH <= (pAsOfH + pMinDays) quit "tooSoonToShip"
    quit "shippable"
}

/// Total available quantity of the shippable lots.
ClassMethod ShippableQuantity(pLots As %DynamicArray, pAsOfH As %Integer, pMinDays As %Integer) As %Numeric
{
    set tTotal = 0
    set tIter = pLots.%GetIterator()
    while tIter.%GetNext(, .tLot) {
        continue:(..LotStatus(tLot, pAsOfH, pMinDays) '= "shippable")
        set tTotal = tTotal + tLot.quantity - tLot.reserved
    }
    quit tTotal
}

}
