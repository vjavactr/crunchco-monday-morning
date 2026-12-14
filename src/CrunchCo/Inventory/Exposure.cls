/// Stock exposed to a risk, used to make issues actionable ("what do I move first?").
Class CrunchCo.Inventory.Exposure [ Abstract ]
{

/// In-stock, not yet expired lots of humidity-sensitive products at a location, soonest expiry first.
/// <var>pZones</var>: $list of zone ids (SC_Data.ProductInventory.locationNumber) to keep, "" for all.
/// Returns an array of { lotId, item, product, category, zone, availableQuantity, expirationDate }.
ClassMethod HumiditySensitiveLots(pLocationId As %String, Output pLots As %DynamicArray, pZones As %List = "") As %Status
{
    set tSC = $$$OK
    try {
        set pLots = []
        set tCategories = $listfromstring(##class(CrunchCo.Util.Config).Get("HumiditySensitiveCategories"), ",")
        set tSQL = "SELECT i.uid, i.productId, p.productCategory, i.locationNumber, i.quantity - COALESCE(i.quantityReserved, 0) AS available, "_
                   "CAST(i.expirationDate AS DATE) AS expDate "_
                   "FROM SC_Data.ProductInventory i JOIN SC_Data.Product p ON p.uid = i.productId "_
                   "WHERE i.siteLocationId = ? AND p.productCategory %INLIST ? "_
                   "AND i.quantity - COALESCE(i.quantityReserved, 0) > 0 "_
                   "AND (i.expirationDate IS NULL OR CAST(i.expirationDate AS DATE) > ?) "_
                   $select(pZones = "": "", 1: "AND i.locationNumber %INLIST ? ")_
                   "ORDER BY i.expirationDate"
        set tArgs = 3, tArgs(1) = pLocationId, tArgs(2) = tCategories, tArgs(3) = ##class(CrunchCo.Util.Config).AsOfH()
        set:pZones'="" tArgs = 4, tArgs(4) = pZones
        set tResult = ##class(%SQL.Statement).%ExecDirect(, tSQL, tArgs...)
        if tResult.%SQLCODE < 0 {
            set tSC = ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
            quit
        }
        while tResult.%Next() {
            set tExpH = tResult.%Get("expDate")
            do pLots.%Push({
                "lotId": (tResult.%Get("uid")),
                "item": (tResult.%Get("productId")),
                "product": (##class(CrunchCo.BI.CubeUtil).ProductName(tResult.%Get("productId"))),
                "category": (tResult.%Get("productCategory")),
                "zone": (tResult.%Get("locationNumber")),
                "availableQuantity": (+tResult.%Get("available")),
                "expirationDate": ($select(tExpH = "": "", 1: $zdate(tExpH, 3)))
            })
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

}
