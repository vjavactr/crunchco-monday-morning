/// Settings of the online demo image only (Dockerfile, InterSystems Developer Cloud), never of a
/// local or IPM install. Run at build time by cloud/build.script, after CrunchCo.Setup.Installer:
/// <ol>
/// <li>one container instead of three: the page reads SCO's KPI API through this container's own
/// web server, and the weather operation calls the weather mock served there too
/// (cloud/httpd-local.conf), storm scenario, as docker-compose.yml does with its nginx container;</li>
/// <li>a read-only account for reviewers, user demo / password demo: the Monday Morning page, the
/// API documentation, SCO's read APIs and the Interoperability monitor, no configuration or
/// development rights;</li>
/// <li>the predefined accounts known with the default password SYS get a random one that is never
/// shown: on a public server, nobody can sign in as an administrator.</li>
/// </ol>
/// <p>At startup, Developer Cloud gives every account that has a role the password of the deployment
/// (shown on its project page; checked with iris-main --password-file, the same mechanism), so
/// superuser opens with that password and the demo account would no longer open with demo. The
/// startup routine %ZSTART (<method>InstallStartupHook</method>) gives demo its password back.</p>
Class CrunchCo.Setup.CloudDemo [ Abstract ]
{

Parameter DEMOUSER = "demo";

Parameter DEMOPASSWORD = "demo";

Parameter DEMOROLE = "CrunchCoDemo";

/// Web server of this container (the SCO image's own, see the Dockerfile)
Parameter WEBPORT = 52773;

/// Weather source of the demo: the storm scenario of weather-mock/storm.json
Parameter WEATHERPATH = "/weather-mock";

/// Predefined accounts with a known password (SYS in the SCO image); CSPSystem has no role and is
/// the account of the built-in web server, so it keeps its password.
Parameter LOCKEDACCOUNTS = "SuperUser,_SYSTEM,Admin,_Ensemble,irisowner";

ClassMethod Run() As %Status
{
    set tSC = $$$OK
    try {
        write !, "== SCO KPI API: localhost:", ..#WEBPORT
        set tSC = ##class(CrunchCo.Util.Config).Set("ScoWebHost", "localhost")
        quit:$$$ISERR(tSC)
        set tSC = ##class(CrunchCo.Util.Config).Set("ScoWebPort", ..#WEBPORT)
        quit:$$$ISERR(tSC)
        set tSC = ..UseLocalWeatherMock()
        quit:$$$ISERR(tSC)
        set tSC = ..CreateDemoAccount()
        quit:$$$ISERR(tSC)
        set tSC = ..LockPredefinedAccounts()
        quit:$$$ISERR(tSC)
        set tSC = ..InstallStartupHook()
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// Writes the startup routine %ZSTART: at each start of the instance (entry point SYSTEM, at the end
/// of the startup, after the password of the deployment is applied) it calls
/// <method>ResetDemoAccount</method>. The SCO image has no %ZSTART of its own (checked on 1.7.3).
ClassMethod InstallStartupHook() As %Status
{
    new $namespace
    set $namespace = "%SYS"
    write !, "== Startup routine %ZSTART: password of ", ..#DEMOUSER, " restored at each start"
    set tRoutine = ##class(%Routine).%New("%ZSTART.mac")
    do tRoutine.Clear()
    do tRoutine.WriteLine("%ZSTART ; CrunchCo online demo only (Dockerfile, cloud/CloudDemo.cls)")
    do tRoutine.WriteLine(" quit")
    do tRoutine.WriteLine("SYSTEM ; each start: the account demo gets its password back (CrunchCo.Setup.CloudDemo)")
    do tRoutine.WriteLine(" try {")
    do tRoutine.WriteLine("   new $namespace")
    do tRoutine.WriteLine("   set $namespace = ""SC""")
    do tRoutine.WriteLine("   set tSC = ##class(CrunchCo.Setup.CloudDemo).ResetDemoAccount()")
    do tRoutine.WriteLine("   do ##class(%SYS.System).WriteToConsoleLog(""CrunchCo online demo: account demo ""_$select($system.Status.IsOK(tSC): ""ready"", 1: ""not reset: ""_$system.Status.GetErrorText(tSC)))")
    do tRoutine.WriteLine(" } catch ex {")
    do tRoutine.WriteLine("   do ##class(%SYS.System).WriteToConsoleLog(""CrunchCo online demo: account demo not reset: ""_ex.DisplayString())")
    do tRoutine.WriteLine(" }")
    do tRoutine.WriteLine(" quit")
    set tSC = tRoutine.Save()
    quit:$$$ISERR(tSC) tSC
    quit tRoutine.Compile("-d")
}

/// Password demo again, enabled, no change asked (the deployment password replaced it at startup)
ClassMethod ResetDemoAccount() As %Status
{
    new $namespace
    set $namespace = "%SYS"
    set tProps("Password") = ..#DEMOPASSWORD
    set tProps("ChangePassword") = 0
    set tProps("Enabled") = 1
    quit ##class(Security.Users).Modify(..#DEMOUSER, .tProps)
}

/// Points the weather operation to http://localhost:52773/weather-mock and polls at once, then
/// drops the readings of any other source (the installer polls Open-Meteo itself when no
/// weather-mock container answers).
ClassMethod UseLocalWeatherMock() As %Status
{
    write !, "== Weather source: storm scenario served by this container (", ..#WEATHERPATH, ")"
    // The installer's first poll may still be retrying Open-Meteo, and the poll service waits for
    // it: stop the service with the new settings (up to 120 s, then the jobs are stopped anyway),
    // then start it again, which polls at once (CrunchCo.Setup.Installer PollNow, longer timeouts)
    set tSC = ##class(Ens.Director).EnableConfigItem("CrunchCo Weather Poll", 0, 0)
    quit:$$$ISERR(tSC) tSC
    set tSettings = $listbuild($listbuild("HTTPServer", "localhost", "Adapter"), $listbuild("HTTPPort", ..#WEBPORT, "Adapter"),
                               $listbuild("SSLConfig", "", "Adapter"), $listbuild("BasePath", ..#WEATHERPATH, "Host"))
    for i = 1:1:$listlength(tSettings) {
        set tDef = $listget(tSettings, i)
        set tSC = ##class(CrunchCo.Setup.Installer).SetItemSetting("CrunchCo Weather Operation", $listget(tDef, 1), $listget(tDef, 2), $listget(tDef, 3))
        quit:$$$ISERR(tSC)
    }
    quit:$$$ISERR(tSC) tSC
    set tSC = ##class(Ens.Director).UpdateProduction(120, 1)
    quit:$$$ISERR(tSC) tSC
    set tSC = ##class(Ens.Director).EnableConfigItem("CrunchCo Weather Poll", 1, 0)
    quit:$$$ISERR(tSC) tSC
    set tSC = ##class(Ens.Director).UpdateProduction(60, 1)
    quit:$$$ISERR(tSC) tSC
    // The poll runs in the production: wait for the readings of the mock
    set tSource = "localhost"_..#WEATHERPATH
    for i = 1:1:120 {
        &sql(SELECT COUNT(*) INTO :tCount FROM CrunchCo_Weather.Reading WHERE Source = :tSource)
        quit:tCount>0
        hang 1
    }
    if 'tCount quit $$$ERROR($$$GeneralError, "No weather readings from "_tSource_" after 120 s")
    &sql(DELETE FROM CrunchCo_Weather.Reading WHERE Source <> :tSource)
    write !, "  ", tCount, " readings from ", tSource, ", ", $select(SQLCODE=0: %ROWCOUNT, 1: 0), " from other sources removed"
    quit $$$OK
}

/// Role CrunchCoDemo and user demo (password never expires, no change asked at first login).
/// Checked on SCO 1.7.3 with this account: every GET of /api/crunchco and /api/docs answers, SCO's
/// KPI API reads (SC_BI_API READ) but cannot create, change or delete (WRITE is refused with 403).
ClassMethod CreateDemoAccount() As %Status
{
    set tSC = $$$OK
    try {
        write !, "== Demo account ", ..#DEMOUSER
        // SQL: the CrunchCo tables; SCO's tables come with SCO's own read-only roles below
        for tSchema = "CrunchCo_Views", "CrunchCo_Weather", "CrunchCo_Warehouse", "CrunchCo_Planning", "CrunchCo_Interop" {
            set tSC = ..Grant("SELECT ON SCHEMA "_tSchema)
            quit:$$$ISERR(tSC)
        }
        quit:$$$ISERR(tSC)
        // GET /api/SC/scdata/v1/backend-version reads SC_Core.Version, not covered by SCO's roles
        set tSC = ..Grant("SELECT ON SC_Core.Version")
        quit:$$$ISERR(tSC)

        new $namespace
        set $namespace = "%SYS"
        // SC database (the CrunchCo API reads SCO data and computes the plan), temporary globals,
        // SCO's KPI API in read only
        set tResources = "%DB_SC:RW,%DB_IRISTEMP:RW,%DB_IRISLOCALDATA:R,SC_BI_API:R"
        set tDescription = "CrunchCo online demo: Monday Morning page, API documentation, Interoperability monitor (read only)"
        if ##class(Security.Roles).Exists(..#DEMOROLE) {
            set tRole("Description") = tDescription, tRole("Resources") = tResources
            set tSC = ##class(Security.Roles).Modify(..#DEMOROLE, .tRole)
        } else {
            set tSC = ##class(Security.Roles).Create(..#DEMOROLE, tDescription, tResources)
        }
        quit:$$$ISERR(tSC)

        // SCO's read-only roles are given to the user itself: SCO's web applications match them
        // (MatchRoles) to grant the SQL privileges of their own tables
        set tUser("Roles") = ..#DEMOROLE_",SC_SC_API_RO,SC_SC_Dictionary_Select,SC_SC_KPI_Select,%EnsRole_Monitor"
        set tUser("FullName") = "CrunchCo online demo (read only)"
        set tUser("Password") = ..#DEMOPASSWORD
        set tUser("NameSpace") = "SC"
        set tUser("Enabled") = 1
        set tUser("ChangePassword") = 0
        set tUser("PasswordNeverExpires") = 1
        if '##class(Security.Users).Exists(..#DEMOUSER) {
            set tSC = ##class(Security.Users).Create(..#DEMOUSER, ..#DEMOROLE, ..#DEMOPASSWORD)
            quit:$$$ISERR(tSC)
        }
        set tSC = ##class(Security.Users).Modify(..#DEMOUSER, .tUser)
    } catch ex {
        set tSC = ex.AsStatus()
    }
    quit tSC
}

/// GRANT <var>pWhat</var> TO the demo role, in the current namespace
ClassMethod Grant(pWhat As %String) As %Status
{
    set tRS = ##class(%SQL.Statement).%ExecDirect(, "GRANT "_pWhat_" TO "_..#DEMOROLE)
    quit:tRS.%SQLCODE<0 $$$ERROR($$$SQLError, tRS.%SQLCODE, tRS.%Message)
    write !, "  GRANT ", pWhat
    quit $$$OK
}

/// A random password, never written anywhere, for every account of LOCKEDACCOUNTS
ClassMethod LockPredefinedAccounts() As %Status
{
    new $namespace
    set $namespace = "%SYS"
    write !, "== Predefined accounts: random passwords"
    set tSC = $$$OK
    set tNames = $listfromstring(..#LOCKEDACCOUNTS, ",")
    for i = 1:1:$listlength(tNames) {
        set tName = $listget(tNames, i)
        continue:'##class(Security.Users).Exists(tName)
        kill tProps
        set tProps("Password") = $system.Encryption.Base64Encode($system.Encryption.GenCryptRand(24))
        set tProps("ChangePassword") = 0
        set tSC = ##class(Security.Users).Modify(tName, .tProps)
        quit:$$$ISERR(tSC)
        write !, "  ", tName
    }
    quit tSC
}

}
