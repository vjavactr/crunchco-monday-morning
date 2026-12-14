/// Current observation plus hourly forecast returned by CrunchCo.Interop.WeatherOperation.
Class CrunchCo.Interop.Msg.WeatherResponse Extends Ens.Response
{

/// Weather server and path, e.g. api.open-meteo.com or weather-mock/dry
Property Source As %String(MAXLEN = 32);

Property Readings As list Of CrunchCo.Interop.Msg.HourlyReading;

Method AddReading(pObservedAt As %String, pIsForecast As %Boolean, pHumidity As %String, pTemperature As %String = "", pPrecipitation As %String = "")
{
    set tReading = ##class(CrunchCo.Interop.Msg.HourlyReading).%New()
    set tReading.ObservedAt = pObservedAt
    set tReading.IsForecast = pIsForecast
    set tReading.RelativeHumidity = pHumidity
    set tReading.TemperatureC = pTemperature
    set tReading.PrecipitationProbability = pPrecipitation
    do ..Readings.Insert(tReading)
}

/// Readings as a %DynamicArray, the input of CrunchCo.Weather.HumidityRule.
Method ToDynamicArray() As %DynamicArray
{
    set tOut = []
    for i = 1:1:..Readings.Count() {
        set tReading = ..Readings.GetAt(i)
        do tOut.%Push({
            "observedAt": (tReading.ObservedAt),
            "isForecast": (tReading.IsForecast),
            "relativeHumidity": (tReading.RelativeHumidity),
            "temperatureC": (tReading.TemperatureC),
            "precipitationProbability": (tReading.PrecipitationProbability)
        })
    }
    quit tOut
}

}
