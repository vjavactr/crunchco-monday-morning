/// Pure humidity risk rule (no database access, unit tested).
/// <p>What spoils cookies is the humidity of the air in the draft zones of the warehouse (dock
/// doors), not the outdoor humidity itself. Outdoor air that comes in keeps its water vapor and
/// takes the zone temperature, so the zone humidity is estimated as
/// RH zone = RH outdoor x es(T outdoor) / es(T zone), with es the saturation vapor pressure
/// (Magnus formula), capped at 100. Cold damp winter air becomes dry once warmed up; a mild wet
/// storm does not.</p>
/// <ul>
/// <li><b>HIGH</b>: zone humidity now at or above HumidityHighPct, or at least HumidityHighHours
/// forecast hours at or above HumidityHighPct.</li>
/// <li><b>WATCH</b>: zone humidity now at or above HumidityWatchPct, or any forecast hour at or above HumidityHighPct.</li>
/// <li><b>OK</b>: otherwise.</li>
/// </ul>
Class CrunchCo.Weather.HumidityRule [ Abstract ]
{

/// Saturation vapor pressure in hPa at pTempC (Magnus formula over water)
ClassMethod SaturationPressure(pTempC As %Numeric) As %Numeric
{
    quit 6.112 * $zexp(17.62 * pTempC / (243.12 + pTempC))
}

/// Estimated relative humidity (percent, one decimal) of outdoor air brought to pZoneTempC.
/// Without an outdoor temperature the outdoor humidity is returned (no correction).
ClassMethod ZoneHumidity(pOutdoorRH As %String, pOutdoorTempC As %String, pZoneTempC As %Numeric) As %String
{
    quit:pOutdoorRH="" ""
    quit:pOutdoorTempC="" +pOutdoorRH
    set tRH = pOutdoorRH * ..SaturationPressure(pOutdoorTempC) / ..SaturationPressure(pZoneTempC)
    quit $normalize($select(tRH > 100: 100, 1: tRH), 1)
}

/// Estimated relative humidity (percent, one decimal) of a zone from its sensor model
/// (CrunchCo.Warehouse.Zone.Model: vapor zone = vaporIntercept + vaporSlope x vapor outdoor,
/// temperature zone = tempIntercept + tempSlope x temperature outdoor), between 0 and 100.
ClassMethod ModelHumidity(pOutdoorRH As %String, pOutdoorTempC As %String, pModel As %DynamicObject) As %String
{
    quit:((pOutdoorRH = "") || (pOutdoorTempC = "")) ""
    set tVapor = pModel.vaporIntercept + (pModel.vaporSlope * pOutdoorRH / 100 * ..SaturationPressure(pOutdoorTempC))
    set tTemp = pModel.tempIntercept + (pModel.tempSlope * pOutdoorTempC)
    set tRH = 100 * tVapor / ..SaturationPressure(tTemp)
    quit $normalize($select(tRH > 100: 100, tRH < 0: 0, 1: tRH), 1)
}

/// Thresholds and zone temperature default to the configuration; pass them explicitly in tests.
/// Readings: { observedAt, isForecast, relativeHumidity, temperatureC }.
/// <var>pModel</var>: sensor model of the zone (see ModelHumidity); without it the zone is assumed
/// to take the outdoor vapor at <var>pZoneTempC</var>. <var>pCurrentZoneRH</var>: humidity measured
/// now by the zone sensor, used instead of the estimate for the current reading.
/// The result also gives "series": the zone humidity of every reading, in order.
ClassMethod Assess(pReadings As %DynamicArray, pHighPct As %String = "", pWatchPct As %String = "", pHighHours As %String = "", pZoneTempC As %String = "", pModel As %DynamicObject = "", pCurrentZoneRH As %String = "") As %DynamicObject
{
    set:pHighPct="" pHighPct = ##class(CrunchCo.Util.Config).Get("HumidityHighPct")
    set:pWatchPct="" pWatchPct = ##class(CrunchCo.Util.Config).Get("HumidityWatchPct")
    set:pHighHours="" pHighHours = ##class(CrunchCo.Util.Config).Get("HumidityHighHours")
    set:pZoneTempC="" pZoneTempC = ##class(CrunchCo.Util.Config).Get("DraftZoneTempC")

    set (tCurrent, tCurrentOut, tCurrentAt, tMaxForecast, tMaxForecastAt, tFirstHighAt) = ""
    set tHoursHigh = 0, tSeries = []
    set tIter = pReadings.%GetIterator()
    while tIter.%GetNext(, .tReading) {
        if $isobject(pModel) {
            set tRH = ..ModelHumidity(tReading.relativeHumidity, tReading.temperatureC, pModel)
        } else {
            set tRH = ..ZoneHumidity(tReading.relativeHumidity, tReading.temperatureC, pZoneTempC)
        }
        set:(('tReading.isForecast) && (pCurrentZoneRH '= "")) tRH = +pCurrentZoneRH
        do tSeries.%Push(tRH, $select(tRH = "": "null", 1: "number"))
        continue:tRH=""
        if 'tReading.isForecast {
            set tCurrent = tRH, tCurrentOut = tReading.relativeHumidity, tCurrentAt = tReading.observedAt
            continue
        }
        if (tMaxForecast = "") || (tRH > tMaxForecast) set tMaxForecast = tRH, tMaxForecastAt = tReading.observedAt
        if tRH >= pHighPct {
            set tHoursHigh = tHoursHigh + 1
            set:tFirstHighAt="" tFirstHighAt = tReading.observedAt
        }
    }

    set tLevel = "OK"
    if ((tCurrent '= "") && (tCurrent >= pWatchPct)) || (tHoursHigh > 0) set tLevel = "WATCH"
    if ((tCurrent '= "") && (tCurrent >= pHighPct)) || (tHoursHigh >= pHighHours) set tLevel = "HIGH"

    quit {
        "level": (tLevel),
        "currentHumidity": (tCurrent),
        "currentOutdoorHumidity": (tCurrentOut),
        "currentAt": (tCurrentAt),
        "maxForecastHumidity": (tMaxForecast),
        "maxForecastAt": (tMaxForecastAt),
        "forecastHoursAboveHigh": (tHoursHigh),
        "firstHighHourAt": (tFirstHighAt),
        "thresholds": { "highPct": (+pHighPct), "watchPct": (+pWatchPct), "highHours": (+pHighHours), "zoneTempC": (+pZoneTempC) },
        "estimate": ($select($isobject(pModel): "sensor model", 1: "outdoor air at the zone temperature")),
        "series": (tSeries)
    }
}

}
