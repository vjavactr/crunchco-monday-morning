/// Interactive API documentation for every REST application of the namespace
/// (InterSystems Ideas DPI-I-767, "Automatically Expose Interactive API Documentation").
/// The OpenAPI document of a web application is built when it is asked for, from its dispatch
/// class, so it always follows the class: nothing to write, generate or deploy.
/// <ul>
/// <li>Spec-first applications (a <var>package</var>.spec class with an OpenAPI XData block, as SCO's
/// own APIs): that specification, with its base path set to the web application.</li>
/// <li>Code-first applications (a %CSP.REST subclass and its UrlMap): an OpenAPI 3.0 document built
/// from the routes and maps of the UrlMap (forwarded classes included), the class and method
/// comments, the path parameters (<code>:name</code> in a route), and the query parameters and HTTP
/// status codes found in each method's code (<code>%request.Data("name", 1)</code>,
/// <code>..#HTTP404NOTFOUND</code>). Optional lines in a method comment add what the code cannot
/// tell: <code>@query name [required] description</code> and <code>@response 404 description</code>.</li>
/// </ul>
/// The web application /api/docs (<class>CrunchCo.REST.Docs</class>) serves these documents and the
/// page /crunchco/docs.html shows them with Swagger UI.
Class CrunchCo.REST.OpenAPI
{

/// Forwarded classes followed at most this deep (a map that forwards to itself stops here)
Parameter MAXDEPTH = 5;

/// The enabled REST applications (web applications with a dispatch class) of the current
/// namespace: name, dispatchClass, kind (spec-first or code-first), title.
/// Reading the web applications needs %All; other users get the list of the last read
/// (<method>ListWebApplications</method>).
ClassMethod Applications(Output pApps As %DynamicArray) As %Status
{
    set tSC = $$$OK, pApps = []
    try {
        set tSC = ..ListWebApplications($namespace, .tList)
        quit:$$$ISERR(tSC)
        set tIter = tList.%GetIterator()
        while tIter.%GetNext(, .tApp) {
            set tSpecClass = ..SpecClass(tApp.dispatchClass)
            set tApp.kind = $select(tSpecClass '= "": "spec-first", 1: "code-first")
            set tApp.title = ..Title(tApp.dispatchClass, tSpecClass, tApp.description)
            do tApp.%Remove("description")
            do pApps.%Push(tApp)
        }
    } catch tEx {
        set tSC = tEx.AsStatus()
    }
    quit tSC
}

/// Web applications of a namespace that have a dispatch class. Reading them in %SYS needs %All
/// (Security.Applications is stored in the security database), so every successful read is kept in
/// ^CrunchCo.Docs("apps", namespace), and a user who cannot read them gets that saved list. The
/// installer reads them once (CrunchCo.Setup.Installer), so the list is there for every user.
ClassMethod ListWebApplications(pNamespace As %String, Output pList As %DynamicArray) As %Status [ Private ]
{
    set tKey = $zconvert(pNamespace, "U")
    set tSC = ..ReadWebApplications(pNamespace, .pList)
    if $$$ISOK(tSC) {
        set ^CrunchCo.Docs("apps", tKey) = pList.%ToJSON()
    } elseif $data(^CrunchCo.Docs("apps", tKey), tJSON) {
        set pList = ##class(%DynamicArray).%FromJSON(tJSON), tSC = $$$OK
    }
    quit tSC
}

/// Web applications of a namespace that have a dispatch class, read in %SYS.
ClassMethod ReadWebApplications(pNamespace As %String, Output pList As %DynamicArray) As %Status [ Private ]
{
    set tSC = $$$OK, pList = []
    try {
        new $namespace
        set $namespace = "%SYS"
        set tRS = ##class(%SQL.Statement).%ExecDirect(, "SELECT Name, DispatchClass, Description FROM Security.Applications WHERE UPPER(NameSpace) = ? AND Enabled = 1 AND DispatchClass IS NOT NULL AND DispatchClass <> '' ORDER BY Name", $zconvert(pNamespace, "U"))
        if tRS.%SQLCODE < 0 {
            set tSC = $$$ERROR($$$SQLError, tRS.%SQLCODE, tRS.%Message)
            quit
        }
        while tRS.%Next(.tSC) {
            do pList.%Push({ "name": (tRS.Name), "dispatchClass": (tRS.DispatchClass), "description": (tRS.Description) })
        }
        quit:$$$ISERR(tSC)
        // A row that cannot be read (<PROTECT> on the security database) ends the loop with an error
        if tRS.%SQLCODE < 0 set tSC = $$$ERROR($$$SQLError, tRS.%SQLCODE, tRS.%Message)
    } catch tEx {
        set tSC = tEx.AsStatus()
    }
    quit tSC
}

/// The OpenAPI document of a REST application of the current namespace, e.g. "/api/crunchco".
/// Error when the name is not one of <method>Applications</method>.
ClassMethod ForApplication(pApp As %String, Output pSpec As %DynamicObject) As %Status
{
    set tSC = $$$OK, pSpec = ""
    try {
        set tSC = ..Applications(.tApps)
        quit:$$$ISERR(tSC)
        set tFound = ""
        set tIter = tApps.%GetIterator()
        while tIter.%GetNext(, .tApp) {
            if tApp.name = pApp set tFound = tApp quit
        }
        if tFound = "" {
            set tSC = $$$ERROR($$$GeneralError, "No REST application "_pApp_" in namespace "_$namespace)
            quit
        }
        set tSpecClass = ..SpecClass(tFound.dispatchClass)
        if tSpecClass '= "" {
            set tSC = ..FromSpecClass(tSpecClass, pApp, .pSpec)
        } else {
            set tSC = ..FromUrlMap(tFound.dispatchClass, pApp, .pSpec)
        }
    } catch tEx {
        set tSC = tEx.AsStatus()
    }
    quit tSC
}

/// The spec class of a spec-first dispatch class (<var>package</var>.disp and <var>package</var>.spec
/// with an OpenAPI XData block), or "" for a code-first class.
ClassMethod SpecClass(pDispatchClass As %String) As %String
{
    quit:$piece(pDispatchClass, ".", *)'="disp" ""
    set tSpec = $piece(pDispatchClass, ".", 1, *-1)_".spec"
    quit $select(##class(%Dictionary.CompiledXData).%ExistsId(tSpec_"||OpenAPI"): tSpec, 1: "")
}

/// The specification of a spec-first application, served at <var>pApp</var>: base path (Swagger 2.0)
/// or server (OpenAPI 3) set to the web application, no fixed host or scheme (the page's own are
/// used), HTTP Basic authentication declared when the specification declares none.
ClassMethod FromSpecClass(pSpecClass As %String, pApp As %String, Output pSpec As %DynamicObject) As %Status
{
    set tSC = $$$OK, pSpec = ""
    try {
        set tXData = ##class(%Dictionary.CompiledXData).%OpenId(pSpecClass_"||OpenAPI")
        set pSpec = ##class(%DynamicObject).%FromJSON(tXData.Data)
        if pSpec.swagger '= "" {
            set pSpec.basePath = pApp
            do pSpec.%Remove("host"), pSpec.%Remove("schemes")
            if ('$isobject(pSpec.securityDefinitions)) || (pSpec.securityDefinitions.%Size() = 0) {
                set pSpec.securityDefinitions = { "basicAuth": { "type": "basic", "description": "IRIS user and password" } }
                set:'$isobject(pSpec.security) pSpec.security = [ { "basicAuth": [] } ]
            }
        } else {
            set pSpec.servers = [ { "url": (pApp) } ]
            do ..AddBasicAuth(pSpec)
        }
    } catch tEx {
        set tSC = tEx.AsStatus()
    }
    quit tSC
}

/// OpenAPI 3.0 document of a code-first %CSP.REST class served at <var>pApp</var>.
ClassMethod FromUrlMap(pClass As %String, pApp As %String, Output pSpec As %DynamicObject) As %Status
{
    set tSC = $$$OK, pSpec = ""
    try {
        set tDescription = ..ToText(..ClassDescription(pClass))
        set tVersion = $parameter(pClass, "VERSION")
        set pSpec = {
            "openapi": "3.0.3",
            "info": {
                "title": (..Title(pClass, "", "")),
                "version": ($select(tVersion '= "": tVersion, 1: "1.0")),
                "description": (tDescription_$select(tDescription '= "": $char(10, 10), 1: "")_"Generated from the UrlMap of "_pClass_" when this page was loaded.")
            },
            "servers": [ { "url": (pApp) } ],
            "paths": {}
        }
        do ..AddBasicAuth(pSpec)
        set tSC = ..AddRoutes(pClass, "", pSpec.paths, 1)
    } catch tEx {
        set tSC = tEx.AsStatus()
    }
    quit tSC
}

ClassMethod AddBasicAuth(pSpec As %DynamicObject) [ Private ]
{
    set:'$isobject(pSpec.components) pSpec.components = {}
    set:'$isobject(pSpec.components.securitySchemes) pSpec.components.securitySchemes = {}
    if pSpec.components.securitySchemes.%Size() = 0 {
        set pSpec.components.securitySchemes.basicAuth = { "type": "http", "scheme": "basic", "description": "IRIS user and password" }
        set:'$isobject(pSpec.security) pSpec.security = [ { "basicAuth": [] } ]
    }
}

/// Adds the routes of a class's UrlMap to <var>pPaths</var>, behind <var>pPrefix</var>; follows
/// Map elements into their forwarded class.
ClassMethod AddRoutes(pClass As %String, pPrefix As %String, pPaths As %DynamicObject, pDepth As %Integer) As %Status
{
    quit:pDepth>..#MAXDEPTH $$$OK
    set tSC = ##class(%CSP.REST).ParseUrlMap(pClass, .tRoutes)
    quit:$$$ISERR(tSC) tSC
    set i = ""
    for {
        set i = $order(tRoutes(i), 1, tRoute)
        quit:i=""
        set tUrl = pPrefix_$select(tRoute.url = $char(0): "", 1: tRoute.url)
        if tRoute.type = "M" {
            set tSC = ..AddRoutes(tRoute.forward, tUrl, pPaths, pDepth + 1)
            quit:$$$ISERR(tSC)
            continue
        }
        set tPath = ..PathTemplate(tUrl, .tPathParams)
        set tItem = pPaths.%Get(tPath)
        if '$isobject(tItem) {
            set tItem = {}
            do pPaths.%Set(tPath, tItem)
        }
        set tTargetClass = pClass, tMethod = tRoute.call
        if tMethod [ ":" set tTargetClass = $piece(tMethod, ":", 1), tMethod = $piece(tMethod, ":", 2)
        set tVerbCount = 0
        set tVerbs = tRoute.verbs.%GetIterator()
        while tVerbs.%GetNext(, .tVerb) {
            set:(tVerb '= "OPTIONS")&&(tVerb '= "*") tVerbCount = tVerbCount + 1
        }
        set tVerbs = tRoute.verbs.%GetIterator()
        while tVerbs.%GetNext(, .tVerb) {
            continue:(tVerb = "OPTIONS")||(tVerb = "*")
            set tOp = ..Operation(tTargetClass, tMethod, .tPathParams)
            // operation ids must be unique: one method behind several verbs gets one id per verb
            set:tVerbCount>1 tOp.operationId = tOp.operationId_"_"_$zconvert(tVerb, "L")
            do tItem.%Set($zconvert(tVerb, "L"), tOp)
        }
    }
    quit tSC
}

/// "/v1/items/:id" -> "/v1/items/{id}", with pParams = number of path parameters and
/// pParams(n) = name.
ClassMethod PathTemplate(pUrl As %String, Output pParams) As %String
{
    kill pParams
    set pParams = 0, tOut = ""
    for i = 1:1:$length(pUrl, "/") {
        set tSegment = $piece(pUrl, "/", i)
        if $extract(tSegment) = ":" {
            set tSegment = $extract(tSegment, 2, *)
            set pParams($increment(pParams)) = tSegment
            set tSegment = "{"_tSegment_"}"
        }
        set tOut = tOut_$select(i > 1: "/", 1: "")_tSegment
    }
    quit $select(tOut = "": "/", 1: tOut)
}

/// The OpenAPI operation of a route: summary and description from the method comment, path
/// parameters, query parameters and responses from the method code and its @query and @response
/// lines.
ClassMethod Operation(pClass As %String, pMethod As %String, ByRef pPathParams) As %DynamicObject
{
    set tOp = { "operationId": (pMethod), "tags": [ (pClass) ], "parameters": [], "responses": {} }
    set tMethod = ##class(%Dictionary.CompiledMethod).%OpenId(pClass_"||"_pMethod)
    set (tDoc, tCode, tSpec) = ""
    if $isobject(tMethod) {
        set tDoc = tMethod.Description, tSpec = tMethod.FormalSpecParsed
        set tCode = ..MethodCode(pClass, pMethod)
    }
    do ..ParseDoc(tDoc, .tText, .tQueryDoc, .tResponseDoc)
    set tSummary = ..Summary(tText)
    set tOp.summary = $select(tSummary '= "": tSummary, 1: ..Words(pMethod))
    set:tText'=tSummary tOp.description = tText

    // path parameters, typed from the method arguments in the same order
    for i = 1:1:$get(pPathParams) {
        set tType = ..JsonType($listget($listget(tSpec, i), 2))
        do tOp.parameters.%Push({ "name": (pPathParams(i)), "in": "path", "required": true, "schema": { "type": (tType) } })
    }
    // query parameters: the documented ones in their order, then the ones only found in the code
    do ..QueryParams(tCode, .tFound)
    kill tOrdered
    set tName = ""
    for {
        set tName = $order(tQueryDoc(tName), 1, tDocInfo)
        quit:tName=""
        set tOrdered($listget(tDocInfo, 3)) = tName
    }
    set tName = ""
    for {
        set tName = $order(tFound(tName), 1, tPos)
        quit:tName=""
        set:'$data(tQueryDoc(tName)) tOrdered(1000 + tPos) = tName
    }
    set tPos = ""
    for {
        set tPos = $order(tOrdered(tPos), 1, tName)
        quit:tPos=""
        set tParam = { "name": (tName), "in": "query", "required": ($listget($get(tQueryDoc(tName)), 1, 0) = 1), "schema": { "type": "string" } }
        set tParamText = $listget($get(tQueryDoc(tName)), 2)
        set:tParamText'="" tParam.description = tParamText
        do tOp.parameters.%Push(tParam)
    }
    // responses: status codes found in the code and the documented ones, 200 by default
    set tContentType = $parameter(pClass, "CONTENTTYPE")
    do ..StatusCodes(tCode, .tCodes)
    merge tCodes = tResponseDoc
    set tHasSuccess = 0
    set tCodeKey = ""
    for {
        set tCodeKey = $order(tCodes(tCodeKey))
        quit:tCodeKey=""
        set:$extract(tCodeKey)=2 tHasSuccess = 1
    }
    set:'tHasSuccess tCodes(200) = ""
    set tCodeKey = ""
    for {
        set tCodeKey = $order(tCodes(tCodeKey))
        quit:tCodeKey=""
        set tResponseText = $get(tResponseDoc(tCodeKey))
        set tResponse = { "description": ($select(tResponseText '= "": tResponseText, 1: ..Reason(tCodeKey))) }
        if (tContentType '= "") && (tCodeKey '= 204) {
            set tResponse.content = {}
            do tResponse.content.%Set(tContentType, {})
        }
        do tOp.responses.%Set(tCodeKey, tResponse)
    }
    quit tOp
}

/// Source code of a method (inherited methods included).
ClassMethod MethodCode(pClass As %String, pMethod As %String) As %String [ Private ]
{
    set tMethod = ##class(%Dictionary.CompiledMethod).%OpenId(pClass_"||"_pMethod)
    quit:'$isobject(tMethod) ""
    set tOrigin = $select(tMethod.Origin '= "": tMethod.Origin, 1: pClass)
    set tDef = ##class(%Dictionary.MethodDefinition).%OpenId(tOrigin_"||"_pMethod)
    quit:'$isobject(tDef) ""
    set tCode = ""
    do tDef.Implementation.Rewind()
    while 'tDef.Implementation.AtEnd {
        set tCode = tCode_tDef.Implementation.Read(32000)
    }
    quit tCode
}

/// Query parameter names read in the code: pNames(name) = position of first use, pNames = count.
ClassMethod QueryParams(pCode As %String, Output pNames) [ Private ]
{
    kill pNames
    set pNames = 0
    set tMatcher = ##class(%Regex.Matcher).%New("%request\.(?:Data|Get)\(\s*""([^""]+)""", pCode)
    while tMatcher.Locate() {
        set tName = tMatcher.Group(1)
        set:'$data(pNames(tName)) pNames(tName) = $increment(pNames)
    }
}

/// HTTP status codes set in the code (..#HTTP404NOTFOUND, Status = "404 ..."): pCodes(code) = "".
ClassMethod StatusCodes(pCode As %String, Output pCodes) [ Private ]
{
    kill pCodes
    set tMatcher = ##class(%Regex.Matcher).%New("#HTTP([1-5][0-9][0-9])|Status\s*=\s*""([1-5][0-9][0-9])", pCode)
    while tMatcher.Locate() {
        set tCode = tMatcher.Group(1)
        set:tCode="" tCode = tMatcher.Group(2)
        set pCodes(tCode) = ""
    }
}

/// Splits a method comment into its text and its @query / @response lines:
/// pQuery(name) = $listbuild(required, description, position), pResponses(code) = description.
ClassMethod ParseDoc(pDoc As %String, Output pText As %String, Output pQuery, Output pResponses)
{
    kill pQuery, pResponses
    set pText = "", tPosition = 0
    set tLines = $translate(pDoc, $char(13))
    for i = 1:1:$length(tLines, $char(10)) {
        set tLine = $zstrip($piece(tLines, $char(10), i), "<>W")
        set tTag = $zconvert($piece(tLine, " "), "L")
        if tTag = "@query" {
            set tName = $piece(tLine, " ", 2), tRest = $zstrip($piece(tLine, " ", 3, *), "<>W")
            set tRequired = ($zconvert($piece(tRest, " "), "L") = "required")
            set:tRequired tRest = $zstrip($piece(tRest, " ", 2, *), "<>W")
            set:tName'="" pQuery(tName) = $listbuild(tRequired, tRest, $increment(tPosition))
        } elseif tTag = "@response" {
            set tCode = $piece(tLine, " ", 2)
            set:tCode?3N pResponses(tCode) = $zstrip($piece(tLine, " ", 3, *), "<>W")
        } else {
            set pText = pText_$select(pText '= "": $char(10), 1: "")_tLine
        }
    }
    set pText = ..ToText(pText)
}

/// Class comment, or the comment of its first superclass that has one.
ClassMethod ClassDescription(pClass As %String) As %String [ Private ]
{
    set tClass = ##class(%Dictionary.CompiledClass).%OpenId(pClass)
    quit:'$isobject(tClass) ""
    quit tClass.Description
}

/// Title of an application: the spec's info.title, the first sentence of the dispatch class
/// comment, the web application description, or the class name.
ClassMethod Title(pDispatchClass As %String, pSpecClass As %String = "", pAppDescription As %String = "") As %String
{
    if pSpecClass '= "" {
        try {
            set tSpec = ##class(%DynamicObject).%FromJSON(##class(%Dictionary.CompiledXData).%OpenId(pSpecClass_"||OpenAPI").Data)
            return:tSpec.info.title'="" tSpec.info.title
        } catch {
        }
    }
    set tTitle = ..Summary(..ToText(..ClassDescription(pDispatchClass)))
    set:tTitle="" tTitle = pAppDescription
    quit $select(tTitle '= "": tTitle, 1: pDispatchClass)
}

/// First sentence (or first line) of a text; a sentence longer than 80 characters stops at its
/// first ", ", ": " or " (" after the 15th character; at most 120 characters.
ClassMethod Summary(pText As %String) As %String
{
    set tLine = $piece(pText, $char(10))
    set tEnd = $find(tLine, ". ")
    set:tEnd tLine = $extract(tLine, 1, tEnd - 2)
    set:$extract(tLine, *)="." tLine = $extract(tLine, 1, *-1)
    set tLine = $zstrip(tLine, "<>W")
    if $length(tLine) > 80 {
        set tCut = 0
        for tSeparator = ", ", ": ", " (" {
            set tAt = $find(tLine, tSeparator, 16)
            set:tAt&&((tCut = 0)||(tAt < tCut)) tCut = tAt
        }
        set:tCut tLine = $extract(tLine, 1, tCut - 3)
    }
    quit $select($length(tLine) > 120: $extract(tLine, 1, 117)_"...", 1: tLine)
}

/// Class reference comment (HTML) to plain text with Markdown lists and code:
/// &lt;li&gt; -> "- ", &lt;code&gt; -> `...`, other tags dropped, entities decoded.
ClassMethod ToText(pDoc As %String) As %String
{
    set tText = $translate(pDoc, $char(13))
    // a list item on its own comment line does not need one more line break
    for tTag = "<li>", "<LI>" set tText = $replace($replace(tText, $char(10)_tTag, $char(10)_"- "), tTag, $char(10)_"- ")
    for tTag = "</li>", "</LI>" set tText = $replace(tText, tTag, "")
    for tTag = "<br>", "<br/>", "<p>", "</p>", "</ul>", "<ul>" set tText = $replace(tText, tTag, $char(10))
    for tTag = "<code>", "</code>" set tText = $replace(tText, tTag, "`")
    // drop the remaining tags
    set tOut = "", tInTag = 0
    for i = 1:1:$length(tText) {
        set c = $extract(tText, i)
        if c = "<" set tInTag = 1 continue
        if tInTag { set:c=">" tInTag = 0 continue }
        set tOut = tOut_c
    }
    set tOut = $replace($replace($replace($replace(tOut, "&lt;", "<"), "&gt;", ">"), "&quot;", """"), "&amp;", "&")
    // one space between words, no empty lines at both ends, at most one empty line in a row
    set tResult = "", tBlank = 0
    for i = 1:1:$length(tOut, $char(10)) {
        set tLine = $zstrip($piece(tOut, $char(10), i), "<>=W")
        if tLine = "" {
            set:tResult'="" tBlank = 1
            continue
        }
        // a line that does not start a list item continues the previous one
        if (tResult '= "") && 'tBlank && ($extract(tLine, 1, 2) '= "- ") && ($extract(tResult, *) '= $char(10)) {
            set tLast = $piece(tResult, $char(10), *)
            if $extract(tLast, 1, 2) '= "- " {
                set tResult = tResult_" "_tLine
                continue
            }
        }
        set tResult = tResult_$select(tResult = "": "", tBlank: $char(10, 10), 1: $char(10))_tLine
        set tBlank = 0
    }
    quit tResult
}

/// JSON schema type of an ObjectScript argument type.
ClassMethod JsonType(pType As %String) As %String [ Private ]
{
    set tType = $zconvert($piece(pType, ".", *), "L")
    quit:$listfind($listbuild("%integer", "integer", "%smallint", "%bigint", "%tinyint"), tType) "integer"
    quit:$listfind($listbuild("%numeric", "numeric", "%decimal", "%double", "%float", "%currency"), tType) "number"
    quit:$listfind($listbuild("%boolean", "boolean"), tType) "boolean"
    quit "string"
}

/// "NextExpiringLot" -> "Next expiring lot"
ClassMethod Words(pName As %String) As %String
{
    set tOut = ""
    for i = 1:1:$length(pName) {
        set c = $extract(pName, i)
        if (i > 1) && (c?1U) && ($extract(pName, i - 1)?1L) set tOut = tOut_" "_$zconvert(c, "L") continue
        set tOut = tOut_c
    }
    quit tOut
}

/// Reason phrase of an HTTP status code.
ClassMethod Reason(pCode As %String) As %String
{
    quit $case(pCode,
        200: "OK", 201: "Created", 202: "Accepted", 204: "No Content",
        400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found",
        405: "Method Not Allowed", 406: "Not Acceptable", 409: "Conflict", 415: "Unsupported Media Type",
        422: "Unprocessable Entity", 500: "Internal Server Error", 501: "Not Implemented",
        503: "Service Unavailable", : "HTTP "_pCode)
}

}
