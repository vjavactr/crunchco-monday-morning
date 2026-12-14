/// Humidity risk of every zone of a warehouse, from the outdoor weather readings (current and
/// forecast): the zone sensor gives the humidity now (when its last reading is less than 2 hours
/// from the current weather observation), the zone model learnt from the sensors gives the forecast.
Class CrunchCo.Warehouse.ZoneRisk [ Abstract ]
{

/// Hours between the zone sensor reading and the weather observation for the sensor to count as "now"
Parameter SENSORFRESHHOURS = 2;

/// <var>pZones</var>: [ { zoneId, name, draftExposed, sensor, model, assessment, sensitiveLots, sensitiveUnits } ],
/// most at risk first. <var>pWorst</var>: the first zone holding humidity-sensitive lots ("" when
/// the warehouse has no zones). Readings: as for CrunchCo.Weather.HumidityRule.Assess.
ClassMethod AssessAll(pLocationId As %String, pReadings As %DynamicArray, Output pZones As %DynamicArray, Output pWorst As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        set pZones = [], pWorst = ""
        set tNowSec = ..CurrentObservation(pReadings)
        set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM CrunchCo_Warehouse.Zone WHERE ParentLocation = ? ORDER BY ZoneId", pLocationId)
        while tResult.%Next() {
            set tZone = ##class(CrunchCo.Warehouse.Zone).%OpenId(tResult.%Get("ID"))
            continue:'$isobject(tZone)
            set tModel = tZone.Model()
            set tSensor = ##class(CrunchCo.Warehouse.SensorReading).Latest(tZone.ZoneId)
            set tSensorRH = ""
            if $isobject(tSensor) && (tNowSec '= "") {
                set tAge = $zabs(##class(CrunchCo.Util.Config).ToSeconds(tSensor.observedAt) - tNowSec) / 3600
                set:tAge<=..#SENSORFRESHHOURS tSensorRH = tSensor.relativeHumidity
            }
            set tAssessment = ##class(CrunchCo.Weather.HumidityRule).Assess(pReadings, , , , , tModel, tSensorRH)
            set tSC = ##class(CrunchCo.Inventory.Exposure).HumiditySensitiveLots(pLocationId, .tLots, $listbuild(tZone.ZoneId))
            quit:$$$ISERR(tSC)
            set tUnits = 0, tIter = tLots.%GetIterator()
            while tIter.%GetNext(, .tLot) { set tUnits = tUnits + tLot.availableQuantity }
            set tEntry = {
                "zoneId": (tZone.ZoneId), "name": (tZone.Name), "draftExposed": (tZone.DraftExposed),
                "sensor": (tSensor), "sensorUsedForNow": (tSensorRH '= ""), "model": (tModel), "assessment": (tAssessment),
                "sensitiveLots": (tLots.%Size()), "sensitiveUnits": (tUnits)
            }
            do tEntry.%Set("draftExposed", tZone.DraftExposed, "boolean"), tEntry.%Set("sensorUsedForNow", (tSensorRH '= ""), "boolean")
            set:'$isobject(tSensor) tEntry.sensor = ""
            set:'$isobject(tModel) tEntry.model = ""
            // Most at risk first: level, then forecast peak
            set tRank = $case(tAssessment.level, "HIGH": 1, "WATCH": 2, : 3)
            set tSort(tRank, -tAssessment.maxForecastHumidity, tZone.ZoneId) = tEntry
        }
        quit:$$$ISERR(tSC)
        set tRank = ""
        for {
            set tRank = $order(tSort(tRank))
            quit:tRank=""
            set tPeak = ""
            for {
                set tPeak = $order(tSort(tRank, tPeak))
                quit:tPeak=""
                set tId = ""
                for {
                    set tId = $order(tSort(tRank, tPeak, tId), 1, tEntry)
                    quit:tId=""
                    do pZones.%Push(tEntry)
                    set:((pWorst = "") && (tEntry.sensitiveLots > 0)) pWorst = tEntry
                }
            }
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Zone models of the zones that hold humidity-sensitive lots (for the stored "most exposed zone"
/// humidity of each reading).
ClassMethod SensitiveModels(pZones As %DynamicArray) As %DynamicArray
{
    set tOut = [], tIter = pZones.%GetIterator()
    while tIter.%GetNext(, .tZone) {
        do:((tZone.sensitiveLots > 0) && $isobject(tZone.model)) tOut.%Push(tZone.model)
    }
    quit tOut
}

/// Seconds of the current weather observation, "" if none.
ClassMethod CurrentObservation(pReadings As %DynamicArray) As %String
{
    set tIter = pReadings.%GetIterator()
    while tIter.%GetNext(, .tReading) {
        if 'tReading.isForecast quit
    }
    quit:'$isobject($get(tReading)) ""
    quit:tReading.isForecast ""
    quit ##class(CrunchCo.Util.Config).ToSeconds(tReading.observedAt)
}

}
