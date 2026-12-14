/// Component outlook - pure weekly projection (no database access, unit tested).
/// <p>Week by week, the forecast demand of a component (demand plan x bill of materials) is served
/// from stock lots, oldest good stock first, then from supply that has arrived. A lot is lost when
/// it has <var>pMinShelfDays</var> days of shelf life left. Demand that cannot be served is carried
/// forward as a backlog; the peak backlog is the quantity to order on top of the planned supply.</p>
/// <p>Inputs (dates in $horolog days): pWeeks(n) = week start, n = 1..N, consecutive 7-day weeks;
/// pDemand(component, n) = units needed in week n; pLots(component, k) = $lb(quantity, expirationH or "");
/// pInbound(component, k) = $lb(quantity, expectedArrivalH, ...). Supply expected before the first
/// week counts in week 1.</p>
Class CrunchCo.Planning.Outlook [ Abstract ]
{

/// { component, firstShortWeek, peakBacklog, backlogAtEnd, writtenOff, weeks: [ { weekStart, demand, arrivals, writtenOff, served, backlog, stockEnd } ] }
ClassMethod Project(pPart As %String, ByRef pWeeks, ByRef pDemand, ByRef pLots, ByRef pInbound, pMinShelfDays As %Integer) As %DynamicObject
{
    // Working copies: lots by expiry (k -> $lb(qty, expH)), fresh supply as one pool
    kill tLots
    set k = ""
    for {
        set k = $order(pLots(pPart, k), 1, tLot)
        quit:k=""
        continue:($listget(tLot, 1) <= 0)
        set tExp = $listget(tLot, 2)
        set tLots($select(tExp = "": 999999, 1: tExp), k) = $listget(tLot, 1)
    }
    set tFresh = 0, tBacklog = 0, tPeak = 0, tFirst = "", tLostTotal = 0
    set tWeeks = []
    set n = ""
    for {
        set n = $order(pWeeks(n), 1, tStartH)
        quit:n=""
        set tEndH = tStartH + 7
        set tFirstWeek = ($order(pWeeks("")) = n)

        // Arrivals of the week (earlier ones in week 1)
        set tArrivals = 0, k = ""
        for {
            set k = $order(pInbound(pPart, k), 1, tIn)
            quit:k=""
            set tDay = $listget(tIn, 2)
            continue:'((tDay < tEndH) && (tFirstWeek || (tDay >= tStartH)))
            set tArrivals = tArrivals + $listget(tIn, 1)
        }
        set tFresh = tFresh + tArrivals

        // Lots no longer good enough during this week are lost
        set tLost = 0, tExp = ""
        for {
            set tExp = $order(tLots(tExp))
            quit:((tExp = "") || (tExp = 999999) || ((tExp - pMinShelfDays) >= tEndH))
            set k = ""
            for {
                set k = $order(tLots(tExp, k), 1, tQty)
                quit:k=""
                set tLost = tLost + tQty
            }
            kill tLots(tExp)
        }
        set tLostTotal = tLostTotal + tLost

        // Serve the backlog then this week's demand: oldest good lots first, then fresh supply
        set tDemand = $get(pDemand(pPart, n), 0)
        set tNeed = tBacklog + tDemand, tServed = 0
        set tExp = ""
        for {
            quit:tNeed<=0
            set tExp = $order(tLots(tExp))
            quit:tExp=""
            set k = ""
            for {
                quit:tNeed<=0
                set k = $order(tLots(tExp, k), 1, tQty)
                quit:k=""
                set tTake = $select(tQty < tNeed: tQty, 1: tNeed)
                set tLots(tExp, k) = tQty - tTake, tNeed = tNeed - tTake, tServed = tServed + tTake
                kill:tLots(tExp,k)=0 tLots(tExp, k)
            }
        }
        set tTake = $select(tFresh < tNeed: tFresh, 1: tNeed)
        set tFresh = tFresh - tTake, tNeed = tNeed - tTake, tServed = tServed + tTake
        set tBacklog = tNeed
        set:((tBacklog > 0) && (tFirst = "")) tFirst = $zdate(tStartH, 3)
        set:tBacklog>tPeak tPeak = tBacklog

        // Stock at the end of the week
        set tStock = tFresh, tExp = ""
        for {
            set tExp = $order(tLots(tExp))
            quit:tExp=""
            set k = ""
            for {
                set k = $order(tLots(tExp, k), 1, tQty)
                quit:k=""
                set tStock = tStock + tQty
            }
        }
        do tWeeks.%Push({
            "weekStart": ($zdate(tStartH, 3)), "demand": (tDemand), "arrivals": (tArrivals),
            "writtenOff": (tLost), "served": (tServed), "backlog": (tBacklog), "stockEnd": (tStock)
        })
    }
    set tOut = {
        "component": (pPart), "firstShortWeek": (tFirst), "peakBacklog": (tPeak),
        "backlogAtEnd": (tBacklog), "writtenOff": (tLostTotal), "weeks": (tWeeks)
    }
    do:tFirst="" tOut.%Set("firstShortWeek", "", "null")
    quit tOut
}

}
