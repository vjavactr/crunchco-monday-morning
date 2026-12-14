/// Loads our CrunchCo warehouse dataset (dataset-crunchco/, see its README):
/// <ul>
/// <li>zones.csv: zones as SCO locations (SC_Data.Location, type Warehouse Zone) and as
/// CrunchCo.Warehouse.Zone rows;</li>
/// <li>lotLocations.csv: the zone of each inventory lot, in SC_Data.ProductInventory.locationNumber;</li>
/// <li>sensorReadings.csv: hourly sensor readings, in CrunchCo.Warehouse.SensorReading.</li>
/// </ul>
/// Every step updates existing rows, so it can be re-run.
Class CrunchCo.Warehouse.Loader [ Abstract ]
{

ClassMethod LoadAll(pDir As %String) As %Status
{
    set tSC = $$$OK
    try {
        set tSC = ..LoadZones(pDir_"/zones.csv")
        quit:$$$ISERR(tSC)
        set tSC = ..LoadLotLocations(pDir_"/lotLocations.csv")
        quit:$$$ISERR(tSC)
        set tSC = ..LoadSensorReadings(pDir_"/sensorReadings.csv")
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

ClassMethod LoadZones(pFile As %String) As %Status
{
    set tSC = ..ReadCsv(pFile, .tRows)
    quit:$$$ISERR(tSC) tSC
    set tLocation = ##class(%SQL.Statement).%New()
    set tSC = tLocation.%Prepare("INSERT OR UPDATE INTO SC_Data.Location (uid, name, type, status, city, stateProvince, country, latitude, longitude) SELECT ?, ?, ?, ?, city, stateProvince, country, latitude, longitude FROM SC_Data.Location WHERE uid = ?")
    quit:$$$ISERR(tSC) tSC
    for i = 1:1:tRows {
        set tId = tRows(i, "ID"), tParent = tRows(i, "ParentLocation")
        set tResult = tLocation.%Execute(tId, tRows(i, "Name"), tRows(i, "Type"), tRows(i, "Status"), tParent)
        if tResult.%SQLCODE < 0 { set tSC = $$$ERROR($$$GeneralError, "Location "_tId_": "_tResult.%Message) quit }
        set tZone = ##class(CrunchCo.Warehouse.Zone).ZoneIdIdxOpen(tId)
        set:'$isobject(tZone) tZone = ##class(CrunchCo.Warehouse.Zone).%New()
        set tZone.ZoneId = tId
        set tZone.Name = $piece(tRows(i, "Name"), " - ", 2, 9)
        set tZone.ParentLocation = tParent
        set tZone.DraftExposed = ($zconvert(tRows(i, "DraftExposed"), "U") = "YES")
        set tZone.SensorId = tRows(i, "SensorId")
        set tSC = tZone.%Save()
        quit:$$$ISERR(tSC)
    }
    write:$$$ISOK(tSC) !, "  ", $justify(tRows, 6), " zones -> SC_Data.Location and CrunchCo.Warehouse.Zone"
    quit tSC
}

ClassMethod LoadLotLocations(pFile As %String) As %Status
{
    set tSC = ..ReadCsv(pFile, .tRows)
    quit:$$$ISERR(tSC) tSC
    set tUpdate = ##class(%SQL.Statement).%New()
    set tSC = tUpdate.%Prepare("UPDATE SC_Data.ProductInventory SET locationNumber = ? WHERE uid = ?")
    quit:$$$ISERR(tSC) tSC
    set tCount = 0
    for i = 1:1:tRows {
        set tResult = tUpdate.%Execute(tRows(i, "ZoneId"), tRows(i, "LotId"))
        if tResult.%SQLCODE < 0 { set tSC = $$$ERROR($$$GeneralError, "Lot "_tRows(i, "LotId")_": "_tResult.%Message) quit }
        set tCount = tCount + tResult.%ROWCOUNT
    }
    write:$$$ISOK(tSC) !, "  ", $justify(tCount, 6), " lots placed in their zone (SC_Data.ProductInventory.locationNumber)"
    quit tSC
}

ClassMethod LoadSensorReadings(pFile As %String) As %Status
{
    set tSC = ..ReadCsv(pFile, .tRows)
    quit:$$$ISERR(tSC) tSC
    set tInsert = ##class(%SQL.Statement).%New()
    set tInsert.%SelectMode = 1
    set tSC = tInsert.%Prepare("INSERT OR UPDATE INTO CrunchCo_Warehouse.SensorReading (SensorId, ZoneId, ObservedAt, TemperatureC, RelativeHumidity) VALUES (?, ?, ?, ?, ?)")
    quit:$$$ISERR(tSC) tSC
    for i = 1:1:tRows {
        set tResult = tInsert.%Execute(tRows(i, "SensorId"), tRows(i, "ZoneId"), tRows(i, "ObservedAt"), tRows(i, "TemperatureC"), tRows(i, "RelativeHumidity"))
        if tResult.%SQLCODE < 0 { set tSC = $$$ERROR($$$GeneralError, "Sensor reading line "_(i + 1)_": "_tResult.%Message) quit }
    }
    write:$$$ISOK(tSC) !, "  ", $justify(tRows, 6), " sensor readings -> CrunchCo.Warehouse.SensorReading"
    quit tSC
}

/// pRows = number of rows; pRows(n, header) = value
ClassMethod ReadCsv(pFile As %String, Output pRows) As %Status
{
    kill pRows
    set pRows = 0
    set tStream = ##class(%Stream.FileCharacter).%New()
    set tSC = tStream.LinkToFile(pFile)
    quit:$$$ISERR(tSC) tSC
    set tStream.TranslateTable = "UTF8"
    set tHeaders = ##class(CrunchCo.Setup.DataLoader).ParseLine($zstrip(tStream.ReadLine(), "*", $char(13)))
    while 'tStream.AtEnd {
        set tLine = $zstrip(tStream.ReadLine(), "*", $char(13))
        continue:tLine=""
        set tValues = ##class(CrunchCo.Setup.DataLoader).ParseLine(tLine)
        set pRows = pRows + 1
        for j = 1:1:$listlength(tHeaders) { set pRows(pRows, $listget(tHeaders, j)) = $listget(tValues, j) }
    }
    quit $$$OK
}

}
