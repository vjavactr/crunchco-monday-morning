/// OpenAPI documents built from dispatch classes (InterSystems Ideas DPI-I-767).
Class CrunchCo.Test.OpenAPITest Extends %UnitTest.TestCase
{

Method TestPathTemplate()
{
    set tPath = ##class(CrunchCo.REST.OpenAPI).PathTemplate("/v1/items/:id/lots/:lot", .tParams)
    do $$$AssertEquals(tPath, "/v1/items/{id}/lots/{lot}")
    do $$$AssertEquals(tParams, 2)
    do $$$AssertEquals($get(tParams(1))_","_$get(tParams(2)), "id,lot")
    do $$$AssertEquals(##class(CrunchCo.REST.OpenAPI).PathTemplate("", .tParams), "/", "an empty route is the root")
    do $$$AssertEquals(tParams, 0)
}

Method TestParseDoc()
{
    set tDoc = "Next lot of an item."_$char(13,10)_"@query item required Product id"_$char(13,10)_"@query asOf Date"_$char(13,10)_"@response 404 No lot"_$char(13,10)_"Used by the packing stations."
    do ##class(CrunchCo.REST.OpenAPI).ParseDoc(tDoc, .tText, .tQuery, .tResponses)
    do $$$AssertEquals(tText, "Next lot of an item. Used by the packing stations.", "the tag lines are not part of the text, the other lines are joined")
    do $$$AssertEquals($listget(tQuery("item"), 1), 1, "item is required")
    do $$$AssertEquals($listget(tQuery("item"), 2), "Product id")
    do $$$AssertEquals($listget(tQuery("asOf"), 1), 0)
    do $$$AssertEquals($listget(tQuery("asOf"), 3), 2, "documented order kept")
    do $$$AssertEquals($get(tResponses(404)), "No lot")
}

Method TestTextAndSummary()
{
    set tText = ##class(CrunchCo.REST.OpenAPI).ToText("API, see <code>/v1</code>:<ul>"_$char(13,10)_"<li>GET /a?x=1&amp;y=2</li>"_$char(13,10)_"<li>GET /b</li></ul>")
    do $$$AssertEquals(tText, "API, see `/v1`:"_$char(10,10)_"- GET /a?x=1&y=2"_$char(10)_"- GET /b", "Markdown list after an empty line")
    do $$$AssertEquals(##class(CrunchCo.REST.OpenAPI).Summary("Short one. Then more."), "Short one")
    do $$$AssertEquals(##class(CrunchCo.REST.OpenAPI).Summary("Next in-stock lot of an item, skipping expired lots and lots expiring within minDays: the lot to use"), "Next in-stock lot of an item", "a long sentence stops at its first comma")
    do $$$AssertEquals(##class(CrunchCo.REST.OpenAPI).Words("NextExpiringLot"), "Next expiring lot")
}

Method TestRoutesMapsAndCode()
{
    set tSC = ##class(CrunchCo.REST.OpenAPI).FromUrlMap("CrunchCo.Test.SampleAPI", "/api/sample", .tSpec)
    do $$$AssertStatusOK(tSC)
    quit:$$$ISERR(tSC)
    do $$$AssertEquals(tSpec.openapi, "3.0.3")
    do $$$AssertEquals(tSpec.servers.%Get(0).url, "/api/sample")
    do $$$AssertEquals(tSpec.components.securitySchemes.basicAuth.scheme, "basic")
    do $$$AssertTrue($isobject(tSpec.paths.%Get("/items/{id}")), "path parameter in OpenAPI form")
    do $$$AssertTrue('$isobject(tSpec.paths.%Get("/old")), "a disabled route is not documented")
    do $$$AssertTrue($isobject(tSpec.paths.%Get("/v2/ping")), "the routes of a forwarded class are documented behind the map prefix")

    set tGet = tSpec.paths.%Get("/items/{id}").get, tPut = tSpec.paths.%Get("/items/{id}").put
    do $$$AssertTrue($isobject(tPut), "both verbs of the route")
    do $$$AssertEquals(tGet.operationId_","_tPut.operationId, "Item_get,Item_put", "unique operation ids")
    do $$$AssertEquals(tGet.summary, "One item")
    set tParams = ""
    set tIter = tGet.parameters.%GetIterator()
    while tIter.%GetNext(, .tParam) {
        set tParams = tParams_$select(tParams = "": "", 1: ",")_tParam.in_":"_tParam.name_$select(tParam.required: "*", 1: "")_":"_tParam.schema.type
    }
    do $$$AssertEquals(tParams, "path:id*:integer,query:verbose*:string,query:format:string", "typed path parameter, documented then detected query parameters")
    do $$$AssertEquals(tGet.responses.%Get("404").description, "No such item")
    do $$$AssertEquals(tGet.responses.%Get("200").description, "OK", "200 when the code sets no success status")
    do $$$AssertTrue(tGet.responses.%Get("200").content.%IsDefined("application/json"), "content type of the class")
    set tPing = tSpec.paths.%Get("/v2/ping").get
    do $$$AssertEquals(tPing.responses.%Get("201").description, "Created", "status set as a string")
    do $$$AssertTrue('tPing.responses.%IsDefined("200"), "no 200 when the code sets a success status")
    do $$$AssertEquals(tPing.tags.%Get(0), "CrunchCo.Test.SampleAPIv2")
}

Method TestCrunchCoApi()
{
    set tSC = ##class(CrunchCo.REST.OpenAPI).FromUrlMap("CrunchCo.API.Dispatch", "/api/crunchco", .tSpec)
    do $$$AssertStatusOK(tSC)
    quit:$$$ISERR(tSC)
    do $$$AssertEquals(tSpec.info.title, "CrunchCo Monday Morning REST API")
    do $$$AssertEquals(tSpec.info.version, "1.0.0")
    set tCount = 0, tIter = tSpec.paths.%GetIterator()
    while tIter.%GetNext() { set tCount = tCount + 1 }
    do $$$AssertEquals(tCount, 7, "every route of the UrlMap")
    set tOp = tSpec.paths.%Get("/v1/lots/next-expiring").get
    do $$$AssertEquals(tOp.parameters.%Get(0).name, "item")
    do $$$AssertTrue(tOp.parameters.%Get(0).required)
    do $$$AssertEquals(tOp.parameters.%Size(), 4)
    for tCode = 200, 400, 404 do $$$AssertTrue(tOp.responses.%IsDefined(tCode), "response "_tCode)
    set tPath = tSpec.paths.%Get("/v1/lots")
    do $$$AssertTrue($isobject(tPath), "GET /v1/lots")
    quit:'$isobject(tPath)
    set tOp = tPath.get
    do $$$AssertEquals(tOp.parameters.%Get(0).name, "item")
    do $$$AssertEquals(tOp.parameters.%Size(), 4)
}

Method TestSavedApplicationList()
{
    // The tests run with %All: the read succeeds and is saved for users who cannot read %SYS
    set tSC = ##class(CrunchCo.REST.OpenAPI).Applications(.tApps)
    do $$$AssertStatusOK(tSC)
    quit:$$$ISERR(tSC)
    set tFound = 0, tIter = tApps.%GetIterator()
    while tIter.%GetNext(, .tApp) { set:tApp.name="/api/crunchco" tFound = 1 }
    do $$$AssertTrue(tFound, "/api/crunchco is a REST application of the namespace")
    set tSaved = ##class(%DynamicArray).%FromJSON($get(^CrunchCo.Docs("apps", $zconvert($namespace, "U")), "[]"))
    do $$$AssertEquals(tSaved.%Size(), tApps.%Size(), "list saved in ^CrunchCo.Docs")
}

Method TestSpecFirst()
{
    // SCO's data API is spec-first: its own specification, served at the web application
    set tSpecClass = ##class(CrunchCo.REST.OpenAPI).SpecClass("datamodelAPI.disp")
    do $$$AssertEquals(tSpecClass, "datamodelAPI.spec")
    do $$$AssertEquals(##class(CrunchCo.REST.OpenAPI).SpecClass("CrunchCo.API.Dispatch"), "", "code-first")
    quit:tSpecClass=""
    set tSC = ##class(CrunchCo.REST.OpenAPI).FromSpecClass(tSpecClass, "/api/SC/scdata/v1", .tSpec)
    do $$$AssertStatusOK(tSC)
    quit:$$$ISERR(tSC)
    do $$$AssertEquals(tSpec.basePath, "/api/SC/scdata/v1", "no {$namespace} placeholder left")
    do $$$AssertTrue('tSpec.%IsDefined("schemes"), "the page's own scheme is used")
    do $$$AssertEquals(tSpec.securityDefinitions.basicAuth.type, "basic")
}

}
