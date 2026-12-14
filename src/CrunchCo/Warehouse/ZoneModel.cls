/// Learns from the sensor history how the air of each warehouse zone follows the outdoor air
/// (Embedded Python), so the humidity of every zone can be forecast from the weather forecast.
/// <p>For each zone, the hourly readings are paired with the weather station reading of the same
/// hour and two least-squares lines are fitted (Python statistics module):</p>
/// <pre>
/// vapor zone = a + b x vapor outdoor        vapor (hPa) = RH / 100 x es(T), Magnus formula
/// temp zone  = c + d x temp outdoor
/// </pre>
/// <p>b is the share of outdoor air that reaches the zone (high near the dock doors, almost zero in
/// the air-conditioned cool room); a is the moisture the zone adds or keeps. The models are stored
/// in CrunchCo.Warehouse.Zone.</p>
Class CrunchCo.Warehouse.ZoneModel [ Abstract ]
{

/// Fits every zone that has sensor readings and stores the models.
ClassMethod FitAll(pVerbose As %Boolean = 1) As %Status
{
    set tSC = $$$OK
    try {
        set tModels = ##class(%DynamicObject).%FromJSON(..FitFromSensors())
        set tNow = $zdatetime($horolog, 3)
        set tIter = tModels.%GetIterator()
        while tIter.%GetNext(.tZoneId, .tModel) {
            set tZone = ##class(CrunchCo.Warehouse.Zone).ZoneIdIdxOpen(tZoneId)
            continue:'$isobject(tZone)
            set tZone.VaporIntercept = tModel.vaporIntercept, tZone.VaporSlope = tModel.vaporSlope, tZone.VaporR2 = tModel.vaporR2
            set tZone.TempIntercept = tModel.tempIntercept, tZone.TempSlope = tModel.tempSlope, tZone.TempR2 = tModel.tempR2
            set tZone.Samples = tModel.samples, tZone.FittedAt = tNow
            set tSC = tZone.%Save()
            quit:$$$ISERR(tSC)
            write:pVerbose !, "  ", tZone.Name, ": vapor = ", tModel.vaporIntercept, " + ", tModel.vaporSlope, " x outdoor (R2 ", tModel.vaporR2, "), temp = ", tModel.tempIntercept, " + ", tModel.tempSlope, " x outdoor, ", tModel.samples, " hours"
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Embedded Python: reads the sensor history with iris.sql, pairs each zone reading with the outdoor
/// reading of the same hour, then fits the models (FitPairs). Returns { zoneId: model } as JSON.
ClassMethod FitFromSensors() As %String [ Language = python ]
{
    import iris
    import json

    outdoor = {}
    zones = {}
    rows = iris.sql.exec("SELECT ZoneId, ObservedAt, TemperatureC, RelativeHumidity FROM CrunchCo_Warehouse.SensorReading")
    for zone, observed, temp, rh in rows:
        if temp is None or rh is None:
            continue
        if zone == "OUTDOOR":
            outdoor[observed] = (float(temp), float(rh))
        else:
            zones.setdefault(zone, []).append((observed, float(temp), float(rh)))
    pairs = {
        zone: [[outdoor[at][0], outdoor[at][1], temp, rh] for at, temp, rh in readings if at in outdoor]
        for zone, readings in zones.items()
    }
    return iris.cls("CrunchCo.Warehouse.ZoneModel").FitPairs(json.dumps(pairs))
}

/// Embedded Python, no database access (unit tested).
/// pPairsJSON: { zoneId: [ [outdoorTemp, outdoorRH, zoneTemp, zoneRH], ... ] }
/// Returns { zoneId: { vaporIntercept, vaporSlope, vaporR2, tempIntercept, tempSlope, tempR2, samples } }
/// as JSON. Zones with fewer than 24 pairs are left out.
ClassMethod FitPairs(pPairsJSON As %String) As %String [ Language = python ]
{
    import json
    import math
    import statistics

    def vapor(temp, rh):
        # Water vapor pressure in hPa: RH x saturation pressure (Magnus formula over water)
        return rh / 100.0 * 6.112 * math.exp(17.62 * temp / (243.12 + temp))

    def r2(x, y):
        try:
            return statistics.correlation(x, y) ** 2
        except statistics.StatisticsError:
            # A constant series (e.g. a perfectly regulated room) has nothing to explain
            return 0.0

    models = {}
    for zone, rows in json.loads(pPairsJSON).items():
        if len(rows) < 24:
            continue
        vapor_out = [vapor(r[0], r[1]) for r in rows]
        vapor_zone = [vapor(r[2], r[3]) for r in rows]
        temp_out = [r[0] for r in rows]
        temp_zone = [r[2] for r in rows]
        v = statistics.linear_regression(vapor_out, vapor_zone)
        t = statistics.linear_regression(temp_out, temp_zone)
        models[zone] = {
            "vaporIntercept": round(v.intercept, 3), "vaporSlope": round(v.slope, 4), "vaporR2": round(r2(vapor_out, vapor_zone), 3),
            "tempIntercept": round(t.intercept, 2), "tempSlope": round(t.slope, 4), "tempR2": round(r2(temp_out, temp_zone), 3),
            "samples": len(rows),
        }
    return json.dumps(models)
}

}
