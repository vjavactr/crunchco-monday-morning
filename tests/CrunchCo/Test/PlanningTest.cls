/// Orders at risk and component outlook, on small hand-made cases. No database access.
Class CrunchCo.Test.PlanningTest Extends %UnitTest.TestCase
{

/// 2026-12-11
Method AsOfH() As %Integer
{
    quit $zdateh("2026-12-11", 3)
}

/// One basket B = 2 x C1 + 1 x C2
Method Bom(Output pBom)
{
    kill pBom
    set pBom("B", "C1") = 2, pBom("B", "C2") = 1
}

Method TestOrderCoveredByStockIsOnTime()
{
    do ..Bom(.tBom)
    set tAsOf = ..AsOfH()
    set tOrders(1) = $listbuild("O1", tAsOf + 2, "Store A"), tOrders(1, "lines", "B") = 3
    set tLots("C1", "L1") = $listbuild(10, tAsOf + 60), tLots("C2", "L2") = $listbuild(5, "")
    set tPlan = ##class(CrunchCo.Planning.Allocator).Run(.tOrders, .tBom, .tLots, .tInbound, tAsOf, 21, tAsOf + 50)
    set tOrder = tPlan.orders.%Get(0)
    do $$$AssertEquals(tOrder.status, "onTime")
    do $$$AssertEquals(tOrder.daysLate, 0)
    do $$$AssertEquals($listget(tLots("C1", "L1"), 1), 4, "6 units of C1 reserved")
    do $$$AssertEquals($listget(tLots("C2", "L2"), 1), 2, "3 units of C2 reserved")
}

Method TestOrderWaitsForSupplyAndNamesTheBlockingComponent()
{
    do ..Bom(.tBom)
    set tAsOf = ..AsOfH()
    set tOrders(1) = $listbuild("O1", tAsOf + 1, "Store A"), tOrders(1, "lines", "B") = 2
    set tLots("C1", "L1") = $listbuild(1, tAsOf + 60), tLots("C2", "L2") = $listbuild(5, "")
    set tInbound("C1", "S1") = $listbuild(10, tAsOf + 4, "SUP", "SHIP1", "inTransit")
    set tPlan = ##class(CrunchCo.Planning.Allocator).Run(.tOrders, .tBom, .tLots, .tInbound, tAsOf, 21, tAsOf + 50)
    set tOrder = tPlan.orders.%Get(0)
    do $$$AssertEquals(tOrder.status, "late")
    do $$$AssertEquals(tOrder.daysLate, 3)
    do $$$AssertEquals(tOrder.blocking.%Size(), 1)
    do $$$AssertEquals(tOrder.blocking.%Get(0).component, "C1")
    do $$$AssertEquals(tOrder.blocking.%Get(0).shortfall, 3)
    do $$$AssertEquals(tOrder.blocking.%Get(0).availableOn, $zdate(tAsOf + 4, 3))
    do $$$AssertEquals($listget(tLots("C1", "L1"), 1), 0, "the stock lot is used first")
    do $$$AssertEquals($listget(tInbound("C1", "S1"), 1), 7, "then 3 units of the shipment")
}

Method TestLotTooCloseToExpiryCannotServeALaterOrder()
{
    do ..Bom(.tBom)
    set tAsOf = ..AsOfH()
    // Ships in 10 days; the lot expires in 25 days, so only 15 days of shelf life are left: not usable
    set tOrders(1) = $listbuild("O1", tAsOf + 10, "Store A"), tOrders(1, "lines", "B") = 1
    set tLots("C1", "L1") = $listbuild(10, tAsOf + 25), tLots("C2", "L2") = $listbuild(5, "")
    set tPlan = ##class(CrunchCo.Planning.Allocator).Run(.tOrders, .tBom, .tLots, .tInbound, tAsOf, 21, tAsOf + 50)
    do $$$AssertEquals(tPlan.orders.%Get(0).status, "noSupply")
    do $$$AssertEquals(tPlan.summary.noSupply, 1)
}

Method TestEarlierOrderIsServedFirst()
{
    do ..Bom(.tBom)
    set tAsOf = ..AsOfH()
    set tOrders(1) = $listbuild("FIRST", tAsOf + 1, "Store A"), tOrders(1, "lines", "B") = 1
    set tOrders(2) = $listbuild("SECOND", tAsOf + 2, "Store B"), tOrders(2, "lines", "B") = 1
    set tLots("C1", "L1") = $listbuild(2, ""), tLots("C2", "L2") = $listbuild(5, "")
    set tPlan = ##class(CrunchCo.Planning.Allocator).Run(.tOrders, .tBom, .tLots, .tInbound, tAsOf, 21, tAsOf + 50)
    do $$$AssertEquals(tPlan.orders.%Get(0).status, "onTime")
    do $$$AssertEquals(tPlan.orders.%Get(1).status, "noSupply")
}

Method TestOutlookFindsTheFirstShortWeekAndThePeakBacklog()
{
    set tAsOf = ..AsOfH()
    for n = 1:1:4 { set tWeeks(n) = tAsOf + 1 + ((n - 1) * 7) }
    // 100 in stock, 60 needed per week, 50 arriving in week 3
    set tLots("C1", "L1") = $listbuild(100, "")
    for n = 1:1:4 { set tDemand("C1", n) = 60 }
    set tInbound("C1", "P1") = $listbuild(50, tAsOf + 16, "SUP", "PO1", "ordered")
    set tRow = ##class(CrunchCo.Planning.Outlook).Project("C1", .tWeeks, .tDemand, .tLots, .tInbound, 21)
    // week 1: 100-60 = 40; week 2: 40-60 -> backlog 20; week 3: +50 -> 30 left after backlog, 30 short; week 4: 90 short
    do $$$AssertEquals(tRow.firstShortWeek, $zdate(tAsOf + 8, 3))
    do $$$AssertEquals(tRow.weeks.%Get(1).backlog, 20)
    do $$$AssertEquals(tRow.weeks.%Get(2).backlog, 30)
    do $$$AssertEquals(tRow.peakBacklog, 90)
}

Method TestOutlookWritesOffLotsThatGetTooOld()
{
    set tAsOf = ..AsOfH()
    for n = 1:1:3 { set tWeeks(n) = tAsOf + 1 + ((n - 1) * 7) }
    // The lot has 30 days left: usable until day 9, lost in week 2
    set tLots("C1", "L1") = $listbuild(100, tAsOf + 30)
    set tDemand("C1", 1) = 10, tDemand("C1", 2) = 10, tDemand("C1", 3) = 10
    set tRow = ##class(CrunchCo.Planning.Outlook).Project("C1", .tWeeks, .tDemand, .tLots, .tInbound, 21)
    do $$$AssertEquals(tRow.weeks.%Get(0).served, 10)
    do $$$AssertEquals(tRow.writtenOff, 90)
    do $$$AssertEquals(tRow.firstShortWeek, $zdate(tAsOf + 8, 3))
    do $$$AssertEquals(tRow.peakBacklog, 20)
}

Method TestReliableSupplierInTimeIsRecommended()
{
    set tAsOf = ..AsOfH(), tNeed = tAsOf + 10
    // $lb(name, delay, transit, lead, on-time rate)
    set tSup("A") = $listbuild("Alpha", 1, 3, 20, 90), tSup("B") = $listbuild("Bravo", 2, 3, 5, 70), tSup("C") = $listbuild("Charlie", 0, 2, 3, 60)
    set tCand("A") = 2, tCand("B") = 1.5, tCand("C") = ""
    set tOptions = ##class(CrunchCo.Planning.Service).RankSuppliers(.tCand, 100, tAsOf, tNeed, .tSup)
    do $$$AssertEquals(tOptions.%Size(), 3)
    set tFirst = tOptions.%Get(0)
    do $$$AssertEquals(tFirst.supplier, "Bravo", "the most reliable supplier that arrives in time")
    do $$$AssertTrue(tFirst.recommended && tFirst.inTime)
    do $$$AssertEquals(tFirst.orderBy, $zdate(tNeed - 5, 3), "order by: the need minus the lead time")
    do $$$AssertEquals(tFirst.cost, 150, "average unit price x quantity")
    do $$$AssertEquals(tOptions.%Get(1).supplier, "Charlie")
    do $$$AssertEquals(tOptions.%Get(1).%GetTypeOf("cost"), "null", "no price known")
    set tLast = tOptions.%Get(2)
    do $$$AssertEquals(tLast.supplier, "Alpha", "the most reliable, but too slow: last")
    do $$$AssertTrue('tLast.inTime && 'tLast.recommended)
    do $$$AssertEquals(tLast.arrivesBy, $zdate(tAsOf + 20, 3))
}

Method TestNoSupplierInTimeRecommendsTheEarliestArrival()
{
    set tAsOf = ..AsOfH(), tNeed = tAsOf + 2
    set tSup("A") = $listbuild("Alpha", 1, 3, 5, 90), tSup("B") = $listbuild("Bravo", 2, 3, 3.2, 50)
    set tCand("A") = "", tCand("B") = ""
    set tOptions = ##class(CrunchCo.Planning.Service).RankSuppliers(.tCand, 10, tAsOf, tNeed, .tSup)
    set tFirst = tOptions.%Get(0)
    do $$$AssertEquals(tFirst.supplier, "Bravo", "nobody in time: the earliest arrival (lead 3.2 days, rounded up to 4)")
    do $$$AssertTrue(tFirst.urgent && 'tFirst.inTime)
    do $$$AssertEquals(tFirst.orderBy, $zdate(tAsOf, 3), "order today")
    do $$$AssertEquals(tFirst.arrivesBy, $zdate(tAsOf + 4, 3))
}

}
