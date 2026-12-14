/// Task 3 - polls the weather for the warehouse every CallInterval seconds (3600 in production).
Class CrunchCo.Interop.WeatherPollService Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

Property TargetConfigName As Ens.DataType.ConfigName [ InitialExpression = "CrunchCo Humidity Alert Process" ];

/// SCO location to watch (SC_Data.Location)
Property LocationId As %String(MAXLEN = 64) [ InitialExpression = "LOC-WARE-001" ];

Parameter SETTINGS = "TargetConfigName:Basic:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId},LocationId:Basic";

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
    set tRequest = ##class(CrunchCo.Interop.Msg.PollRequest).%New()
    set tRequest.LocationId = ..LocationId
    do ..Coordinates(..LocationId, .tLatitude, .tLongitude)
    set tRequest.Latitude = tLatitude
    set tRequest.Longitude = tLongitude
    quit ..SendRequestAsync(..TargetConfigName, tRequest)
}

/// Latitude and longitude of an SCO location; the configuration is the fallback when they are empty.
ClassMethod Coordinates(pLocationId As %String, Output pLatitude As %String, Output pLongitude As %String)
{
    set (pLatitude, pLongitude) = ""
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT latitude, longitude FROM SC_Data.Location WHERE uid = ?", pLocationId)
    if (tResult.%SQLCODE >= 0) && tResult.%Next() {
        set pLatitude = $zstrip(tResult.%Get("latitude"), "<>W")
        set pLongitude = $zstrip(tResult.%Get("longitude"), "<>W")
    }
    set:pLatitude="" pLatitude = ##class(CrunchCo.Util.Config).Get("WarehouseLatitude")
    set:pLongitude="" pLongitude = ##class(CrunchCo.Util.Config).Get("WarehouseLongitude")
}

}
