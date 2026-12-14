/// One weather value: the current observation (IsForecast = 0) or one forecast hour.
Class CrunchCo.Interop.Msg.HourlyReading Extends (%SerialObject, %XML.Adaptor)
{

/// Local time of the warehouse, YYYY-MM-DD HH:MM:SS
Property ObservedAt As %TimeStamp;

Property IsForecast As %Boolean;

/// Relative humidity at 2 m, percent
Property RelativeHumidity As %Numeric(SCALE = 1);

Property TemperatureC As %Numeric(SCALE = 1);

/// Percent, forecast hours only
Property PrecipitationProbability As %Integer;

}
