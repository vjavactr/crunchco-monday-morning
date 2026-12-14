/// Hourly reading of a warehouse sensor (our dataset, dataset-crunchco/sensorReadings.csv).
/// ZoneId is the SCO location uid of the zone, or OUTDOOR for the weather station on the roof.
Class CrunchCo.Warehouse.SensorReading Extends %Persistent
{

Property SensorId As %String(MAXLEN = 64) [ Required ];

Property ZoneId As %String(MAXLEN = 64) [ Required ];

Property ObservedAt As %TimeStamp [ Required ];

Property TemperatureC As %Numeric(SCALE = 1);

Property RelativeHumidity As %Numeric(SCALE = 1);

Index SensorTimeIdx On (SensorId, ObservedAt) [ Unique ];

Index ZoneTimeIdx On (ZoneId, ObservedAt);

/// Latest reading of a zone: { observedAt, temperatureC, relativeHumidity }, "" when there is none.
ClassMethod Latest(pZoneId As %String) As %DynamicObject
{
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 ObservedAt, TemperatureC, RelativeHumidity FROM CrunchCo_Warehouse.SensorReading WHERE ZoneId = ? ORDER BY ObservedAt DESC", pZoneId)
    quit:'tResult.%Next() ""
    quit { "observedAt": (tResult.%Get("ObservedAt")), "temperatureC": (+tResult.%Get("TemperatureC")), "relativeHumidity": (+tResult.%Get("RelativeHumidity")) }
}

}
