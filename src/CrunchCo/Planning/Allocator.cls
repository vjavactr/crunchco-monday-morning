/// Orders at risk - pure allocation engine (no database access, unit tested).
/// <p>Store orders are served in order of their committed ship date. For each order the engine looks
/// for the earliest date, from its ship date on, when every component of its baskets is available,
/// then reserves the components:</p>
/// <ul>
/// <li>stock lots first, oldest good stock first (a lot only serves an order if it still has more
/// than <var>pMinShelfDays</var> days of shelf life on the packing date);</li>
/// <li>then incoming supply, earliest expected arrival first (incoming goods are assumed fresh).</li>
/// </ul>
/// <p>Inputs are local arrays, all dates in $horolog days:</p>
/// <ul>
/// <li>pOrders(seq) = $lb(orderId, shipH, store); pOrders(seq, "lines", basket) = quantity</li>
/// <li>pBom(basket, component) = quantity per basket</li>
/// <li>pLots(component, n) = $lb(quantity, expirationH or "")</li>
/// <li>pInbound(component, n) = $lb(quantity, expectedArrivalH, supplierId, reference)</li>
/// </ul>
/// <p>pLots and pInbound are consumed (passed by reference).</p>
Class CrunchCo.Planning.Allocator [ Abstract ]
{

/// Returns { orders: [ { orderId, store, shipDate, packDate, status, daysLate, blocking } ], summary }.
/// status: onTime, late (packable after the ship date), noSupply (not packable before pHorizonH).
/// blocking: [ { component, shortfall, availableOn } ] - the components short on the ship date.
ClassMethod Run(ByRef pOrders, ByRef pBom, ByRef pLots, ByRef pInbound, pAsOfH As %Integer, pMinShelfDays As %Integer, pHorizonH As %Integer) As %DynamicObject
{
    set tOut = [], (tOnTime, tLate, tNoSupply) = 0
    set tSeq = ""
    for {
        set tSeq = $order(pOrders(tSeq), 1, tOrder)
        quit:tSeq=""
        kill tReq
        do ..Requirements(.pOrders, tSeq, .pBom, .tReq)
        set tShipH = $listget(tOrder, 2)
        // An overdue order is packed as soon as possible
        set tDueH = $select(tShipH < pAsOfH: pAsOfH, 1: tShipH)

        set tBlocking = ..Shortfalls(.tReq, .pLots, .pInbound, tDueH, pMinShelfDays)
        set tPackH = $select(tBlocking.%Size() = 0: tDueH, 1: ..EarliestDate(.tReq, .pLots, .pInbound, tDueH, pMinShelfDays, pHorizonH))

        // For each short component, when it is available again for this order (before reserving)
        set tIter = tBlocking.%GetIterator()
        while tIter.%GetNext(, .tB) {
            kill tOne
            set tOne(tB.component) = tReq(tB.component)
            set tAvail = ..EarliestDate(.tOne, .pLots, .pInbound, tDueH, pMinShelfDays, pHorizonH)
            do tB.%Set("availableOn", $select(tAvail = "": "", 1: $zdate(tAvail, 3)), $select(tAvail = "": "null", 1: "string"))
        }
        if tPackH '= "" do ..Reserve(.tReq, .pLots, .pInbound, tPackH, pMinShelfDays)

        set tStatus = $select(tPackH = "": "noSupply", tPackH = tDueH: "onTime", 1: "late")
        if tStatus = "onTime" { set tOnTime = tOnTime + 1 } elseif tStatus = "late" { set tLate = tLate + 1 } else { set tNoSupply = tNoSupply + 1 }
        set tRow = {
            "orderId": ($listget(tOrder, 1)),
            "store": ($listget(tOrder, 3)),
            "shipDate": ($zdate(tShipH, 3)),
            "packDate": ($select(tPackH = "": "", 1: $zdate(tPackH, 3))),
            "status": (tStatus),
            "daysLate": ($select(tPackH = "": "", 1: tPackH - tDueH)),
            "blocking": (tBlocking)
        }
        if tPackH = "" { do tRow.%Set("packDate", "", "null"), tRow.%Set("daysLate", "", "null") }
        do tOut.%Push(tRow)
    }
    quit { "orders": (tOut), "summary": { "planned": (tOut.%Size()), "onTime": (tOnTime), "late": (tLate), "noSupply": (tNoSupply) } }
}

/// tReq(component) = quantity needed by the order
ClassMethod Requirements(ByRef pOrders, pSeq As %String, ByRef pBom, Output pReq)
{
    kill pReq
    set tBasket = ""
    for {
        set tBasket = $order(pOrders(pSeq, "lines", tBasket), 1, tQty)
        quit:tBasket=""
        set tPart = ""
        for {
            set tPart = $order(pBom(tBasket, tPart), 1, tPer)
            quit:tPart=""
            set pReq(tPart) = $get(pReq(tPart)) + (tQty * tPer)
        }
    }
}

/// Quantity of a component usable on day pDayH: lots still good enough plus supply arrived by then.
ClassMethod Usable(pPart As %String, ByRef pLots, ByRef pInbound, pDayH As %Integer, pMinShelfDays As %Integer) As %Numeric
{
    set tTotal = 0, n = ""
    for {
        set n = $order(pLots(pPart, n), 1, tLot)
        quit:n=""
        set tExp = $listget(tLot, 2)
        continue:((tExp '= "") && (tExp <= (pDayH + pMinShelfDays)))
        set tTotal = tTotal + $listget(tLot, 1)
    }
    set n = ""
    for {
        set n = $order(pInbound(pPart, n), 1, tIn)
        quit:n=""
        continue:($listget(tIn, 2) > pDayH)
        set tTotal = tTotal + $listget(tIn, 1)
    }
    quit tTotal
}

/// Components short on day pDayH: [ { component, needed, usable, shortfall } ]
ClassMethod Shortfalls(ByRef pReq, ByRef pLots, ByRef pInbound, pDayH As %Integer, pMinShelfDays As %Integer) As %DynamicArray
{
    set tOut = [], tPart = ""
    for {
        set tPart = $order(pReq(tPart), 1, tNeed)
        quit:tPart=""
        set tUsable = ..Usable(tPart, .pLots, .pInbound, pDayH, pMinShelfDays)
        continue:tUsable>=tNeed
        do tOut.%Push({ "component": (tPart), "needed": (tNeed), "usable": (tUsable), "shortfall": (tNeed - tUsable) })
    }
    quit tOut
}

/// Earliest day from pFromH to pHorizonH when every requirement is covered, "" if none.
/// Candidate days: pFromH and every expected arrival of a required component.
ClassMethod EarliestDate(ByRef pReq, ByRef pLots, ByRef pInbound, pFromH As %Integer, pMinShelfDays As %Integer, pHorizonH As %Integer) As %String
{
    kill tDays
    set tDays(pFromH) = ""
    set tPart = ""
    for {
        set tPart = $order(pReq(tPart))
        quit:tPart=""
        set n = ""
        for {
            set n = $order(pInbound(tPart, n), 1, tIn)
            quit:n=""
            set tDay = $listget(tIn, 2)
            set:((tDay > pFromH) && (tDay <= pHorizonH)) tDays(tDay) = ""
        }
    }
    set tDay = ""
    for {
        set tDay = $order(tDays(tDay))
        quit:tDay=""
        quit:(..Shortfalls(.pReq, .pLots, .pInbound, tDay, pMinShelfDays).%Size() = 0)
    }
    quit tDay
}

/// Consumes the requirements on day pDayH: lots by earliest expiry first, then supply by earliest arrival.
ClassMethod Reserve(ByRef pReq, ByRef pLots, ByRef pInbound, pDayH As %Integer, pMinShelfDays As %Integer)
{
    set tPart = ""
    for {
        set tPart = $order(pReq(tPart), 1, tNeed)
        quit:tPart=""
        // Usable lots, earliest expiry first (undated last)
        kill tSort
        set n = ""
        for {
            set n = $order(pLots(tPart, n), 1, tLot)
            quit:n=""
            set tExp = $listget(tLot, 2)
            continue:((tExp '= "") && (tExp <= (pDayH + pMinShelfDays)))
            continue:($listget(tLot, 1) <= 0)
            set tSort($select(tExp = "": 999999, 1: tExp), n) = ""
        }
        set tKey = ""
        for {
            quit:tNeed<=0
            set tKey = $order(tSort(tKey))
            quit:tKey=""
            set n = ""
            for {
                quit:tNeed<=0
                set n = $order(tSort(tKey, n))
                quit:n=""
                set tQty = $listget(pLots(tPart, n), 1)
                set tTake = $select(tQty < tNeed: tQty, 1: tNeed)
                set $list(pLots(tPart, n), 1) = tQty - tTake, tNeed = tNeed - tTake
            }
        }
        // Then supply arrived by that day, earliest first
        kill tSort
        set n = ""
        for {
            set n = $order(pInbound(tPart, n), 1, tIn)
            quit:n=""
            continue:(($listget(tIn, 2) > pDayH) || ($listget(tIn, 1) <= 0))
            set tSort($listget(tIn, 2), n) = ""
        }
        set tKey = ""
        for {
            quit:tNeed<=0
            set tKey = $order(tSort(tKey))
            quit:tKey=""
            set n = ""
            for {
                quit:tNeed<=0
                set n = $order(tSort(tKey, n))
                quit:n=""
                set tQty = $listget(pInbound(tPart, n), 1)
                set tTake = $select(tQty < tNeed: tQty, 1: tNeed)
                set $list(pInbound(tPart, n), 1) = tQty - tTake, tNeed = tNeed - tTake
            }
        }
    }
}

}
