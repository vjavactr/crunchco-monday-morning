/// Installs CrunchCo Monday Morning in the SCO namespace, from IRIS only: called by
/// scripts/install.script after the classes are compiled, and by the IPM package (module.xml,
/// Activate phase) with the module root. Every step is idempotent, so it can be re-run at any time.
Class CrunchCo.Setup.Installer [ Abstract ]
{

/// Contest dataset: repository and pinned commit (see scripts/fetch-dataset.sh)
Parameter DATASETREPO = "isc-chlangle/sc-developer-contest-setup";

Parameter DATASETREF = "90f15b90705043aab2cd79092db925acc3604a62";

Parameter WEBAPP = "/api/crunchco";

/// The Monday Morning page: http://localhost:52773/crunchco/index.html
Parameter UIAPP = "/crunchco";

/// OpenAPI documents of the REST applications of the namespace (InterSystems Ideas DPI-I-767),
/// shown by http://localhost:52773/crunchco/docs.html
Parameter DOCSAPP = "/api/docs";

Parameter SSLCONFIG = "CrunchCoSSL";

Parameter CUBES = "CrunchCoSupplierDelivery,CrunchCoInventoryExpiry,CrunchCoHumidity,CrunchCoSalesOrders,CrunchCoSalesLines";

/// <var>pRoot</var>: folder with dataset/ (column map and checksums), dataset-crunchco/, kpi/ and web/.
ClassMethod Run(pRoot As %String = "/opt/crunchco") As %Status
{
    set tSC = $$$OK
    try {
        write !, "== CrunchCo configuration"
        set tSC = ##class(CrunchCo.Util.Config).InitDefaults()
        quit:$$$ISERR(tSC)
        write !, "  as-of date: ", ##class(CrunchCo.Util.Config).AsOfODBC()

        write !, "== SSL configuration ", ..#SSLCONFIG
        set tSC = ..EnsureSSLConfig()
        quit:$$$ISERR(tSC)

        write !, "== Dataset"
        set tSC = ..FetchDataset(pRoot, .tDatasetDir)
        quit:$$$ISERR(tSC)
        set tSC = ##class(CrunchCo.Setup.DataLoader).LoadAll(tDatasetDir)
        quit:$$$ISERR(tSC)

        write !, "== CrunchCo warehouse dataset (zones, lot locations, humidity sensors)"
        set tSC = ##class(CrunchCo.Warehouse.Loader).LoadAll(pRoot_"/dataset-crunchco")
        quit:$$$ISERR(tSC)

        write !, "== Zone humidity models (Embedded Python)"
        set tFit = ##class(CrunchCo.Warehouse.ZoneModel).FitAll()
        if $$$ISERR(tFit) {
            // The humidity rule falls back to the outdoor air at DraftZoneTempC
            write !, "  WARNING: zone models not fitted: ", $system.Status.GetErrorText(tFit)
        }

        write !, "== Packing plan (orders at risk, component outlook)"
        set tSC = ##class(CrunchCo.Planning.Service).Run(.tPlan)
        quit:$$$ISERR(tSC)
        write !, "  ", tPlan.ordersAtRisk.summary.planned, " open store orders planned, ", tPlan.ordersAtRisk.summary.late + tPlan.ordersAtRisk.summary.noSupply, " at risk"

        write !, "== Cubes"
        set tSC = ..BuildCubes()
        quit:$$$ISERR(tSC)

        write !, "== Business KPIs"
        set tSC = ..DeployKpis(pRoot_"/kpi")
        quit:$$$ISERR(tSC)

        write !, "== Web applications ", ..#WEBAPP, ", ", ..#DOCSAPP, " and ", ..#UIAPP
        set tSC = ..EnsureWebApp(..#WEBAPP, "CrunchCo.API.Dispatch", "CrunchCo Monday Morning REST API")
        quit:$$$ISERR(tSC)
        set tSC = ..EnsureWebApp(..#DOCSAPP, "CrunchCo.REST.Docs", "OpenAPI documents of the REST applications of this namespace, built from their dispatch classes (page: /crunchco/docs.html)")
        quit:$$$ISERR(tSC)
        set tSC = ..EnsureStaticApp(..#UIAPP, pRoot_"/web/", "CrunchCo Monday Morning page (static files, the page signs in to the API)")
        quit:$$$ISERR(tSC)
        // Read once as an administrator: users without %All get this list (CrunchCo.REST.OpenAPI)
        set tSC = ##class(CrunchCo.REST.OpenAPI).Applications(.tApps)
        quit:$$$ISERR(tSC)
        write !, "  ", tApps.%Size(), " REST applications listed for the documentation page"

        write !, "== Interoperability"
        set tSC = ..RegisterProductionItems()
        quit:$$$ISERR(tSC)

        write !, "== Done", !
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Makes sure the contest dataset is available and returns its folder in <var>pDir</var>:
/// pRoot/dataset when every file there matches dataset/SHA256SUMS (scripts/fetch-dataset.sh already
/// ran), otherwise the files are downloaded from the contest repository (pinned commit) into
/// <manager directory>/crunchco/dataset and checked the same way.
ClassMethod FetchDataset(pRoot As %String, Output pDir As %String) As %Status
{
    set tSC = $$$OK
    try {
        set tSource = pRoot_"/dataset"
        set tSC = ..ReadChecksums(tSource_"/SHA256SUMS", .tSums)
        quit:$$$ISERR(tSC)
        if ..DatasetValid(tSource, .tSums) {
            set pDir = tSource
            write !, "  ", ..Count(.tSums), " files ready in ", pDir
            quit
        }
        set pDir = ##class(%File).NormalizeDirectory("crunchco/dataset", $system.Util.ManagerDirectory())
        set pDir = $extract(pDir, 1, *-1)
        do ##class(%File).CreateDirectoryChain(pDir)
        for tFile = "SHA256SUMS", "column-map.json" {
            do ##class(%File).CopyFile(tSource_"/"_tFile, pDir_"/"_tFile)
        }
        set tRequest = ##class(%Net.HttpRequest).%New()
        set tRequest.Server = "raw.githubusercontent.com", tRequest.Port = 443, tRequest.Https = 1
        set tRequest.SSLConfiguration = ..#SSLCONFIG, tRequest.Timeout = 60
        set (tFile, tDownloaded) = ""
        for {
            set tFile = $order(tSums(tFile), 1, tExpected)
            quit:tFile=""
            continue:..FileHash(pDir_"/"_tFile)=tExpected
            set tSC = tRequest.Get("/"_..#DATASETREPO_"/"_..#DATASETREF_"/dataset/"_tFile)
            quit:$$$ISERR(tSC)
            if tRequest.HttpResponse.StatusCode '= 200 {
                set tSC = $$$ERROR($$$GeneralError, "Dataset file "_tFile_": HTTP "_tRequest.HttpResponse.StatusCode)
                quit
            }
            set tOut = ##class(%Stream.FileBinary).%New()
            set tSC = tOut.LinkToFile(pDir_"/"_tFile)
            quit:$$$ISERR(tSC)
            do tOut.CopyFrom(tRequest.HttpResponse.Data)
            set tSC = tOut.%Save()
            quit:$$$ISERR(tSC)
            if ..FileHash(pDir_"/"_tFile) '= tExpected {
                set tSC = $$$ERROR($$$GeneralError, "Checksum mismatch for "_tFile)
                quit
            }
            set tDownloaded = tDownloaded + 1
            do tRequest.Reset()
            set tRequest.Server = "raw.githubusercontent.com", tRequest.Port = 443, tRequest.Https = 1
            set tRequest.SSLConfiguration = ..#SSLCONFIG, tRequest.Timeout = 60
        }
        quit:$$$ISERR(tSC)
        write !, "  ", ..Count(.tSums), " files ready in ", pDir, " (", +tDownloaded, " downloaded from ", ..#DATASETREPO, ")"
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// pSums(file) = expected SHA-256 (hex, lower case), from a sha256sum output file
ClassMethod ReadChecksums(pFile As %String, Output pSums) As %Status
{
    kill pSums
    set tStream = ##class(%Stream.FileCharacter).%New()
    set tSC = tStream.LinkToFile(pFile)
    quit:$$$ISERR(tSC) tSC
    while 'tStream.AtEnd {
        set tLine = $zstrip(tStream.ReadLine(), "*", $char(13))
        continue:tLine=""
        set tName = $zstrip($piece(tLine, " ", 2, *), "<", " *")
        set pSums(tName) = $zconvert($piece(tLine, " "), "L")
    }
    quit:'$data(pSums) $$$ERROR($$$GeneralError, "No checksums in "_pFile)
    quit $$$OK
}

ClassMethod DatasetValid(pDir As %String, ByRef pSums) As %Boolean
{
    set tFile = ""
    for {
        set tFile = $order(pSums(tFile), 1, tExpected)
        quit:tFile=""
        return:..FileHash(pDir_"/"_tFile)'=tExpected 0
    }
    quit 1
}

/// SHA-256 of a file in lower-case hex, "" when it does not exist
ClassMethod FileHash(pPath As %String) As %String
{
    quit:'##class(%File).Exists(pPath) ""
    set tStream = ##class(%Stream.FileBinary).%New()
    quit:$$$ISERR(tStream.LinkToFile(pPath)) ""
    set tHash = $system.Encryption.SHAHashStream(256, tStream, .tSC)
    quit:$$$ISERR(tSC) ""
    set tHex = ""
    for i = 1:1:$length(tHash) { set tHex = tHex_$zconvert($translate($justify($zhex($ascii(tHash, i)), 2), " ", "0"), "L") }
    quit tHex
}

ClassMethod Count(ByRef pArray) As %Integer
{
    set n = 0, k = ""
    for { set k = $order(pArray(k)) quit:k=""  set n = n + 1 }
    quit n
}

/// Creates or updates every Business KPI of pDir/*.json through SCO's KPI API classes
/// (SC.Core.API.KPI.KpiApiImpl), the same code as POST and PUT /api/{ns}/scbi/v1/kpi/definitions.
ClassMethod DeployKpis(pDir As %String) As %Status
{
    set tSC = $$$OK
    try {
        set tFiles = ##class(%ResultSet).%New("%File:FileSet")
        set tSC = tFiles.Execute(pDir, "*.json")
        quit:$$$ISERR(tSC)
        set (tCreated, tUpdated) = 0
        while tFiles.Next() {
            set tStream = ##class(%Stream.FileCharacter).%New()
            set tSC = tStream.LinkToFile(tFiles.Get("Name"))
            quit:$$$ISERR(tSC)
            set tBody = ##class(%DynamicObject).%FromJSON(tStream)
            if $isobject(##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(tBody.name)) {
                do ##class(SC.Core.API.KPI.KpiApiImpl).UpdateKpiDefinition(tBody.name, tBody)
                set tUpdated = tUpdated + 1
            } else {
                do ##class(SC.Core.API.KPI.KpiApiImpl).CreateKpiDefinition(tBody)
                set tCreated = tCreated + 1
            }
            if '$isobject(##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(tBody.name)) {
                set tSC = $$$ERROR($$$GeneralError, "KPI "_tBody.name_" was not saved by SCO")
                quit
            }
        }
        quit:$$$ISERR(tSC)
        write !, "  ", tCreated, " created, ", tUpdated, " updated"
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

ClassMethod BuildCubes() As %Status
{
    set tSC = $$$OK
    set tCubes = $listfromstring(..#CUBES, ",")
    for i = 1:1:$listlength(tCubes) {
        set tCube = $listget(tCubes, i)
        // Clear the lookup cache of CrunchCo.BI.CubeUtil so names and categories are re-read
        kill %CrunchCoLookup
        set tSC = ##class(%DeepSee.Utils).%BuildCube(tCube, 0, 0)
        quit:$$$ISERR(tSC)
        write !, "  built ", tCube
    }
    quit tSC
}

/// REST web application on a dispatch class, password authentication, in the current namespace.
ClassMethod EnsureWebApp(pName As %String, pDispatchClass As %String, pDescription As %String) As %Status
{
    set tNamespace = $namespace
    new $namespace
    set $namespace = "%SYS"
    set tProps("NameSpace") = tNamespace
    set tProps("DispatchClass") = pDispatchClass
    set tProps("Description") = pDescription
    set tProps("AutheEnabled") = 32
    set tProps("Enabled") = 1
    if ##class(Security.Applications).Exists(pName) {
        quit ##class(Security.Applications).Modify(pName, .tProps)
    }
    quit ##class(Security.Applications).Create(pName, .tProps)
}

/// Static web application for the page files. No data is served here: the page asks for the SCO
/// user and password and calls the password-protected API with them.
ClassMethod EnsureStaticApp(pName As %String, pPath As %String, pDescription As %String) As %Status
{
    set tNamespace = $namespace
    new $namespace
    set $namespace = "%SYS"
    set tProps("NameSpace") = tNamespace
    set tProps("DispatchClass") = ""
    set tProps("Path") = pPath
    set tProps("ServeFiles") = 1
    // No browser caching (the default is 1 hour): a new version of the page shows at once
    set tProps("ServeFilesTimeout") = 0
    set tProps("Description") = pDescription
    set tProps("AutheEnabled") = 64
    set tProps("Enabled") = 1
    if ##class(Security.Applications).Exists(pName) {
        quit ##class(Security.Applications).Modify(pName, .tProps)
    }
    quit ##class(Security.Applications).Create(pName, .tProps)
}

/// TLS client configuration used by the HTTP adapter to call https://api.open-meteo.com
ClassMethod EnsureSSLConfig() As %Status
{
    new $namespace
    set $namespace = "%SYS"
    quit:##class(Security.SSLConfigs).Exists(..#SSLCONFIG) $$$OK
    set tProps("Description") = "CrunchCo outbound HTTPS (Open-Meteo)"
    quit ##class(Security.SSLConfigs).Create(..#SSLCONFIG, .tProps)
}

/// Adds the humidity pipeline to the production SCO already runs in this namespace
/// (only one production can run per namespace), then applies the change.
/// The items are stored in the production configuration (no SaveToClass): checked on SCO 1.7.3, they
/// survive a container restart with their settings and restart with the production.
ClassMethod RegisterProductionItems() As %Status
{
    set tSC = $$$OK
    try {
        set tProductionName = ##class(Ens.Director).GetActiveProductionName()
        if tProductionName = "" {
            set tSC = $$$ERROR($$$GeneralError, "No active production in namespace "_$namespace)
            quit
        }
        write !, "  production: ", tProductionName
        set tProduction = ##class(Ens.Config.Production).%OpenId(tProductionName, , .tSC)
        quit:$$$ISERR(tSC)

        do ..AddItem(tProduction, "CrunchCo Weather Poll", "CrunchCo.Interop.WeatherPollService",
            $listbuild($listbuild("CallInterval", "3600", "Adapter")))
        do ..AddItem(tProduction, "CrunchCo Humidity Alert Process", "CrunchCo.Interop.HumidityAlertProcess", "")
        set tSource = ..DefaultWeatherSource()
        write !, "  weather source: ", tSource
        do ..AddItem(tProduction, "CrunchCo Weather Operation", "CrunchCo.Interop.WeatherOperation", ..WeatherSettings(tSource))

        set tSC = tProduction.%Save()
        quit:$$$ISERR(tSC)
        // An installation made before the weather mock read a file: drop its settings, use the mock
        do ..RemoveItemSetting("CrunchCo Weather Operation", "Mode")
        do ..RemoveItemSetting("CrunchCo Weather Operation", "ReplayFile")
        // UpdateProduction commits the open transaction when it starts the jobs of new items. IPM
        // runs this installer inside a transaction that it commits afterwards: without the caller's
        // levels back, zpm "install" ends with <COMMAND> *NoTransaction (checked on SCO 1.7.3).
        set tLevel = $tlevel
        set tSC = ##class(Ens.Director).UpdateProduction()
        while $tlevel < tLevel { tstart }
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Settings of the weather operation for a source: storm or dry (the weather-mock container of
/// docker-compose.yml, an imitation of the Open-Meteo API) or live (Open-Meteo itself).
/// Returns a $list of $list(name, value, target).
ClassMethod WeatherSettings(pSource As %String) As %List
{
    if pSource = "live" {
        quit $listbuild($listbuild("HTTPServer", "api.open-meteo.com", "Adapter"), $listbuild("HTTPPort", "443", "Adapter"),
                        $listbuild("SSLConfig", ..#SSLCONFIG, "Adapter"), $listbuild("BasePath", "", "Host"))
    }
    quit $listbuild($listbuild("HTTPServer", "weather-mock", "Adapter"), $listbuild("HTTPPort", "80", "Adapter"),
                    $listbuild("SSLConfig", "", "Adapter"), $listbuild("BasePath", $select(pSource = "dry": "/dry", 1: ""), "Host"))
}

/// storm when the weather-mock container answers (docker-compose.yml), live otherwise (an SCO
/// instance installed through IPM without the mock).
ClassMethod DefaultWeatherSource() As %String
{
    set tRequest = ##class(%Net.HttpRequest).%New()
    set tRequest.Server = "weather-mock", tRequest.Port = 80, tRequest.Timeout = 3, tRequest.OpenTimeout = 3
    try {
        set tSC = tRequest.Get("/health")
        quit:$$$ISERR(tSC)
        set tOK = (tRequest.HttpResponse.StatusCode = 200)
    } catch {
        set tOK = 0
    }
    quit $select($get(tOK): "storm", 1: "live")
}

/// Switches the weather source of the running production and polls at once.
/// <var>pSource</var>: storm (default demo), dry, or live (real weather from Open-Meteo).
ClassMethod SetWeatherSource(pSource As %String = "storm") As %Status
{
    if '$listfind($listbuild("storm", "dry", "live"), pSource) quit $$$ERROR($$$GeneralError, "Weather source must be storm, dry or live")
    set tSettings = ..WeatherSettings(pSource)
    for i = 1:1:$listlength(tSettings) {
        set tDef = $listget(tSettings, i)
        set tSC = ..SetItemSetting("CrunchCo Weather Operation", $listget(tDef, 1), $listget(tDef, 2), $listget(tDef, 3))
        quit:$$$ISERR(tSC)
    }
    quit:$$$ISERR(tSC) tSC
    set tSC = ##class(Ens.Director).UpdateProduction()
    quit:$$$ISERR(tSC) tSC
    quit ..PollNow()
}

/// Removes a setting from a config item of the active production, if present.
ClassMethod RemoveItemSetting(pItemName As %String, pName As %String) As %Status
{
    set tSC = $$$OK
    try {
        set tProduction = ##class(Ens.Config.Production).%OpenId(##class(Ens.Director).GetActiveProductionName(), , .tSC)
        quit:$$$ISERR(tSC)
        set tItem = tProduction.FindItemByConfigName(pItemName, .tSC)
        quit:'$isobject(tItem)
        for i = tItem.Settings.Count():-1:1 {
            do:tItem.Settings.GetAt(i).Name=pName tItem.Settings.RemoveAt(i)
        }
        set tSC = tItem.%Save()
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Restarts the poll service: an inbound adapter calls it as soon as it starts.
ClassMethod PollNow() As %Status
{
    set tSC = ##class(Ens.Director).EnableConfigItem("CrunchCo Weather Poll", 0, 1)
    quit:$$$ISERR(tSC) tSC
    quit ##class(Ens.Director).EnableConfigItem("CrunchCo Weather Poll", 1, 1)
}

/// Sets one setting of a config item of the active production (target Host or Adapter).
ClassMethod SetItemSetting(pItemName As %String, pName As %String, pValue As %String, pTarget As %String = "Host") As %Status
{
    set tSC = $$$OK
    try {
        set tProduction = ##class(Ens.Config.Production).%OpenId(##class(Ens.Director).GetActiveProductionName(), , .tSC)
        quit:$$$ISERR(tSC)
        set tItem = tProduction.FindItemByConfigName(pItemName, .tSC)
        quit:$$$ISERR(tSC)
        if '$isobject(tItem) {
            set tSC = $$$ERROR($$$GeneralError, "No config item "_pItemName)
            quit
        }
        set tFound = 0
        for i = 1:1:tItem.Settings.Count() {
            set tSetting = tItem.Settings.GetAt(i)
            continue:((tSetting.Name '= pName) || (tSetting.Target '= pTarget))
            set tSetting.Value = pValue, tFound = 1
        }
        if 'tFound {
            set tSetting = ##class(Ens.Config.Setting).%New()
            set tSetting.Name = pName, tSetting.Value = pValue, tSetting.Target = pTarget
            do tItem.Settings.Insert(tSetting)
        }
        set tSC = tItem.%Save()
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Adds one enabled config item unless an item with that name already exists.
/// <var>pSettings</var>: $list of $list(name, value, target) with target Adapter or Host.
ClassMethod AddItem(pProduction As Ens.Config.Production, pName As %String, pClassName As %String, pSettings As %List)
{
    if $isobject(pProduction.FindItemByConfigName(pName)) {
        write !, "  ", pName, " already registered"
        quit
    }
    set tItem = ##class(Ens.Config.Item).%New()
    set tItem.Name = pName
    set tItem.ClassName = pClassName
    set tItem.PoolSize = 1
    set tItem.Enabled = 1
    set tItem.Category = "CrunchCo"
    for i = 1:1:$listlength(pSettings) {
        set tDef = $listget(pSettings, i)
        set tSetting = ##class(Ens.Config.Setting).%New()
        set tSetting.Name = $listget(tDef, 1)
        set tSetting.Value = $listget(tDef, 2)
        set tSetting.Target = $listget(tDef, 3)
        do tItem.Settings.Insert(tSetting)
    }
    do pProduction.Items.Insert(tItem)
    write !, "  ", pName, " added"
}

}
