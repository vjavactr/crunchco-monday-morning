/// Task 3 - warehouse humidity. One fact = one weather reading (CrunchCo.Weather.Reading):
/// observations and the latest forecast for each hour.
/// <p>Rebuilt by CrunchCo.Interop.HumidityAlertProcess after each poll: <i>latestObservation</i> and
/// <i>forecastWindow</i> are relative to the latest observation, so they move at every poll.
/// The humidity bands are on the estimated draft zone humidity and match HumidityWatchPct and
/// HumidityHighPct in CrunchCo.Util.Config (60 / 65).</p>
Class CrunchCo.BI.HumidityCube Extends %DeepSee.CubeDefinition [ DependsOn = (CrunchCo.BI.CubeUtil, CrunchCo.Weather.Reading) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee"
      name="CrunchCoHumidity" displayName="CrunchCo Warehouse Humidity"
      sourceClass="CrunchCo.Weather.Reading" countMeasureName="%COUNT" defaultListing="Readings">

  <dimension name="location" displayName="Location" type="data">
    <hierarchy name="H1">
      <level name="id" displayName="Location" sourceProperty="LocationId"/>
    </hierarchy>
  </dimension>

  <dimension name="humidityBand" displayName="Humidity band" type="data">
    <hierarchy name="H1">
      <level name="band" displayName="Band" sourceProperty="ZoneHumidity"
             rangeExpression="(,60):Normal;[60,65):Damp;[65,):Humid;" nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>

  <dimension name="latestObservation" displayName="Latest observation" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="Latest observation"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).IsLatestObservation(%source.LocationId,%source.ObservedAt,%source.IsForecast,%source.Source)"/>
    </hierarchy>
  </dimension>

  <dimension name="forecastWindow" displayName="Forecast window" type="data">
    <hierarchy name="H1">
      <level name="window" displayName="Window"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).ForecastWindow(%source.LocationId,%source.ObservedAt,%source.IsForecast,%source.Source)"/>
    </hierarchy>
  </dimension>

  <dimension name="observedAt" displayName="Time" sourceProperty="ObservedAt" type="time">
    <hierarchy name="H1">
      <level name="Year" timeFunction="Year"/>
      <level name="Month" timeFunction="MonthYear"/>
      <level name="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>

  <measure name="avgZoneHumidity" displayName="Average draft zone humidity" sourceProperty="ZoneHumidity" aggregate="AVG" type="number"/>
  <measure name="maxZoneHumidity" displayName="Maximum draft zone humidity" sourceProperty="ZoneHumidity" aggregate="MAX" type="number"/>
  <measure name="avgHumidity" displayName="Average outdoor relative humidity" sourceProperty="RelativeHumidity" aggregate="AVG" type="number"/>
  <measure name="maxHumidity" displayName="Maximum relative humidity" sourceProperty="RelativeHumidity" aggregate="MAX" type="number"/>
  <measure name="avgTemperature" displayName="Average temperature" sourceProperty="TemperatureC" aggregate="AVG" type="number"/>

  <listing name="Readings" fieldList="LocationId,ObservedAt,IsForecast,RelativeHumidity,ZoneHumidity,TemperatureC,PrecipitationProbability,Source"/>
</cube>
}

}
