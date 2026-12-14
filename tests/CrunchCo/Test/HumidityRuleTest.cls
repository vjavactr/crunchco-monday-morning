/// Humidity rule tests. The first ones put the draft zone at the outdoor temperature (12 C), so the
/// zone humidity equals the outdoor humidity; thresholds 85 / 75 percent, 6 hours.
Class CrunchCo.Test.HumidityRuleTest Extends %UnitTest.TestCase
{

/// pCurrent: current outdoor humidity; pForecast: comma-separated hourly forecast values; pTemp: outdoor temperature
Method Readings(pCurrent As %String, pForecast As %String, pTemp As %Numeric = 12) As %DynamicArray
{
    set tOut = [ { "observedAt": "2026-12-11 07:00:00", "isForecast": 0, "relativeHumidity": (pCurrent), "temperatureC": (pTemp) } ]
    for i = 1:1:$length(pForecast, ",") {
        do tOut.%Push({ "observedAt": ("2026-12-11 "_$translate($justify(7 + i, 2), " ", "0")_":00:00"), "isForecast": 1, "relativeHumidity": (+$piece(pForecast, ",", i)), "temperatureC": (pTemp) })
    }
    quit tOut
}

Method Assess(pCurrent As %String, pForecast As %String) As %DynamicObject
{
    quit ##class(CrunchCo.Weather.HumidityRule).Assess(..Readings(pCurrent, pForecast), 85, 75, 6, 12)
}

Method TestDryWeatherIsOK()
{
    do $$$AssertEquals(..Assess(60, "62,65,70,68").level, "OK")
}

Method TestDampCurrentAirIsWatch()
{
    do $$$AssertEquals(..Assess(78, "70,72,74").level, "WATCH")
}

Method TestShortHumidSpikeIsWatch()
{
    set tResult = ..Assess(70, "80,86,87,80")
    do $$$AssertEquals(tResult.level, "WATCH")
    do $$$AssertEquals(tResult.forecastHoursAboveHigh, 2)
}

Method TestLongHumidSpellIsHigh()
{
    set tResult = ..Assess(72, "80,86,88,90,92,91,87,80")
    do $$$AssertEquals(tResult.level, "HIGH")
    do $$$AssertEquals(tResult.forecastHoursAboveHigh, 6)
    do $$$AssertEquals(tResult.maxForecastHumidity, 92)
    do $$$AssertEquals(tResult.firstHighHourAt, "2026-12-11 09:00:00")
}

Method TestHumidAirNowIsHigh()
{
    do $$$AssertEquals(..Assess(90, "80,78").level, "HIGH")
}

Method TestZoneHumidityConversion()
{
    set tRule = "CrunchCo.Weather.HumidityRule"
    // 90 percent at 0 C warmed to 12 C: about 39 percent
    do $$$AssertTrue($zabs($classmethod(tRule, "ZoneHumidity", 90, 0, 12) - 39.3) <= 0.2, "cold damp air becomes dry")
    // 95 percent at 10 C brought to 12 C: about 83 percent
    do $$$AssertTrue($zabs($classmethod(tRule, "ZoneHumidity", 95, 10, 12) - 83.2) <= 0.2, "mild wet air stays damp")
    do $$$AssertEquals($classmethod(tRule, "ZoneHumidity", 95, 18, 12), 100, "warmer air than the zone: capped at 100")
    do $$$AssertEquals($classmethod(tRule, "ZoneHumidity", 70, "", 12), 70, "no temperature: no correction")
    do $$$AssertEquals($classmethod(tRule, "ZoneHumidity", "", 5, 12), "")
}

Method TestColdDampNightIsOKInTheDraftZone()
{
    // 92 percent outside at 1 C all night: about 44 percent in a 12 C zone
    set tResult = ##class(CrunchCo.Weather.HumidityRule).Assess(..Readings(92, "92,93,94,93,92,92,91,90", 1), 65, 60, 6, 12)
    do $$$AssertEquals(tResult.level, "OK")
    do $$$AssertEquals(tResult.currentOutdoorHumidity, 92)
    do $$$AssertTrue(tResult.currentHumidity < 50)
}

Method TestMildWetStormIsHighInTheDraftZone()
{
    set tResult = ##class(CrunchCo.Weather.HumidityRule).Assess(..Readings(90, "93,94,95,95,96,95,94,93", 10), 65, 60, 6, 12)
    do $$$AssertEquals(tResult.level, "HIGH")
    do $$$AssertEquals(tResult.forecastHoursAboveHigh, 8)
}

Method TestNeutralModelEqualsTheOutdoorAirEstimate()
{
    set tRule = "CrunchCo.Weather.HumidityRule"
    set tNeutral = { "vaporIntercept": 0, "vaporSlope": 1, "tempIntercept": 12, "tempSlope": 0 }
    do $$$AssertEquals($classmethod(tRule, "ModelHumidity", 95, 10, tNeutral), $classmethod(tRule, "ZoneHumidity", 95, 10, 12))
    do $$$AssertEquals($classmethod(tRule, "ModelHumidity", 90, 0, tNeutral), $classmethod(tRule, "ZoneHumidity", 90, 0, 12))
}

Method TestDockModelInAMildWetStorm()
{
    // Model learnt for the dock doors: 95 percent outside at 10 C gives about 75 percent at the docks
    set tDock = { "vaporIntercept": 0.36, "vaporSlope": 0.8545, "tempIntercept": 7.22, "tempSlope": 0.4489 }
    set tRH = ##class(CrunchCo.Weather.HumidityRule).ModelHumidity(95, 10, tDock)
    do $$$AssertTrue($zabs(tRH - 75.0) <= 0.3, "dock humidity "_tRH)
}

Method TestSensorGivesTheHumidityNow()
{
    set tDock = { "vaporIntercept": 0.36, "vaporSlope": 0.8545, "tempIntercept": 7.22, "tempSlope": 0.4489 }
    set tResult = ##class(CrunchCo.Weather.HumidityRule).Assess(..Readings(80, "95,95,95", 10), 65, 60, 6, 12, tDock, 51.5)
    do $$$AssertEquals(tResult.currentHumidity, 51.5, "the sensor value, not the estimate")
    do $$$AssertEquals(tResult.series.%Get(0), 51.5)
    do $$$AssertEquals(tResult.series.%Size(), 4)
    do $$$AssertEquals(tResult.forecastHoursAboveHigh, 3)
    do $$$AssertEquals(tResult.estimate, "sensor model")
}

}
