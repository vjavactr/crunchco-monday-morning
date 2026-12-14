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

/// Reads all inventory rows of an item at a location.
ClassMethod FetchLots(pItem As %String, pLocation As %String, Output pLots As %DynamicArray) As %Status
{
    set tSC = $$$OK
    try {
        set pLots = []
        set tSQL = "SELECT uid, productId, siteLocationId, quantity, quantityReserved, quantityUom, "_
                   "CAST(expirationDate AS DATE) AS expDate "_
                   "FROM SC_Data.ProductInventory WHERE productId = ?"
        set tArgs = 1, tArgs(1) = pItem
        if pLocation '= "" {
            set tSQL = tSQL_" AND siteLocationId = ?"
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
                "expirationH": (tResult.%Get("expDate"))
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
        set tExpH = tLot.expirationH
        if tBest = "" { set tBest = tLot  continue }
        if tExpH = "" continue
        if (tBest.expirationH = "") || (tExpH < tBest.expirationH) set tBest = tLot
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
