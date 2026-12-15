/// The CrunchCo_Views views for BI tools (Power BI report in powerbi/): their rules, which are
/// the ones of the cubes and KPIs, and their agreement with the application on the installed
/// data. Reads the data, writes nothing.
Class CrunchCo.Test.ViewsTest Extends %UnitTest.TestCase
{

/// Time stamp <var>pDays</var> days after the as-of date, at <var>pTime</var>
Method Stamp(pDays As %Integer, pTime As %String = "10:00:00") As %String
{
    quit $zdate(##class(CrunchCo.Views.Fn).AsOfDate() + pDays, 3)_" "_pTime
}

/// First column of the first row of a query, "" on SQL error (logged)
Method Scalar(pSQL As %String) As %String
{
    set tResult = ##class(%SQL.Statement).%ExecDirect(, pSQL)
    if tResult.%SQLCODE < 0 {
        do $$$LogMessage(pSQL_": SQLCODE "_tResult.%SQLCODE_" "_tResult.%Message)
        quit ""
    }
    quit:'tResult.%Next() ""
    quit tResult.%GetData(1)
}

Method TestDeliveryStatusRule()
{
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).DeliveryStatus(..Stamp(-5), ..Stamp(-5, "20:00:00")), "On time", "10 h late")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).DeliveryStatus(..Stamp(-5), ..Stamp(-4)), "On time", "24 h late is still on time")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).DeliveryStatus(..Stamp(-5), ..Stamp(-4, "11:00:00")), "Late", "25 h late")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).DeliveryStatus(..Stamp(-5), ""), "Late", "not arrived, 5 days overdue")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).DeliveryStatus(..Stamp(2), ""), "Pending", "not due yet")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).HoursLate(..Stamp(-1, "23:00:00"), ""), 25, "overdue hours run to the end of the as-of day")
}

Method TestExpiryStatusRule()
{
    set tMin = ##class(CrunchCo.Util.Config).Get("MinShelfLifeDays", 21)
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ExpiryStatus(..Stamp(0, "00:00:00")), "Expired", "expires on the as-of date")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ExpiryStatus(..Stamp(1, "00:00:00")), "Expiring soon")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ExpiryStatus(..Stamp(tMin, "00:00:00")), "Expiring soon", "last day of the minimum shelf life")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ExpiryStatus(..Stamp(tMin + 1, "00:00:00")), "Good")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ExpiryStatus(""), "No expiry")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).DaysToExpiry(..Stamp(10, "00:00:00")), 10)
}

Method TestHumidityBandRule()
{
    set tWatch = ##class(CrunchCo.Util.Config).Get("HumidityWatchPct", 60)
    set tHigh = ##class(CrunchCo.Util.Config).Get("HumidityHighPct", 65)
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).HumidityBand(tWatch - 0.1), "Normal")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).HumidityBand(tWatch), "Damp")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).HumidityBand(tHigh), "Humid")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).HumidityBand(""), "Unknown")
}

/// Every view answers; the fact views keep one row per source record (no join duplicates rows)
Method TestEveryViewAnswers()
{
    for tView = "Snapshot", "SupplierShipment", "InventoryLot", "StoreOrder", "ZoneReading", "WeatherForecast", "Zone", "Issue" {
        set tRows = ..Scalar("SELECT COUNT(*) FROM CrunchCo_Views."_tView)
        do $$$AssertTrue(tRows '= "", tView_": "_tRows_" rows")
    }
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.Snapshot"), 1, "Snapshot: one row")
    do $$$AssertEquals(..Scalar("SELECT AsOfDate FROM CrunchCo_Views.Snapshot"), ##class(CrunchCo.Util.Config).AsOfH(), "Snapshot: as-of date")
    set tShipments = ..Scalar("SELECT COUNT(*) FROM SC_Data.SupplyShipment")
    do $$$AssertTrue(tShipments > 0, tShipments_" supply shipments")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.SupplierShipment"), tShipments, "one row per supply shipment")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.StoreOrder"), ..Scalar("SELECT COUNT(*) FROM SC_Data.SalesOrder"), "one row per store order")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.InventoryLot"), ..Scalar("SELECT COUNT(*) FROM SC_Data.ProductInventory"), "one row per lot")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.ZoneReading"), ..Scalar("SELECT COUNT(*) FROM CrunchCo_Warehouse.SensorReading"), "one row per sensor reading")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.Issue"), ..Scalar("SELECT COUNT(*) FROM SC_Data.Issue"), "one row per issue (KPI label join)")
}

Method TestProductNames()
{
    set tName = ..Scalar("SELECT name FROM SC_Data.Product WHERE uid = 'PART001'")
    do $$$AssertTrue(tName '= "", "PART001 is "_tName)
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ProductNames("PART001"), tName)
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ProductNames("PART001, NO-SUCH-ITEM"), tName_", NO-SUCH-ITEM", "unknown id kept")
    do $$$AssertEquals(##class(CrunchCo.Views.Fn).ProductNames(""), "")
}

/// The shipment header has no purchase order in the dataset: the view takes it from the lines
Method TestShipmentsGetTheirPurchaseOrderAndProducts()
{
    set tNoLines = ..Scalar("SELECT COUNT(*) FROM SC_Data.SupplyShipment s WHERE NOT EXISTS (SELECT 1 FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = s.uid)")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.SupplierShipment WHERE PurchaseOrder IS NULL OR PurchaseOrder = ''"), tNoLines, "only shipments without lines lack a purchase order")
    do $$$AssertEquals(..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.SupplierShipment WHERE Products IS NULL OR Products = ''"), tNoLines, "only shipments without lines lack products")
}

/// Issues raised by a Business KPI show its label
Method TestIssuesShowTheKpiLabel()
{
    set tSQL = "SELECT COUNT(*) FROM CrunchCo_Views.Issue v JOIN SC_Core_Analytics_KPI.KpiDefinition k ON k.name = v.TriggeredBy WHERE v.Kpi <> k.label"
    do $$$AssertEquals(..Scalar(tSQL), 0)
}

/// Same late shipments in transit as GET /v1/supply/late (and the KPI CrunchCoLateShipmentsInTransit)
Method TestLateShipmentsInTransitMatchTheLateSupplyList()
{
    do $$$AssertStatusOK(##class(CrunchCo.Supply.LateSupply).List(.tList))
    quit:'$isobject($get(tList))
    set tIter = tList.items.%GetIterator()
    while tIter.%GetNext(, .tItem) {
        set:tItem.type="inTransit" tShipments(tItem.shipmentId) = ""
    }
    set tCount = 0, tKey = ""
    for {
        set tKey = $order(tShipments(tKey))
        quit:tKey=""
        set tCount = tCount + 1
    }
    set tView = ..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.SupplierShipment WHERE Arrived = 'No' AND DeliveryStatus = 'Late'")
    do $$$AssertEquals(tView, tCount, "late shipments in transit: view "_tView_", late supply list "_tCount)
}

/// Same orders at risk as the packing plan (and the KPI CrunchCoOrdersAtRisk)
Method TestOrdersAtRiskMatchThePackingPlan()
{
    set tPlan = ..Scalar("SELECT COUNT(*) FROM CrunchCo_Planning.OrderRisk WHERE Status IN ('late', 'noSupply')")
    set tView = ..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.StoreOrder WHERE PackingAtRisk = 'Yes'")
    do $$$AssertEquals(tView, tPlan, "orders at risk: view "_tView_", packing plan "_tPlan)
    set tNamed = ..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.StoreOrder WHERE PackingAtRisk = 'Yes' AND Blocking <> '' AND BlockingProducts <> ''")
    set tBlocked = ..Scalar("SELECT COUNT(*) FROM CrunchCo_Views.StoreOrder WHERE PackingAtRisk = 'Yes' AND Blocking <> ''")
    do $$$AssertEquals(tNamed, tBlocked, "every blocking component has its name")
}

}
