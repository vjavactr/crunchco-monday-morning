/// Humidity history of a location: observations and the latest forecast for each hour.
/// <p>A forecast hour is overwritten at each poll, so the table always holds the freshest forecast.
/// TODO(spike): decide whether this becomes an SCO custom object (Data Model / scmodel API) so that a
/// Business KPI can use it as baseObject and raise issues natively.</p>
Class CrunchCo.Weather.Reading Extends %Persistent
{

Property LocationId As %String(MAXLEN = 64) [ Required ];

Property ObservedAt As %TimeStamp [ Required ];

Property IsForecast As %Boolean [ InitialExpression = 0, Required ];

Property RelativeHumidity As %Numeric(SCALE = 1);

/// Estimated relative humidity of the draft zones (CrunchCo.Weather.HumidityRule.ZoneHumidity)
Property ZoneHumidity As %Numeric(SCALE = 1);

Property TemperatureC As %Numeric(SCALE = 1);

Property PrecipitationProbability As %Integer;

/// Weather server and path, e.g. api.open-meteo.com or weather-mock/dry
Property Source As %String(MAXLEN = 32);

Property FetchedAt As %TimeStamp [ InitialExpression = {$zdatetime($horolog, 3)} ];

Index LocationTimeIdx On (LocationId, ObservedAt, IsForecast) [ Unique ];

/// Latest observation of a location (the one of the most recent poll) and the forecast hours of
/// the next 48 hours after it from the same source, in the format of WeatherResponse.ToDynamicArray
/// (the input of CrunchCo.Weather.HumidityRule). Readings of different sources are never mixed.
ClassMethod LatestReadings(pLocationId As %String, Output pReadings As %DynamicArray) As %Status
{
    set pReadings = []
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 ObservedAt, Source FROM CrunchCo_Weather.Reading WHERE LocationId = ? AND IsForecast = 0 ORDER BY FetchedAt DESC, ObservedAt DESC", pLocationId)
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    quit:'tResult.%Next() $$$OK
    set tLatest = tResult.%Get("ObservedAt"), tSource = tResult.%Get("Source")
    // 48 hours later
    set tH = $zdatetimeh(tLatest, 3), tUntil = $zdatetime(($piece(tH, ",") + 2)_","_$piece(tH, ",", 2), 3)
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT ObservedAt, IsForecast, RelativeHumidity, ZoneHumidity, TemperatureC, PrecipitationProbability FROM CrunchCo_Weather.Reading "_
        "WHERE LocationId = ? AND Source = ? AND ((IsForecast = 0 AND ObservedAt = ?) OR (IsForecast = 1 AND ObservedAt > ? AND ObservedAt <= ?)) ORDER BY IsForecast, ObservedAt",
        pLocationId, tSource, tLatest, tLatest, tUntil)
    if tResult.%SQLCODE < 0 quit ##class(%Exception.SQL).CreateFromSQLCODE(tResult.%SQLCODE, tResult.%Message).AsStatus()
    while tResult.%Next() {
        do pReadings.%Push({
            "observedAt": (tResult.%Get("ObservedAt")),
            "isForecast": (tResult.%Get("IsForecast")),
            "relativeHumidity": (tResult.%Get("RelativeHumidity")),
            "zoneHumidity": (tResult.%Get("ZoneHumidity")),
            "temperatureC": (tResult.%Get("TemperatureC")),
            "precipitationProbability": (tResult.%Get("PrecipitationProbability"))
        })
    }
    quit $$$OK
}

/// Inserts or updates every reading of a poll (array built by WeatherResponse.ToDynamicArray).
/// ZoneHumidity: humidity of the most exposed zone, the highest estimate among <var>pModels</var>
/// (sensor models of the zones holding humidity-sensitive lots, CrunchCo.Warehouse.ZoneRisk); for
/// the current reading <var>pNowZoneRH</var> (measured by the sensors) when given. Without models,
/// the outdoor air brought to DraftZoneTempC.
ClassMethod SaveAll(pLocationId As %String, pSource As %String, pReadings As %DynamicArray, pModels As %DynamicArray = "", pNowZoneRH As %String = "") As %Status
{
    set tSC = $$$OK
    set tZoneTemp = ##class(CrunchCo.Util.Config).Get("DraftZoneTempC", 12)
    set tUseModels = $isobject(pModels) && (pModels.%Size() > 0)
    set tIter = pReadings.%GetIterator()
    while tIter.%GetNext(, .tValue) {
        set tReading = ..LocationTimeIdxOpen(pLocationId, tValue.observedAt, tValue.isForecast)
        set:tReading="" tReading = ..%New()
        set tReading.LocationId = pLocationId
        set tReading.ObservedAt = tValue.observedAt
        set tReading.IsForecast = tValue.isForecast
        set tReading.RelativeHumidity = tValue.relativeHumidity
        if ('tValue.isForecast) && (pNowZoneRH '= "") {
            set tReading.ZoneHumidity = pNowZoneRH
        } elseif tUseModels {
            set tMax = "", tM = pModels.%GetIterator()
            while tM.%GetNext(, .tModel) {
                set tRH = ##class(CrunchCo.Weather.HumidityRule).ModelHumidity(tValue.relativeHumidity, tValue.temperatureC, tModel)
                set:((tRH '= "") && ((tMax = "") || (tRH > tMax))) tMax = tRH
            }
            set tReading.ZoneHumidity = tMax
        } else {
            set tReading.ZoneHumidity = ##class(CrunchCo.Weather.HumidityRule).ZoneHumidity(tValue.relativeHumidity, tValue.temperatureC, tZoneTemp)
        }
        set tReading.TemperatureC = tValue.temperatureC
        set tReading.PrecipitationProbability = tValue.precipitationProbability
        set tReading.Source = pSource
        set tReading.FetchedAt = $zdatetime($horolog, 3)
        set tSC = tReading.%Save()
        quit:$$$ISERR(tSC)
    }
    quit tSC
}

}
