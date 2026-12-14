/// Application settings for CrunchCo Monday Morning.
/// <p>Values live in the application-owned global <b>^CrunchCo.Config</b>.
/// <method>InitDefaults</method> only fills missing keys, so a value changed by hand is never overwritten.</p>
/// <p><b>AsOfDate</b> is the "today" of the whole application. The contest dataset is a snapshot
/// as of 2026-12-11, so every date rule (expired lots, late orders, late shipments) is evaluated
/// against that date. Set it to <b>TODAY</b> to use the system date instead.</p>
Class CrunchCo.Util.Config [ Abstract ]
{

Parameter DEFAULTASOFDATE = "2026-12-11";

/// Default values. Warehouse coordinates come from dataset/locations.csv (LOC-WARE-001, Harrisburg PA).
ClassMethod Defaults(Output pDefaults)
{
    kill pDefaults
    set pDefaults("AsOfDate") = ..#DEFAULTASOFDATE
    set pDefaults("WarehouseLocationId") = "LOC-WARE-001"
    set pDefaults("WarehouseLatitude") = "40.264070"
    set pDefaults("WarehouseLongitude") = "-76.795410"
    // A lot must still be good this many days after the as-of date to be shipped
    set pDefaults("MinShelfLifeDays") = 21
    // Humidity of the draft zones (dock doors), estimated from the outdoor air (CrunchCo.Weather.HumidityRule):
    // temperature of those zones, and relative humidity thresholds (percent) for dry baked goods
    set pDefaults("DraftZoneTempC") = 12
    set pDefaults("HumidityWatchPct") = 60
    set pDefaults("HumidityHighPct") = 65
    // HIGH when at least this many forecast hours are at or above HumidityHighPct
    set pDefaults("HumidityHighHours") = 6
    // Product categories (SC_Data.Product) that spoil in damp air
    set pDefaults("HumiditySensitiveCategories") = "Cookies,Candy"
}

ClassMethod InitDefaults() As %Status
{
    // 2026-12-09: humidity thresholds moved from outdoor air (75 / 85) to the estimated draft zone
    // humidity (60 / 65). Only the old defaults are replaced; values changed by hand are kept.
    if '$data(^CrunchCo.Config("DraftZoneTempC")) && ($get(^CrunchCo.Config("HumidityWatchPct")) = 75) && ($get(^CrunchCo.Config("HumidityHighPct")) = 85) {
        kill ^CrunchCo.Config("HumidityWatchPct"), ^CrunchCo.Config("HumidityHighPct")
    }
    do ..Defaults(.tDefaults)
    set tKey = ""
    for {
        set tKey = $order(tDefaults(tKey))
        quit:tKey=""
        set:'$data(^CrunchCo.Config(tKey)) ^CrunchCo.Config(tKey) = tDefaults(tKey)
    }
    quit $$$OK
}

ClassMethod Get(pKey As %String, pDefault As %String = "") As %String
{
    if $data(^CrunchCo.Config(pKey)) quit ^CrunchCo.Config(pKey)
    do ..Defaults(.tDefaults)
    quit $get(tDefaults(pKey), pDefault)
}

ClassMethod Set(pKey As %String, pValue As %String) As %Status
{
    set ^CrunchCo.Config(pKey) = pValue
    quit $$$OK
}

/// As-of date in $horolog day format.
ClassMethod AsOfH() As %Integer
{
    set tValue = ..Get("AsOfDate", ..#DEFAULTASOFDATE)
    if $zconvert(tValue, "U") = "TODAY" quit +$horolog
    set tH = ..ParseDate(tValue)
    quit $select(tH = "": ..ParseDate(..#DEFAULTASOFDATE), 1: tH)
}

/// As-of date in YYYY-MM-DD format.
ClassMethod AsOfODBC() As %String
{
    quit $zdate(..AsOfH(), 3)
}

/// YYYY-MM-DD to $horolog day, "" when the value is not a valid date.
ClassMethod ParseDate(pValue As %String) As %String
{
    quit:pValue="" ""
    quit $zdateh($piece(pValue, " "), 3, , , , , , , "")
}

/// Any date/time value found in SC_Data (ODBC timestamp, ODBC date, $horolog day)
/// to seconds since $horolog day 0, "" when empty or invalid.
ClassMethod ToSeconds(pValue As %String) As %String
{
    quit:pValue="" ""
    // %Date logical value
    if pValue?1.6N quit pValue * 86400
    // SC_Data dates are %DateTime: logical value YYYY-MM-DD HH:MM:SS.
    // erropt does not cover every invalid input (an empty erropt even throws <VALUE OUT OF RANGE>),
    // hence -1 plus try/catch.
    try {
        set tH = $zdatetimeh(pValue, 3, 1, , , , , , -1)
    } catch {
        set tH = -1
    }
    quit:tH=-1 ""
    quit ($piece(tH, ",") * 86400) + $piece(tH, ",", 2)
}

/// End of the as-of day in seconds: everything up to and including the as-of date has happened.
ClassMethod AsOfEndSeconds() As %Integer
{
    quit (..AsOfH() + 1) * 86400
}

}
