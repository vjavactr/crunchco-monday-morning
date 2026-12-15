/// SQL functions used by the CrunchCo_Views views (Power BI, Tableau or any SQL client).
/// <p>They apply the same date rules as the cubes and KPIs (CrunchCo.BI.CubeUtil), against the
/// configured as-of date, so a BI report shows the numbers Sam sees in SCO. Unlike
/// CubeUtil.Lookup they keep no per-process cache: an ODBC server process can live across
/// several report refreshes.</p>
Class CrunchCo.Views.Fn [ Abstract ]
{

/// As-of date of the application, the "today" of every rule (2026-12-11 for the contest snapshot).
ClassMethod AsOfDate() As %Date [ SqlName = AsOfDate, SqlProc ]
{
    quit ##class(CrunchCo.Util.Config).AsOfH()
}

/// Numeric setting of ^CrunchCo.Config, "" when not set.
ClassMethod Setting(pKey As %String) As %Numeric [ SqlName = Setting, SqlProc ]
{
    set tValue = ##class(CrunchCo.Util.Config).Get(pKey)
    quit $select($isvalidnum(tValue): +tValue, 1: "")
}

/// Hours between a due time and the actual arrival; for what has not arrived, hours overdue at
/// the end of the as-of day, or NULL when not due yet (see CrunchCo.BI.CubeUtil.HoursLate).
ClassMethod HoursLate(pDue As %String, pActual As %String) As %Numeric(SCALE = 1) [ SqlName = HoursLate, SqlProc ]
{
    quit ##class(CrunchCo.BI.CubeUtil).HoursLate(pDue, pActual)
}

/// "On time" (at most 24 hours late), "Late", or "Pending" when not due yet: the rule of the
/// CrunchCoSupplierOnTimeRate and CrunchCoSalesOnTimeRate KPIs.
ClassMethod DeliveryStatus(pDue As %String, pActual As %String) As %String [ SqlName = DeliveryStatus, SqlProc ]
{
    set tHours = ..HoursLate(pDue, pActual)
    quit $select(tHours = "": "Pending", tHours <= 24: "On time", 1: "Late")
}

/// Days from the as-of date to an expiration date (0 or negative = expired), NULL without date.
ClassMethod DaysToExpiry(pExpiration As %String) As %Integer [ SqlName = DaysToExpiry, SqlProc ]
{
    quit ##class(CrunchCo.BI.CubeUtil).DaysToExpiry(pExpiration)
}

/// "Expired", "Expiring soon" (good for less than MinShelfLifeDays days: cannot be shipped to a
/// store any more), "Good" or "No expiry": the buckets of the CrunchCoInventoryExpiry cube.
ClassMethod ExpiryStatus(pExpiration As %String) As %String [ SqlName = ExpiryStatus, SqlProc ]
{
    set tDays = ..DaysToExpiry(pExpiration)
    quit:tDays="" "No expiry"
    set tMin = ##class(CrunchCo.Util.Config).Get("MinShelfLifeDays", 21)
    quit $select(tDays <= 0: "Expired", tDays <= tMin: "Expiring soon", 1: "Good")
}

/// "Yes" when the product category spoils in damp air (setting HumiditySensitiveCategories).
ClassMethod HumiditySensitive(pCategory As %String) As %String [ SqlName = HumiditySensitive, SqlProc ]
{
    set tList = $listfromstring(##class(CrunchCo.Util.Config).Get("HumiditySensitiveCategories"), ",")
    quit $select((pCategory '= "") && $listfind(tList, pCategory): "Yes", 1: "No")
}

/// "Normal", "Damp" (from HumidityWatchPct) or "Humid" (from HumidityHighPct) for a relative
/// humidity in percent, "Unknown" without value: the bands of the CrunchCoHumidity cube.
ClassMethod HumidityBand(pHumidity As %String) As %String [ SqlName = HumidityBand, SqlProc ]
{
    quit:pHumidity="" "Unknown"
    set tWatch = ##class(CrunchCo.Util.Config).Get("HumidityWatchPct", 60)
    set tHigh = ##class(CrunchCo.Util.Config).Get("HumidityHighPct", 65)
    quit $select(pHumidity >= tHigh: "Humid", pHumidity >= tWatch: "Damp", 1: "Normal")
}

/// Names of a comma-separated list of product ids (the blocking components of the packing plan),
/// separated by ", "; an unknown id is kept as it is.
ClassMethod ProductNames(pIds As %String) As %String(MAXLEN = 1000) [ SqlName = ProductNames, SqlProc ]
{
    set tOut = ""
    for i = 1:1:$length(pIds, ",") {
        set tId = $zstrip($piece(pIds, ",", i), "<>W")
        continue:tId=""
        set tName = ..ProductName(tId)
        set tOut = tOut_$select(tOut = "": "", 1: ", ")_$select(tName = "": tId, 1: tName)
    }
    quit tOut
}

/// Names of the products on the lines of a supply shipment, separated by ", ", "" without lines.
ClassMethod ShipmentProducts(pShipmentId As %String) As %String(MAXLEN = 1000) [ SqlName = ShipmentProducts, SqlProc ]
{
    quit:pShipmentId="" ""
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT productId FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ? ORDER BY productId", pShipmentId)
    quit:tResult.%SQLCODE<0 ""
    set tIds = ""
    while tResult.%Next() { set tIds = tIds_$select(tIds = "": "", 1: ",")_tResult.%GetData(1) }
    quit ..ProductNames(tIds)
}

/// Name of a product (SC_Data.Product), "" when unknown.
ClassMethod ProductName(pId As %String) As %String(MAXLEN = 200)
{
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", pId)
    quit:((tResult.%SQLCODE < 0) || 'tResult.%Next()) ""
    quit tResult.%GetData(1)
}

/// Time of the latest weather observation of a location (the one of the most recent poll), as in
/// CrunchCo.Weather.Reading.LatestReadings; NULL when the location has none.
ClassMethod LatestObservedAt(pLocationId As %String) As %TimeStamp [ SqlName = LatestObservedAt, SqlProc ]
{
    quit:pLocationId="" ""
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 ObservedAt FROM CrunchCo_Weather.Reading WHERE LocationId = ? AND IsForecast = 0 ORDER BY FetchedAt DESC, ObservedAt DESC", pLocationId)
    quit:((tResult.%SQLCODE < 0) || 'tResult.%Next()) ""
    quit tResult.%GetData(1)
}

/// Source (weather server and path) of the latest observation of a location, NULL when none.
ClassMethod LatestSource(pLocationId As %String) As %String [ SqlName = LatestSource, SqlProc ]
{
    quit:pLocationId="" ""
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 Source FROM CrunchCo_Weather.Reading WHERE LocationId = ? AND IsForecast = 0 ORDER BY FetchedAt DESC, ObservedAt DESC", pLocationId)
    quit:((tResult.%SQLCODE < 0) || 'tResult.%Next()) ""
    quit tResult.%GetData(1)
}

}
