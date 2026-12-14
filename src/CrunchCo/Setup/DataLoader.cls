/// Loads the CrunchCo CSV dataset into the SCO data model tables (SQL schema SC_Data).
/// <p>Load order and header mapping come from dataset/column-map.json. Rows are written with
/// INSERT OR UPDATE keyed on uid, so a second run updates rows instead of duplicating them.
/// Values are passed in ODBC format (YYYY-MM-DD, YYYY-MM-DD HH:MM:SS); an empty value becomes NULL.</p>
Class CrunchCo.Setup.DataLoader [ Abstract ]
{

Parameter SCHEMA = "SC_Data";

/// Maximum number of row errors printed per file.
Parameter MAXERRORS = 5;

ClassMethod LoadAll(pDir As %String, pVerbose As %Boolean = 1) As %Status
{
    set tSC = $$$OK
    try {
        set tSC = ..ReadMap(pDir_"/column-map.json", .tMap)
        quit:$$$ISERR(tSC)
        set tIter = tMap.files.%GetIterator()
        while tIter.%GetNext(, .tFileDef) {
            set tSC = ..LoadFile(pDir_"/"_tFileDef.file, tFileDef.table, tFileDef.columns, pVerbose)
            quit:$$$ISERR(tSC)
        }
        quit:$$$ISERR(tSC)
        set tSC = ..SplitCoordinates()
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Prints the columns of every mapped SC_Data table. Run it once to verify column-map.json.
ClassMethod Describe(pDir As %String = "/opt/crunchco/dataset") As %Status
{
    set tSC = ..ReadMap(pDir_"/column-map.json", .tMap)
    quit:$$$ISERR(tSC) tSC
    set tIter = tMap.files.%GetIterator()
    while tIter.%GetNext(, .tFileDef) {
        set tSC = ..TableColumns(tFileDef.table, .tColumns)
        if $$$ISERR(tSC) { write !, tFileDef.table, ": ", $system.Status.GetErrorText(tSC) continue }
        write !, ..#SCHEMA, ".", tFileDef.table, ": "
        set tName = ""
        for {
            set tName = $order(tColumns(tName), 1, tColumn)
            quit:tName=""
            write tColumn, " "
        }
    }
    write !
    quit $$$OK
}

ClassMethod LoadFile(pFile As %String, pTable As %String, pOverrides As %DynamicObject, pVerbose As %Boolean = 1) As %Status
{
    set tSC = $$$OK
    try {
        set tSC = ..TableColumns(pTable, .tColumns, .tTypes)
        quit:$$$ISERR(tSC)

        set tStream = ##class(%Stream.FileCharacter).%New()
        set tSC = tStream.LinkToFile(pFile)
        quit:$$$ISERR(tSC)
        set tStream.TranslateTable = "UTF8"

        // Header: map each CSV position to a target column
        set tHeaders = ..ParseLine($zstrip(tStream.ReadLine(), "*", $char(13)))
        set tColumnList = "", tCount = 0, tSkipped = ""
        for i = 1:1:$listlength(tHeaders) {
            set tHeader = $zstrip($listget(tHeaders, i), "<>W", $char(65279))
            set tTarget = $select(pOverrides.%IsDefined(tHeader): pOverrides.%Get(tHeader), 1: tHeader)
            set tColumn = $get(tColumns($zconvert(tTarget, "L")))
            if tColumn = "" {
                set tSkipped = tSkipped_$listbuild(tHeader)
                continue
            }
            set tCount = tCount + 1, tPos(tCount) = i
            set tType(tCount) = $get(tTypes($zconvert(tColumn, "L")))
            set tColumnList = tColumnList_$listbuild(tColumn)
        }
        if '$listfind(tColumnList, "uid") {
            set tSC = $$$ERROR($$$GeneralError, pFile_": no header mapped to uid")
            quit
        }

        set tSQL = "INSERT OR UPDATE INTO "_..#SCHEMA_"."_pTable_" ("_$listtostring(tColumnList, ",")_") VALUES ("_..Placeholders(tCount)_")"
        set tStatement = ##class(%SQL.Statement).%New()
        set tStatement.%SelectMode = 1
        set tSC = tStatement.%Prepare(tSQL)
        quit:$$$ISERR(tSC)

        set (tRows, tErrors) = 0
        while 'tStream.AtEnd {
            set tLine = $zstrip(tStream.ReadLine(), "*", $char(13))
            continue:tLine=""
            set tValues = ..ParseLine(tLine)
            kill tArgs
            set tArgs = tCount
            for j = 1:1:tCount { set tArgs(j) = ..NormalizeValue($listget(tValues, tPos(j)), tType(j)) }
            set tResult = tStatement.%Execute(tArgs...)
            if tResult.%SQLCODE < 0 {
                set tErrors = tErrors + 1
                write:(pVerbose && (tErrors <= ..#MAXERRORS)) !, "   ", pTable, " row error: ", tResult.%Message
                continue
            }
            set tRows = tRows + 1
        }
        if pVerbose {
            write !, "  ", $justify(tRows, 6), " rows -> ", ..#SCHEMA, ".", pTable
            write:tErrors !, "         ", tErrors, " rows rejected"
            write:tSkipped'="" !, "         headers not loaded: ", $listtostring(tSkipped, ", ")
        }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Columns of SC_Data.pTable, indexed by lowercase name: <var>pColumns</var> gives the real name,
/// <var>pTypes</var> the SQL data type (varchar, timestamp, numeric, bit...).
ClassMethod TableColumns(pTable As %String, Output pColumns, Output pTypes) As %Status
{
    kill pColumns, pTypes
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "SELECT COLUMN_NAME, DATA_TYPE FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ?", ..#SCHEMA, pTable)
    if tResult.%SQLCODE < 0 quit $$$ERROR($$$GeneralError, tResult.%Message)
    while tResult.%Next() {
        set tName = tResult.%Get("COLUMN_NAME")
        set pColumns($zconvert(tName, "L")) = tName
        set pTypes($zconvert(tName, "L")) = tResult.%Get("DATA_TYPE")
    }
    if '$data(pColumns) quit $$$ERROR($$$GeneralError, "Table "_..#SCHEMA_"."_pTable_" not found")
    quit $$$OK
}

/// Converts a CSV value to what the column accepts: YES/NO, TRUE/FALSE, Y/N become 1/0 for bit columns.
ClassMethod NormalizeValue(pValue As %String, pType As %String) As %String
{
    quit:((pValue = "") || (pType '= "bit")) pValue
    set tValue = $zconvert($zstrip(pValue, "<>W"), "U")
    quit $case(tValue, "YES": 1, "Y": 1, "TRUE": 1, "1": 1, "NO": 0, "N": 0, "FALSE": 0, "0": 0, : pValue)
}

/// Fills Location.latitude and Location.longitude from "lat, long" coordinates when they are empty.
ClassMethod SplitCoordinates() As %Status
{
    set tResult = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.Location SET latitude = TRIM($PIECE(coordinates, ',', 1)), longitude = TRIM($PIECE(coordinates, ',', 2)) WHERE coordinates [ ',' AND (latitude IS NULL OR longitude IS NULL)")
    if tResult.%SQLCODE < 0 quit $$$ERROR($$$GeneralError, tResult.%Message)
    write !, "  ", +tResult.%ROWCOUNT, " locations: latitude and longitude filled from coordinates"
    quit $$$OK
}

ClassMethod ReadMap(pFile As %String, Output pMap As %DynamicObject) As %Status
{
    set tSC = $$$OK
    try {
        set tStream = ##class(%Stream.FileCharacter).%New()
        set tSC = tStream.LinkToFile(pFile)
        quit:$$$ISERR(tSC)
        set pMap = ##class(%DynamicObject).%FromJSON(tStream)
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Splits one CSV line into a $list. Handles double-quoted fields containing commas
/// (e.g. coordinates "40.264070, -76.795410") and escaped quotes. Multi-line fields are not supported.
ClassMethod ParseLine(pLine As %String) As %List
{
    set tList = "", tField = "", tQuoted = 0, tLen = $length(pLine)
    for i = 1:1:tLen {
        set tChar = $extract(pLine, i)
        if tQuoted {
            if tChar = """" {
                if $extract(pLine, i + 1) = """" { set tField = tField_"""", i = i + 1 }
                else { set tQuoted = 0 }
            } else {
                set tField = tField_tChar
            }
        } elseif tChar = """" {
            set tQuoted = 1
        } elseif tChar = "," {
            set tList = tList_$listbuild(tField), tField = ""
        } else {
            set tField = tField_tChar
        }
    }
    quit tList_$listbuild(tField)
}

ClassMethod Placeholders(pCount As %Integer) As %String
{
    set tOut = ""
    for i = 1:1:pCount { set tOut = tOut_$select(i > 1: ",", 1: "")_"?" }
    quit tOut
}

}
