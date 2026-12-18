/// FEFO rule tests. They use in-memory lots only and never touch SC_Data.
Class CrunchCo.Test.LotFinderTest Extends %UnitTest.TestCase
{

/// 2026-12-11, the dataset as-of date
Method AsOfH() As %Integer
{
    quit $zdateh("2026-12-11", 3)
}

Method Lot(pId As %String, pExpiration As %String, pQuantity As %Numeric = 10, pReserved As %Numeric = 0) As %DynamicObject
{
    quit {
        "lotId": (pId), "item": "PART003", "location": "LOC-WARE-001",
        "quantity": (pQuantity), "reserved": (pReserved), "uom": "Each",
        "expirationH": ($select(pExpiration = "": "", 1: $zdateh(pExpiration, 3)))
    }
}

Method TestPicksEarliestShippableLot()
{
    set tLots = [].%Push(..Lot("L3", "2027-01-19")).%Push(..Lot("L1", "2027-01-11")).%Push(..Lot("L2", "2027-01-18"))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tResult.lot.lotId, "L1", "earliest expiry after the cutoff wins")
    do $$$AssertEquals(tResult.lot.daysToExpiry, 31)
}

Method TestSameDateFollowsTheListOrder()
{
    // Two lots expire the same day: the lot id decides, whatever the order the lots come in,
    // and the lot flagged next is the first shippable lot of the list
    set tLots = [].%Push(..Lot("ff7cdb7c", "2027-01-10", 250)).%Push(..Lot("4a296906", "2027-01-10", 790)).%Push(..Lot("SOON", "2026-12-19"))
    set tPick = ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tPick.lot.lotId, "4a296906", "same date: lowest lot id first")
    set tList = ##class(CrunchCo.Inventory.LotFinder).SortLots(tLots, ..AsOfH(), 21).lots
    set (tFirstShippable, tNext) = "", tIter = tList.%GetIterator()
    while tIter.%GetNext(, .tLot) {
        set:((tFirstShippable = "") && (tLot.status = "shippable")) tFirstShippable = tLot.lotId
        set:tLot.next tNext = tLot.lotId
    }
    do $$$AssertEquals(tNext, tFirstShippable, "the next lot is the first shippable lot of the list")
    set tUndated = [].%Push(..Lot("U2", "")).%Push(..Lot("U1", ""))
    do $$$AssertEquals(##class(CrunchCo.Inventory.LotFinder).PickNextLot(tUndated, ..AsOfH(), 21).lot.lotId, "U1", "undated lots: lowest lot id first")
}

Method TestSkipsExpiredAndTooSoon()
{
    set tLots = [].%Push(..Lot("EXPIRED", "2026-11-30")).%Push(..Lot("ASOF", "2026-12-11")).%Push(..Lot("SOON", "2026-12-24")).%Push(..Lot("OK", "2027-01-11"))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tResult.lot.lotId, "OK")
    do $$$AssertEquals(tResult.skipped.expired, 2, "a lot expiring on the as-of date is expired")
    do $$$AssertEquals(tResult.skipped.tooSoonToShip, 1)
}

Method TestCutoffIsExclusive()
{
    // as-of + 21 days = 2027-01-01: a lot expiring that day cannot be shipped
    set tLots = [].%Push(..Lot("CUTOFF", "2027-01-01")).%Push(..Lot("NEXT", "2027-01-02"))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tResult.shipCutoff, "2027-01-01")
    do $$$AssertEquals(tResult.lot.lotId, "NEXT")
}

Method TestSkipsEmptyAndFullyReservedLots()
{
    set tLots = [].%Push(..Lot("EMPTY", "2027-01-05", 0)).%Push(..Lot("RESERVED", "2027-01-06", 10, 10)).%Push(..Lot("OK", "2027-01-20", 10, 4))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tResult.lot.lotId, "OK")
    do $$$AssertEquals(tResult.lot.availableQuantity, 6)
    do $$$AssertEquals(tResult.skipped.noStock, 2)
}

Method TestUndatedLotComesLast()
{
    set tLots = [].%Push(..Lot("UNDATED", "")).%Push(..Lot("DATED", "2027-02-01"))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tResult.lot.lotId, "DATED")
}

Method TestShippableQuantity()
{
    // counted: OK1 (10) + OK2 (10 - 3) + UNDATED (5); not counted: expired, too soon, empty
    set tLots = [].%Push(..Lot("EXPIRED", "2026-12-01")).%Push(..Lot("SOON", "2026-12-30")).%Push(..Lot("EMPTY", "2027-02-01", 0))
    do tLots.%Push(..Lot("OK1", "2027-01-15")).%Push(..Lot("OK2", "2027-03-01", 10, 3)).%Push(..Lot("UNDATED", "", 5))
    do $$$AssertEquals(##class(CrunchCo.Inventory.LotFinder).ShippableQuantity(tLots, ..AsOfH(), 21), 22)
    do $$$AssertEquals(##class(CrunchCo.Inventory.LotFinder).ShippableQuantity([], ..AsOfH(), 21), 0)
}

Method TestNoShippableLot()
{
    set tLots = [].%Push(..Lot("SOON", "2026-12-20"))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tResult.%GetTypeOf("lot"), "null")
    do $$$AssertEquals(tResult.lotsConsidered, 1)
}

/// GET /v1/lots: every lot in FEFO order with its status, the next lot flagged
Method TestListsLotsInFefoOrder()
{
    set tLots = [].%Push(..Lot("UNDATED", "")).%Push(..Lot("LATER", "2027-02-01")).%Push(..Lot("EXPIRED", "2026-12-01"))
    do tLots.%Push(..Lot("SOON", "2026-12-24")).%Push(..Lot("EMPTY", "2027-01-05", 5, 5)).%Push(..Lot("NEXT", "2027-01-11"))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).SortLots(tLots, ..AsOfH(), 21)
    set tOrder = ""
    for i = 0:1:tResult.lots.%Size() - 1 { set tOrder = tOrder_$select(i: ",", 1: "")_tResult.lots.%Get(i).lotId }
    do $$$AssertEquals(tOrder, "EXPIRED,SOON,EMPTY,NEXT,LATER,UNDATED", "by expiration date, undated last")
    do $$$AssertEquals(tResult.lots.%Get(0).status, "expired")
    do $$$AssertEquals(tResult.lots.%Get(1).status, "tooSoonToShip")
    do $$$AssertEquals(tResult.lots.%Get(2).status, "noStock")
    do $$$AssertEquals(tResult.lots.%Get(3).status, "shippable")
    do $$$AssertEquals(tResult.lots.%Get(5).%GetTypeOf("expirationDate"), "null")
    set tNext = ""
    for i = 0:1:tResult.lots.%Size() - 1 { set:tResult.lots.%Get(i).next tNext = tNext_tResult.lots.%Get(i).lotId }
    do $$$AssertEquals(tNext, "NEXT", "one lot flagged, the one next-expiring returns")
    do $$$AssertEquals(tNext, ##class(CrunchCo.Inventory.LotFinder).PickNextLot(tLots, ..AsOfH(), 21).lot.lotId)
    do $$$AssertEquals(tResult.summary.lots, 6)
    do $$$AssertEquals(tResult.summary.shippable, 3, "NEXT, LATER and UNDATED")
    do $$$AssertEquals(tResult.summary.shippableQuantity, 30)
    do $$$AssertEquals(tResult.summary.expired, 1)
    do $$$AssertEquals(tResult.summary.tooSoonToShip, 1)
    do $$$AssertEquals(tResult.summary.noStock, 1)
}

/// No shippable lot: nothing flagged
Method TestListWithoutShippableLotFlagsNothing()
{
    set tLots = [].%Push(..Lot("SOON", "2026-12-20"))
    set tResult = ##class(CrunchCo.Inventory.LotFinder).SortLots(tLots, ..AsOfH(), 21)
    do $$$AssertEquals(tResult.lots.%Size(), 1)
    do $$$AssertNotTrue(tResult.lots.%Get(0).next)
    do $$$AssertEquals(tResult.summary.shippable, 0)
}

}
