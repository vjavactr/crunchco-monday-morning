/// Creates and updates SCO issues (SC.Data.Issue) raised by CrunchCo.
/// <p>Severity follows the SCO scale: 1 = most critical ... 5 = least critical.
/// Status: open, workflow..., closed. The issues use the same fields as the ones SCO raises for its
/// own KPIs (triggerType KPI, triggerObjectId = KPI name), so they are grouped with them in the UI.</p>
Class CrunchCo.Issue.IssueService [ Abstract ]
{

/// Name shared by the humidity KPI and the issues it raises, so SCO groups them together.
Parameter HUMIDITYTRIGGER = "CrunchCoWarehouseHumidityHigh";

Parameter HUMIDITYSEVERITY = 2;

/// SC.Data.Issue.description MAXLEN
Parameter DESCRIPTIONMAXLEN = 128;

/// SC.Data.Issue.issueData MAXLEN
Parameter DATAMAXLEN = 512;

/// Raises a humidity issue for a location (a warehouse zone, or the warehouse itself when it has no
/// zones), or refreshes the data of the one already open.
/// <var>pLots</var>: the exposed lots (by default the humidity-sensitive lots of the location);
/// <var>pLabel</var>: name shown in the description (by default the location id).
/// The issue carries a compact summary; GET /api/crunchco/v1/humidity/status has the full list of lots.
ClassMethod RaiseHumidityIssue(pLocationId As %String, pAssessment As %DynamicObject, Output pIssueUid As %String, pLots As %DynamicArray = "", pLabel As %String = "") As %Status
{
    set tSC = $$$OK
    try {
        set tLots = pLots
        if '$isobject(tLots) {
            set tSC = ##class(CrunchCo.Inventory.Exposure).HumiditySensitiveLots(pLocationId, .tLots)
            quit:$$$ISERR(tSC)
        }
        set tDescription = $extract("Humidity HIGH in "_$select(pLabel = "": pLocationId, 1: pLabel)_": "_pAssessment.forecastHoursAboveHigh_
                           " h at "_pAssessment.thresholds.highPct_" percent or more, "_
                           tLots.%Size()_" sensitive lots exposed", 1, ..#DESCRIPTIONMAXLEN)
        set tData = ..CompactHumidityData(pAssessment, tLots, ..#DATAMAXLEN)

        set pIssueUid = ..FindOpenIssue(..#HUMIDITYTRIGGER, pLocationId, .tId)
        if pIssueUid '= "" {
            set tIssue = ##class(SC.Data.Issue).%OpenId(tId, , .tSC)
            quit:$$$ISERR(tSC)
        } else {
            set tIssue = ##class(SC.Data.Issue).%New()
            set pIssueUid = $system.Util.CreateGUID()
            set tIssue.uid = pIssueUid
            set tIssue.status = "open"
            set tIssue.severity = ..#HUMIDITYSEVERITY
            set tIssue.triggerType = "KPI"
            set tIssue.triggerObjectId = ..#HUMIDITYTRIGGER
            set tIssue.impactedObjectType = "Location"
            set tIssue.impactedObjectId = pLocationId
        }
        set tIssue.description = tDescription
        set tIssue.issueData = tData
        set tSC = tIssue.%Save()
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Summary of a humidity assessment and of the exposed lots as JSON of at most <var>pMaxLen</var>
/// characters: figures first, then as many of the soonest-expiring lots as fit.
ClassMethod CompactHumidityData(pAssessment As %DynamicObject, pLots As %DynamicArray, pMaxLen As %Integer = 512) As %String
{
    set tByCategory = {}, tQuantity = 0
    set tIter = pLots.%GetIterator()
    while tIter.%GetNext(, .tLot) {
        do tByCategory.%Set(tLot.category, tByCategory.%Get(tLot.category) + tLot.availableQuantity)
        set tQuantity = tQuantity + tLot.availableQuantity
    }
    set tData = {
        "level": (pAssessment.level),
        "humidityNow": (pAssessment.currentHumidity),
        "forecastMax": (pAssessment.maxForecastHumidity),
        "forecastMaxAt": (pAssessment.maxForecastAt),
        "humidHours": (pAssessment.forecastHoursAboveHigh),
        "exposedLots": (pLots.%Size()),
        "exposedQuantity": (tQuantity),
        "quantityByCategory": (tByCategory),
        "firstLots": []
    }
    set tIter = pLots.%GetIterator()
    while tIter.%GetNext(, .tLot) {
        do tData.firstLots.%Push([ (tLot.item), (tLot.availableQuantity), (tLot.expirationDate) ])
        if $length(tData.%ToJSON()) > pMaxLen {
            do tData.firstLots.%Remove(tData.firstLots.%Size() - 1)
            quit
        }
    }
    quit tData.%ToJSON()
}

/// Closes the open humidity issue of a location, if any, through SCO
/// (SC.Core.API.KPI.IssueApiImpl.closeIssueWithComment). <var>pIssueUid</var> is "" when none was open.
ClassMethod CloseHumidityIssue(pLocationId As %String, pAssessment As %DynamicObject, Output pIssueUid As %String, pComment As %String = "") As %Status
{
    set tSC = $$$OK
    try {
        set pIssueUid = ..FindOpenIssue(..#HUMIDITYTRIGGER, pLocationId, .tId)
        quit:pIssueUid=""
        set tIssue = ##class(SC.Data.Issue).%OpenId(tId, , .tSC)
        quit:$$$ISERR(tSC)
        set tComment = $select(pComment '= "": pComment, 1: "Closed automatically: humidity back to "_pAssessment.level_
                       " (now "_pAssessment.currentHumidity_" percent, forecast max "_pAssessment.maxForecastHumidity_" percent)")
        set tSC = ##class(SC.Core.API.KPI.IssueApiImpl).closeIssueWithComment(tIssue, tComment)
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// uid of the issue raised by pTrigger for pObjectId that is not closed yet, "" if none.
/// <var>pId</var> returns its row ID.
ClassMethod FindOpenIssue(pTrigger As %String, pObjectId As %String, Output pId As %String) As %String
{
    set pId = ""
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 ID, uid FROM SC_Data.Issue WHERE triggerObjectId = ? AND impactedObjectId = ? AND status <> 'closed'", pTrigger, pObjectId)
    if (tResult.%SQLCODE >= 0) && tResult.%Next() {
        set pId = tResult.%GetData(1)
        quit tResult.%GetData(2)
    }
    quit ""
}

}
