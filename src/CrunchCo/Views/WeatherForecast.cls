/// Task 3 for BI tools: weather readings of the warehouse (CrunchCo.Weather.Reading) with the
/// estimated humidity of the most exposed zone holding humidity-sensitive lots.
/// <p>Window: "Now" = latest observation (the one of the most recent poll), "Next 48 h" = forecast
/// hours of the same source in the 48 hours after it (what the humidity alert looks at),
/// "Other" = older readings. Same rules as the latestObservation and forecastWindow dimensions of
/// the CrunchCoHumidity cube.</p>
Class CrunchCo.Views.WeatherForecast [ ClassType = view, CompileAfter = CrunchCo.Views.Fn, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = WeatherForecast, ViewQuery = {
SELECT b.LocationId, b.ObservedAt, b.ObservedDate, b.Kind, b.OutdoorHumidity, b.ExposedZoneHumidity,
       b.TemperatureC, b.PrecipitationProbability, b.Source, b.FetchedAt, b.HoursAhead,
       CrunchCo_Views.HumidityBand(b.ExposedZoneHumidity) AS HumidityBand,
       CASE WHEN b.Kind = 'Observed' AND b.HoursAhead = 0 THEN 'Now'
            WHEN b.Kind = 'Forecast' AND b.Source = b.LatestSource AND b.HoursAhead > 0 AND b.HoursAhead <= 48 THEN 'Next 48 h'
            ELSE 'Other' END AS ForecastWindow
FROM (SELECT w.LocationId,
             w.ObservedAt,
             CAST(w.ObservedAt AS DATE) AS ObservedDate,
             CASE WHEN w.IsForecast = 1 THEN 'Forecast' ELSE 'Observed' END AS Kind,
             w.RelativeHumidity AS OutdoorHumidity,
             w.ZoneHumidity AS ExposedZoneHumidity,
             w.TemperatureC,
             w.PrecipitationProbability,
             w.Source,
             w.FetchedAt,
             DATEDIFF('hh', CrunchCo_Views.LatestObservedAt(w.LocationId), w.ObservedAt) AS HoursAhead,
             CrunchCo_Views.LatestSource(w.LocationId) AS LatestSource
      FROM CrunchCo_Weather.Reading w) b
} ]
{

}
