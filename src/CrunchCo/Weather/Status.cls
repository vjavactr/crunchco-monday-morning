/// Humidity status of a location, built from the stored readings and the warehouse zones: what Sam
/// needs to act on.
Class CrunchCo.Weather.Status [ Abstract ]
{

/// { location, level, assessment, zone, zones, openIssues, exposedLots, recommendedActions }
/// <ul>
/// <li>level and assessment: those of the most exposed zone holding humidity-sensitive lots (the
/// warehouse itself when it has no zones); level is NO_DATA before the first poll;</li>
/// <li>zones: every zone, most at risk first (CrunchCo.Warehouse.ZoneRisk), with its hourly series;</li>
/// <li>exposedLots: the humidity-sensitive lots of the zones at WATCH or HIGH, most exposed zone first,
/// soonest expiry first within a zone;</li>
/// <li>openIssues: [ { location, uid } ] humidity issues not closed yet.</li>
/// </ul>
ClassMethod Get(pLocationId As %String, Output pResult As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        set tSC = ##class(CrunchCo.Weather.Reading).LatestReadings(pLocationId, .tReadings)
        quit:$$$ISERR(tSC)
        set pResult = { "location": (pLocationId) }
        if tReadings.%Size() = 0 {
            do pResult.%Set("level", "NO_DATA")
            quit
        }
        set tSC = ##class(CrunchCo.Warehouse.ZoneRisk).AssessAll(pLocationId, tReadings, .tZones, .tWorst)
        quit:$$$ISERR(tSC)

        if tZones.%Size() = 0 {
            set tAssessment = ##class(CrunchCo.Weather.HumidityRule).Assess(tReadings)
            set tSC = ##class(CrunchCo.Inventory.Exposure).HumiditySensitiveLots(pLocationId, .tLots)
            quit:$$$ISERR(tSC)
            set:tAssessment.level="OK" tLots = []
            do pResult.%Set("zone", "", "null")
        } else {
            set tAssessment = $select($isobject(tWorst): tWorst.assessment, 1: tZones.%Get(0).assessment)
            // Lots of the zones that are not OK: most exposed zone first, soonest expiry first within a zone
            set tLots = []
            set tIter = tZones.%GetIterator()
            while tIter.%GetNext(, .tZone) {
                continue:tZone.assessment.level="OK"
                set tSC = ##class(CrunchCo.Inventory.Exposure).HumiditySensitiveLots(pLocationId, .tZoneLots, $listbuild(tZone.zoneId))
                quit:$$$ISERR(tSC)
                set tL = tZoneLots.%GetIterator()
                while tL.%GetNext(, .tLot) { do tLots.%Push(tLot) }
            }
            quit:$$$ISERR(tSC)
            do pResult.%Set("zone", $select($isobject(tWorst): { "zoneId": (tWorst.zoneId), "name": (tWorst.name) }, 1: ""))
            do:'$isobject(tWorst) pResult.%Set("zone", "", "null")
        }
        do pResult.%Set("level", tAssessment.level)
        do pResult.%Set("assessment", tAssessment)
        do pResult.%Set("zones", tZones)
        do pResult.%Set("safestZone", ..SafestZone(tZones))
        do pResult.%Set("openIssues", ..OpenIssues(pLocationId, tZones))
        do pResult.%Set("exposedLots", tLots)
        do pResult.%Set("recommendedActions", ..Actions(tAssessment.level, pResult))
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// The zone with the lowest humidity peak that is not exposed to drafts and is not the cool room
/// (where to move the exposed lots), "" if none.
ClassMethod SafestZone(pZones As %DynamicArray) As %String
{
    set tBest = "", tIter = pZones.%GetIterator()
    while tIter.%GetNext(, .tZone) {
        continue:tZone.draftExposed
        continue:(tZone.zoneId [ "COOL")
        set:((tBest = "") || (tZone.assessment.maxForecastHumidity < tBest.assessment.maxForecastHumidity)) tBest = tZone
    }
    quit $select(tBest = "": "", 1: tBest.name)
}

/// Humidity issues still open for the warehouse and its zones: [ { location, uid } ]
ClassMethod OpenIssues(pLocationId As %String, pZones As %DynamicArray) As %DynamicArray
{
    set tOut = [], tIds = $listbuild(pLocationId)
    set tIter = pZones.%GetIterator()
    while tIter.%GetNext(, .tZone) { set tIds = tIds_$listbuild(tZone.zoneId) }
    for i = 1:1:$listlength(tIds) {
        set tUid = ##class(CrunchCo.Issue.IssueService).FindOpenIssue(##class(CrunchCo.Issue.IssueService).#HUMIDITYTRIGGER, $listget(tIds, i))
        do:tUid'="" tOut.%Push({ "location": ($listget(tIds, i)), "uid": (tUid) })
    }
    quit tOut
}

ClassMethod Actions(pLevel As %String, pStatus As %DynamicObject) As %DynamicArray
{
    set tZone = $select($isobject(pStatus.zone): pStatus.zone.name, 1: "the draft zones")
    set tSafe = pStatus.safestZone
    if pLevel = "HIGH" {
        quit [
            ("Move the exposed cookie and candy lots out of "_tZone_$select(tSafe = "": "", 1: " to "_tSafe)_" today"),
            "Pack the exposed lots first (FEFO API) so they leave before the damp air arrives",
            "Keep dock doors closed and check carton seals during the humid hours"
        ]
    }
    if pLevel = "WATCH" {
        quit [ ("Damp air possible in "_tZone_": check the forecast again at the next poll and keep dock doors closed") ]
    }
    quit []
}

}
