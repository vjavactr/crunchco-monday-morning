/// CrunchCo Monday Morning REST API, web application /api/crunchco (namespace SC, password authentication).
/// <ul>
/// <li>GET /v1/health</li>
/// <li>GET /v1/lots/next-expiring?item=PART003[&amp;location=LOC-WARE-001][&amp;asOf=2026-12-11][&amp;minDays=21]</li>
/// <li>GET /v1/lots?item=PART003 (same parameters: every lot of the item in FEFO order, with its status)</li>
/// <li>GET /v1/supply/late</li>
/// <li>GET /v1/humidity/status[?location=LOC-WARE-001]</li>
/// <li>GET /v1/briefing (the Monday Morning page data)</li>
/// <li>GET /v1/planning[?refresh=1] (orders at risk, component outlook, reorder suggestions)</li>
/// </ul>
/// Interactive documentation, built from this class: /crunchco/docs.html (see CrunchCo.REST.OpenAPI).
Class CrunchCo.API.Dispatch Extends %CSP.REST
{

Parameter VERSION = "1.0.0";

Parameter CONTENTTYPE = "application/json";

Parameter CHARSET = "utf-8";

Parameter HandleCorsRequest = 1;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
  <Route Url="/v1/health" Method="GET" Call="Health"/>
  <Route Url="/v1/lots/next-expiring" Method="GET" Call="NextExpiringLot"/>
  <Route Url="/v1/lots" Method="GET" Call="Lots"/>
  <Route Url="/v1/supply/late" Method="GET" Call="LateSupply"/>
  <Route Url="/v1/humidity/status" Method="GET" Call="HumidityStatus"/>
  <Route Url="/v1/briefing" Method="GET" Call="Briefing"/>
  <Route Url="/v1/planning" Method="GET" Call="Planning"/>
</Routes>
}

/// Packing plan: store orders that cannot be packed on their ship date, the component outlook week
/// by week and the reorder suggestions. With refresh=1 the plan runs again and the store order cube
/// is rebuilt, so the CrunchCoOrdersAtRisk KPI and its SCO issues follow.
/// @query refresh 1 runs the plan again before answering (a few seconds)
ClassMethod Planning() As %Status
{
    if $get(%request.Data("refresh", 1)) = 1 {
        set tSC = ##class(CrunchCo.Planning.Service).Refresh()
        quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))
    }
    set tSC = ##class(CrunchCo.Planning.Service).Last(.tResult)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))
    write tResult.%ToJSON()
    quit $$$OK
}

/// Everything the Monday Morning page shows, in one call: today's actions, the KPIs with their
/// status, humidity, packing plan, stock, suppliers and store orders.
ClassMethod Briefing() As %Status
{
    set tSC = ##class(CrunchCo.UI.Briefing).Build(.tResult)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))
    write tResult.%ToJSON()
    quit $$$OK
}

/// Humidity risk by warehouse zone, from the zone sensors and the weather forecast, with the
/// humidity-sensitive lots exposed and the actions to take.
/// @query location Location id (default: the warehouse, LOC-WARE-001)
ClassMethod HumidityStatus() As %Status
{
    set tLocation = $get(%request.Data("location", 1))
    set:tLocation="" tLocation = ##class(CrunchCo.Util.Config).Get("WarehouseLocationId")
    set tSC = ##class(CrunchCo.Weather.Status).Get(tLocation, .tResult)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))
    write tResult.%ToJSON()
    quit $$$OK
}

/// Late supply at the as-of date: shipments in transit past their committed arrival and purchase
/// order lines not shipped past their requested ship date, most late first.
ClassMethod LateSupply() As %Status
{
    set tSC = ##class(CrunchCo.Supply.LateSupply).List(.tResult)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))
    write tResult.%ToJSON()
    quit $$$OK
}

/// Health check: the namespace and the as-of date the date rules use.
ClassMethod Health() As %Status
{
    set tOut = { "status": "ok", "namespace": ($namespace), "asOf": (##class(CrunchCo.Util.Config).AsOfODBC()) }
    write tOut.%ToJSON()
    quit $$$OK
}

/// Next in-stock lot of an item, skipping expired lots and lots expiring within minDays: the lot
/// the packing stations use first (first expired, first out).
/// @query item required Product id, e.g. PART003
/// @query location Location id (default: the warehouse, LOC-WARE-001)
/// @query asOf Date of the rules, YYYY-MM-DD (default: the as-of date of the data, 2026-12-11)
/// @query minDays Days of shelf life a lot must have left to ship (default 21)
/// @response 200 The lot to use, its available quantity and expiry date, and the lots skipped and why
/// @response 400 Missing item, or invalid asOf or minDays
/// @response 404 No inventory for the item, or no shippable lot (the body tells how many lots were skipped and why)
ClassMethod NextExpiringLot() As %Status
{
    set tError = ..LotQuery(.tItem, .tLocation, .tAsOfH, .tMinDays)
    quit:tError'="" ..ReplyError(..#HTTP400BADREQUEST, tError)

    set tSC = ##class(CrunchCo.Inventory.LotFinder).NextExpiringLot(tItem, tLocation, tAsOfH, tMinDays, .tResult)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))

    if tResult.lotsConsidered = 0 {
        set %response.Status = ..#HTTP404NOTFOUND
        do tResult.%Set("message", "No inventory found for item "_tItem)
    } elseif tResult.%GetTypeOf("lot") = "null" {
        set %response.Status = ..#HTTP404NOTFOUND
        do tResult.%Set("message", "No shippable lot: every lot is out of stock, expired or expires before "_tResult.shipCutoff)
    }
    write tResult.%ToJSON()
    quit $$$OK
}

/// Every lot of an item in FEFO order (first to expire first, lots without date last), each with
/// its zone, available quantity, days to expiry and status (shippable, tooSoonToShip, expired or
/// noStock); the lot GET /v1/lots/next-expiring returns has next = true. For the packing team.
/// @query item required Product id, e.g. PART003
/// @query location Location id (default: the warehouse, LOC-WARE-001)
/// @query asOf Date of the rules, YYYY-MM-DD (default: the as-of date of the data, 2026-12-11)
/// @query minDays Days of shelf life a lot must have left to ship (default 21)
/// @response 200 The lots in FEFO order and a summary (shippable lots and quantity, lots skipped and why)
/// @response 400 Missing item, or invalid asOf or minDays
/// @response 404 No inventory for the item
ClassMethod Lots() As %Status
{
    set tError = ..LotQuery(.tItem, .tLocation, .tAsOfH, .tMinDays)
    quit:tError'="" ..ReplyError(..#HTTP400BADREQUEST, tError)

    set tSC = ##class(CrunchCo.Inventory.LotFinder).ListLots(tItem, tLocation, tAsOfH, tMinDays, .tResult)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))

    if tResult.summary.lots = 0 {
        set %response.Status = ..#HTTP404NOTFOUND
        do tResult.%Set("message", "No inventory found for item "_tItem)
    }
    write tResult.%ToJSON()
    quit $$$OK
}

/// Query parameters of the lot calls; returns the error message for a 400, "" when they are valid.
ClassMethod LotQuery(Output pItem As %String, Output pLocation As %String, Output pAsOfH As %String, Output pMinDays As %String) As %String
{
    set pItem = $get(%request.Data("item", 1)), pLocation = $get(%request.Data("location", 1))
    set pAsOfH = "", pMinDays = $get(%request.Data("minDays", 1))
    quit:pItem="" "Query parameter 'item' is required, e.g. ?item=PART003"
    set tAsOf = $get(%request.Data("asOf", 1))
    if tAsOf '= "" {
        set pAsOfH = ##class(CrunchCo.Util.Config).ParseDate(tAsOf)
        quit:pAsOfH="" "asOf must be a date in YYYY-MM-DD format"
    }
    quit:((pMinDays '= "") && (pMinDays '? 1.4N)) "minDays must be a non-negative integer"
    quit ""
}

ClassMethod ReplyError(pHttpStatus As %String, pMessage As %String) As %Status
{
    set %response.Status = pHttpStatus
    set tOut = { "error": (pMessage) }
    write tOut.%ToJSON()
    quit $$$OK
}

}
