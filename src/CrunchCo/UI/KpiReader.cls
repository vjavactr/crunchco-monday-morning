/// Reads SCO Business KPI values through SCO's KPI REST API and adds
/// what the Monday Morning page needs: the exact percentage (SCO rounds it up to an integer) and the
/// status, derived from the thresholds the same way as the SCO Workbench (warning below watching
/// means higher is better).
Class CrunchCo.UI.KpiReader [ Abstract ]
{

/// { name, label, unit (percent or count or amount), value, raw, base, watching, warning, status, values }
/// <var>pExpand</var>: KPI dimension name; values then holds one { label, value, raw, base } per member.
ClassMethod Read(pName As %String, pExpand As %String = "") As %DynamicObject
{
    set tOut = { "name": (pName) }
    try {
        set tDef = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(pName)
        if '$isobject(tDef) {
            do tOut.%Set("error", "KPI not found")
            quit
        }
        do tOut.%Set("label", tDef.label)
        do tOut.%Set("watching", tDef.watchingThreshold, $select(tDef.watchingThreshold = "": "null", 1: "number"))
        do tOut.%Set("warning", tDef.warningThreshold, $select(tDef.warningThreshold = "": "null", 1: "number"))

        set tValue = ..Values(pName, "")
        if tValue.error '= "" {
            do tOut.%Set("error", tValue.error)
            quit
        }
        set tFirst = tValue.values.%Get(0)
        do ..SetFigures(tOut, tFirst)
        do tOut.%Set("status", ..Status(tOut.value, tOut.watching, tOut.warning), "string")

        if pExpand '= "" {
            set tExpanded = ..Values(pName, pExpand), tList = []
            set tIter = tExpanded.values.%GetIterator()
            while tIter.%GetNext(, .tItem) {
                set tRow = { "label": (tItem.label) }
                do ..SetFigures(tRow, tItem)
                do tList.%Push(tRow)
            }
            do tOut.%Set("values", tList)
        }
    } catch ex {
        do tOut.%Set("error", ex.DisplayString())
    }
    quit tOut
}

/// Gets the values from SCO's KPI REST API (GET /api/{ns}/scbi/v1/kpi/values/{name}), the API the
/// SCO UI and the Workbench use, with the caller's own credentials. Calling the KPI engine class
/// directly is not an option: on SCO 1.7.3 it writes a dump of %request to the current device.
ClassMethod Values(pName As %String, pExpand As %String) As %DynamicObject
{
    set tEmpty = { "values": [] }
    try {
        set tRequest = ##class(%Net.HttpRequest).%New()
        set tRequest.Server = ##class(CrunchCo.Util.Config).Get("ScoWebHost", "webgateway")
        set tRequest.Port = ##class(CrunchCo.Util.Config).Get("ScoWebPort", 80)
        set tRequest.Timeout = 30
        set tAuth = $select($isobject($get(%request)): %request.GetCgiEnv("HTTP_AUTHORIZATION"), 1: "")
        do:tAuth'="" tRequest.SetHeader("Authorization", tAuth)
        set tPath = "/api/"_$namespace_"/scbi/v1/kpi/values/"_pName
        set:pExpand'="" tPath = tPath_"?expandDimension="_pExpand
        set tSC = tRequest.Get(tPath)
        if $$$ISERR(tSC) || (tRequest.HttpResponse.StatusCode '= 200) {
            set tEmpty.error = "KPI API: "_$select($$$ISERR(tSC): $system.Status.GetErrorText(tSC), 1: "HTTP "_tRequest.HttpResponse.StatusCode)
            quit
        }
        set tResult = ##class(%DynamicObject).%FromJSON(tRequest.HttpResponse.Data)
    } catch ex {
        set tEmpty.error = ex.DisplayString()
    }
    if '$isobject($get(tResult)) || '$isobject(tResult.values) quit tEmpty
    quit tResult
}

/// Copies value, raw and base; a percentage KPI gets its exact value from raw / base.
ClassMethod SetFigures(pTarget As %DynamicObject, pItem As %DynamicObject)
{
    if '$isobject(pItem) {
        do pTarget.%Set("value", "", "null")
        quit
    }
    set tDetails = pItem.details
    if $isobject(tDetails) && (tDetails.baseValue '= "") {
        do pTarget.%Set("unit", "percent")
        do pTarget.%Set("raw", +tDetails.rawValue, "number")
        do pTarget.%Set("base", +tDetails.baseValue, "number")
        do pTarget.%Set("value", $select(+tDetails.baseValue = 0: 0, 1: $normalize(tDetails.rawValue * 100 / tDetails.baseValue, 1)), "number")
    } else {
        do pTarget.%Set("value", pItem.value, $select(pItem.value = "": "null", 1: "number"))
    }
}

/// ok, watching or warning; "" without thresholds. Same bands as the SCO Workbench.
ClassMethod Status(pValue As %String, pWatching As %String, pWarning As %String) As %String
{
    quit:((pValue = "") || (pWatching = "") || (pWarning = "") || (pWatching = pWarning)) ""
    if pWarning > pWatching {
        // lower is better
        quit $select(pValue <= pWatching: "ok", pValue <= pWarning: "watching", 1: "warning")
    }
    // higher is better
    quit $select(pValue <= pWarning: "warning", pValue <= pWatching: "watching", 1: "ok")
}

}
