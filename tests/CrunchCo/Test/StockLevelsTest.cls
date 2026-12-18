/// Stock against the inventory thresholds, and the expiry ladder, on hand-made cases. No database access.
Class CrunchCo.Test.StockLevelsTest Extends %UnitTest.TestCase
{

/// 2026-12-11, the dataset as-of date
Method AsOfH() As %Integer
{
    quit $zdateh("2026-12-11", 3)
}

Method TestShippableStockAgainstTheMinimum()
{
    set tAsOf = ..AsOfH()
    // C1: 50 shippable, 400 that expire within 21 days (they do not count), minimum 100
    set tThresholds("C1") = $listbuild(100, 1000)
    set tLots("C1", "L1") = $listbuild(50, tAsOf + 22), tLots("C1", "L2") = $listbuild(400, tAsOf + 21)
    // C2: enough shippable stock
    set tThresholds("C2") = $listbuild(100, 1000)
    set tLots("C2", "L3") = $listbuild(150, "")
    set tInbound("C1", "S1") = $listbuild(30, tAsOf + 5), tInbound("C1", "P1") = $listbuild(10, tAsOf + 3)
    set tResult = ##class(CrunchCo.Inventory.StockLevels).Levels(.tThresholds, .tLots, .tInbound, tAsOf, 21)
    do $$$AssertEquals(tResult.belowMinimum.%Size(), 1, "only C1 is below its minimum")
    set tRow = tResult.belowMinimum.%Get(0)
    do $$$AssertEquals(tRow.component, "C1")
    do $$$AssertEquals(tRow.shippable, 50, "a lot that expires on the cutoff day cannot ship")
    do $$$AssertEquals(tRow.onTheWay, 40)
    do $$$AssertEquals(tRow.nextArrival, $zdate(tAsOf + 3, 3))
    do $$$AssertTrue('tRow.covered, "50 + 40 on the way < 100")
    do $$$AssertEquals(tResult.overMaximum.%Size(), 0)
}

Method TestSupplyOnTheWayCoversTheMinimum()
{
    set tAsOf = ..AsOfH()
    set tThresholds("C1") = $listbuild(100, 1000)
    set tLots("C1", "L1") = $listbuild(20, tAsOf + 40)
    set tInbound("C1", "S1") = $listbuild(80, tAsOf + 2)
    set tResult = ##class(CrunchCo.Inventory.StockLevels).Levels(.tThresholds, .tLots, .tInbound, tAsOf, 21)
    do $$$AssertTrue(tResult.belowMinimum.%Get(0).covered)
    do $$$AssertEquals(tResult.belowMinimum.%Get(0).%GetTypeOf("covered"), "boolean")
}

Method TestOverTheMaximumCountsWhatExpiresSoon()
{
    set tAsOf = ..AsOfH()
    set tThresholds("C1") = $listbuild(10, 100)
    // Not expired: 120 + 60 (expires within 21 days); the expired lot does not count
    set tLots("C1", "L1") = $listbuild(120, tAsOf + 60), tLots("C1", "L2") = $listbuild(60, tAsOf + 5), tLots("C1", "L3") = $listbuild(500, tAsOf)
    set tResult = ##class(CrunchCo.Inventory.StockLevels).Levels(.tThresholds, .tLots, .tInbound, tAsOf, 21)
    set tRow = tResult.overMaximum.%Get(0)
    do $$$AssertEquals(tRow.stock, 180)
    do $$$AssertEquals(tRow.excess, 80)
    do $$$AssertEquals(tRow.expiringSoon, 60)
}

Method TestLadderBuckets()
{
    set tAsOf = ..AsOfH()
    set tLots("C1", "EXP") = $listbuild(5, tAsOf), tLots("C1", "D1") = $listbuild(7, tAsOf + 1)
    set tLots("C1", "D21") = $listbuild(11, tAsOf + 21), tLots("C1", "D22") = $listbuild(13, tAsOf + 22)
    set tLots("C1", "D200") = $listbuild(17, tAsOf + 200), tLots("C1", "NODATE") = $listbuild(19, "")
    set tLots("C1", "EMPTY") = $listbuild(0, tAsOf + 10)
    set tResult = ##class(CrunchCo.Inventory.StockLevels).Levels(.tThresholds, .tLots, .tInbound, tAsOf, 21)
    set tIter = tResult.ladder.%GetIterator()
    while tIter.%GetNext(, .tB) { set tQty(tB.label) = tB.quantity, tStatus(tB.label) = tB.status }
    do $$$AssertEquals(tQty("Expired"), 5, "a lot expiring on the as-of date is expired")
    do $$$AssertEquals(tQty("1-7 days"), 7)
    do $$$AssertEquals(tQty("8-14 days"), 0, "a lot with no stock left is not counted")
    do $$$AssertEquals(tQty("15-21 days"), 11)
    do $$$AssertEquals(tStatus("15-21 days"), "tooSoonToShip")
    do $$$AssertEquals(tQty("22-30 days"), 13)
    do $$$AssertEquals(tStatus("22-30 days"), "canShip")
    do $$$AssertEquals(tQty("Over 90 days"), 17)
    do $$$AssertEquals(tQty("No date"), 19)
    do $$$AssertEquals(tStatus("Expired"), "expired")
}

}
