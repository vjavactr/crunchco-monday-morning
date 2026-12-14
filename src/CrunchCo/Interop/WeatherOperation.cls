/// Task 3 - weather source, always an external HTTP service in the Open-Meteo forecast format:
/// current relative humidity and temperature plus the next ForecastHours hours.
/// <ul>
/// <li>live: HTTPServer = api.open-meteo.com, HTTPPort = 443, SSLConfig = CrunchCoSSL</li>
/// <li>demo: HTTPServer = weather-mock, HTTPPort = 80, no SSLConfig (the weather-mock container of
/// docker-compose.yml); BasePath "" for the storm scenario, "/dry" for dry weather</li>
/// </ul>
/// <p>CrunchCo.Setup.Installer.SetWeatherSource switches between them. The readings are stored with
/// the server and path as their source, so live and demo readings are never mixed.</p>
Class CrunchCo.Interop.WeatherOperation Extends Ens.BusinessOperation
{

Parameter ADAPTER = "EnsLib.HTTP.OutboundAdapter";

Property Adapter As EnsLib.HTTP.OutboundAdapter;

Parameter INVOCATION = "Queue";

/// Path prefix in front of /v1/forecast (the weather mock serves its scenarios under prefixes)
Property BasePath As %String(MAXLEN = 100);

Property ForecastHours As %Integer [ InitialExpression = 48 ];

Parameter SETTINGS = "BasePath:Basic,ForecastHours:Basic";

XData MessageMap
{
<MapItems>
  <MapItem MessageType="CrunchCo.Interop.Msg.PollRequest">
    <Method>GetHumidity</Method>
  </MapItem>
</MapItems>
}

Method GetHumidity(pRequest As CrunchCo.Interop.Msg.PollRequest, Output pResponse As CrunchCo.Interop.Msg.WeatherResponse) As %Status
{
    set tSC = $$$OK
    try {
        set tURL = ..BasePath_"/v1/forecast?latitude="_pRequest.Latitude_"&longitude="_pRequest.Longitude_
                   "&current=relative_humidity_2m,temperature_2m"_
                   "&hourly=relative_humidity_2m,temperature_2m,precipitation_probability"_
                   "&forecast_hours="_..ForecastHours_"&timezone=auto"
        set tSC = ..Adapter.GetURL(tURL, .tHttpResponse)
        quit:$$$ISERR(tSC)
        if tHttpResponse.StatusCode '= 200 {
            set tSC = $$$ERROR($$$GeneralError, ..Adapter.HTTPServer_" returned HTTP "_tHttpResponse.StatusCode)
            quit
        }
        set tJSON = ##class(%DynamicObject).%FromJSON(tHttpResponse.Data)

        set pResponse = ##class(CrunchCo.Interop.Msg.WeatherResponse).%New()
        set pResponse.Source = ..Adapter.HTTPServer_..BasePath
        set tCurrent = tJSON.current
        do pResponse.AddReading(..ToTimeStamp(tCurrent.time), 0, tCurrent.%Get("relative_humidity_2m"), tCurrent.%Get("temperature_2m"))

        set tHourly = tJSON.hourly
        set tTimes = tHourly.time
        set tHumidity = tHourly.%Get("relative_humidity_2m")
        set tTemperature = tHourly.%Get("temperature_2m")
        set tPrecipitation = tHourly.%Get("precipitation_probability")
        for i = 0:1:tTimes.%Size() - 1 {
            do pResponse.AddReading(..ToTimeStamp(tTimes.%Get(i)), 1, tHumidity.%Get(i), tTemperature.%Get(i), tPrecipitation.%Get(i))
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Open-Meteo ISO time (2026-12-11T07:00) to YYYY-MM-DD HH:MM:SS
ClassMethod ToTimeStamp(pIso As %String) As %String
{
    set tValue = $translate(pIso, "T", " ")
    quit $select($length(tValue) = 16: tValue_":00", 1: tValue)
}

}
