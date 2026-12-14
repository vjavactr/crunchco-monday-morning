/// Task 3 - gets the weather, assesses every warehouse zone (sensor now, sensor model for the
/// forecast, CrunchCo.Warehouse.ZoneRisk), stores the readings, refreshes the humidity cube (and so
/// the humidity KPIs), then for each zone that holds humidity-sensitive lots:
/// <ul>
/// <li><b>HIGH</b>: raises an SCO issue for the zone, or refreshes the one already open;</li>
/// <li><b>OK</b>: closes the open issue of the zone through SCO;</li>
/// <li><b>WATCH</b>: leaves the issue as it is.</li>
/// </ul>
/// A warehouse without zones is handled as one zone at DraftZoneTempC.
Class CrunchCo.Interop.HumidityAlertProcess Extends Ens.BusinessProcess [ ClassType = persistent ]
{

Property WeatherOperation As Ens.DataType.ConfigName [ InitialExpression = "CrunchCo Weather Operation" ];

Parameter SETTINGS = "WeatherOperation:Basic";

Parameter CUBE = "CrunchCoHumidity";

Method OnRequest(pRequest As CrunchCo.Interop.Msg.PollRequest, Output pResponse As Ens.Response) As %Status
{
    set tSC = $$$OK
    try {
        set tSC = ..SendRequestSync(..WeatherOperation, pRequest, .tWeather)
        quit:$$$ISERR(tSC)
        set tLocation = pRequest.LocationId
        set tReadings = tWeather.ToDynamicArray()

        set tSC = ##class(CrunchCo.Warehouse.ZoneRisk).AssessAll(tLocation, tReadings, .tZones, .tWorst)
        quit:$$$ISERR(tSC)
        set tNow = $select($isobject(tWorst): tWorst.assessment.currentHumidity, 1: "")
        set tSC = ##class(CrunchCo.Weather.Reading).SaveAll(tLocation, tWeather.Source, tReadings, ##class(CrunchCo.Warehouse.ZoneRisk).SensitiveModels(tZones), tNow)
        quit:$$$ISERR(tSC)

        // The cube is small (a few readings per hour): a full build keeps the relative dimensions right
        kill %CrunchCoLookup
        set tSC = ##class(%DeepSee.Utils).%BuildCube(..#CUBE, 0, 0)
        if $$$ISERR(tSC) {
            $$$LOGWARNING("Humidity cube build failed: "_$system.Status.GetErrorText(tSC))
            set tSC = $$$OK
        }

        if tZones.%Size() = 0 {
            set tSC = ..Alert(tLocation, tLocation, ##class(CrunchCo.Weather.HumidityRule).Assess(tReadings), "")
            quit
        }
        set tIter = tZones.%GetIterator()
        while tIter.%GetNext(, .tZone) {
            continue:tZone.sensitiveLots=0
            set tSC = ##class(CrunchCo.Inventory.Exposure).HumiditySensitiveLots(tLocation, .tLots, $listbuild(tZone.zoneId))
            quit:$$$ISERR(tSC)
            set tSC = ..Alert(tZone.zoneId, tZone.name, tZone.assessment, tLots)
            quit:$$$ISERR(tSC)
        }
        quit:$$$ISERR(tSC)
        // Issues are now kept per zone: close a warehouse-level issue left by an earlier version
        set tSC = ##class(CrunchCo.Issue.IssueService).CloseHumidityIssue(tLocation, "", .tOld, "Closed automatically: humidity is now followed zone by zone")
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// HIGH raises or refreshes the issue of the location, OK closes it.
Method Alert(pLocationId As %String, pLabel As %String, pAssessment As %DynamicObject, pLots As %DynamicArray) As %Status
{
    set tSC = $$$OK
    $$$TRACE("Humidity "_pLabel_": "_pAssessment.level_" (now "_pAssessment.currentHumidity_", peak "_pAssessment.maxForecastHumidity_", "_pAssessment.forecastHoursAboveHigh_" humid hours)")
    if pAssessment.level = "HIGH" {
        set tSC = ##class(CrunchCo.Issue.IssueService).RaiseHumidityIssue(pLocationId, pAssessment, .tUid, pLots, pLabel)
        if $$$ISOK(tSC) {
            $$$LOGINFO("Humidity HIGH in "_pLabel_": issue "_tUid_" raised or refreshed")
        }
    } elseif pAssessment.level = "OK" {
        set tSC = ##class(CrunchCo.Issue.IssueService).CloseHumidityIssue(pLocationId, pAssessment, .tUid)
        if $$$ISOK(tSC) && (tUid '= "") {
            $$$LOGINFO("Humidity back to normal in "_pLabel_": issue "_tUid_" closed")
        }
    }
    quit tSC
}

}
