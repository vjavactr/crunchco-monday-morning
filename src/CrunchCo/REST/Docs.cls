/// Interactive API documentation of every REST application of the namespace, web application
/// /api/docs (InterSystems Ideas DPI-I-767). The documents are built from the dispatch classes
/// each time they are asked for (<class>CrunchCo.REST.OpenAPI</class>); the page
/// /crunchco/docs.html shows them with Swagger UI, where every route can be tried.
/// <ul>
/// <li>GET /apps: the REST applications of the namespace, with the URL of their OpenAPI document</li>
/// <li>GET /openapi.json?app=/api/crunchco: the OpenAPI document of one application</li>
/// </ul>
Class CrunchCo.REST.Docs Extends %CSP.REST
{

Parameter CONTENTTYPE = "application/json";

Parameter CHARSET = "utf-8";

Parameter VERSION = "1.0.0";

/// Path of the documentation page, sent with the list of applications
Parameter DOCSPAGE = "/crunchco/docs.html";

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
  <Route Url="/apps" Method="GET" Call="Apps"/>
  <Route Url="/openapi.json" Method="GET" Call="Spec"/>
</Routes>
}

/// REST applications of the namespace: name, dispatch class, kind (spec-first: the application's
/// own OpenAPI specification; code-first: built from its UrlMap), title, OpenAPI document URL.
/// @response 403 The user cannot read the web application definitions
ClassMethod Apps() As %Status
{
    set tSC = ##class(CrunchCo.REST.OpenAPI).Applications(.tApps)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP403FORBIDDEN, "The web applications could not be read: "_$system.Status.GetErrorText(tSC))
    set tBase = $extract(%request.Application, 1, *-1)
    set tIter = tApps.%GetIterator()
    while tIter.%GetNext(, .tApp) {
        set tApp.openapi = tBase_"/openapi.json?app="_$zconvert(tApp.name, "O", "URL")
        set tApp.docs = ..#DOCSPAGE_"?app="_$zconvert(tApp.name, "O", "URL")
    }
    set tOut = { "namespace": ($namespace), "docsPage": (..#DOCSPAGE), "applications": (tApps) }
    write tOut.%ToJSON()
    quit $$$OK
}

/// OpenAPI document of a REST application of the namespace, built now from its dispatch class.
/// @query app required Web application, e.g. /api/crunchco or /api/SC/scdata/v1
/// @response 404 Not a REST application of this namespace
ClassMethod Spec() As %Status
{
    set tApp = $get(%request.Data("app", 1))
    quit:tApp="" ..ReplyError(..#HTTP400BADREQUEST, "Query parameter 'app' is required, e.g. ?app=/api/crunchco")
    set tSC = ##class(CrunchCo.REST.OpenAPI).Applications(.tApps)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP403FORBIDDEN, "The web applications could not be read: "_$system.Status.GetErrorText(tSC))
    set tFound = 0
    set tIter = tApps.%GetIterator()
    while tIter.%GetNext(, .tEntry) {
        if tEntry.name = tApp set tFound = 1 quit
    }
    quit:'tFound ..ReplyError(..#HTTP404NOTFOUND, "No REST application "_tApp_" in namespace "_$namespace)
    set tSC = ##class(CrunchCo.REST.OpenAPI).ForApplication(tApp, .tSpec)
    quit:$$$ISERR(tSC) ..ReplyError(..#HTTP500INTERNALSERVERERROR, $system.Status.GetErrorText(tSC))
    write tSpec.%ToJSON()
    quit $$$OK
}

ClassMethod ReplyError(pHttpStatus As %String, pMessage As %String) As %Status
{
    set %response.Status = pHttpStatus
    set tOut = { "error": (pMessage) }
    write tOut.%ToJSON()
    quit $$$OK
}

}
