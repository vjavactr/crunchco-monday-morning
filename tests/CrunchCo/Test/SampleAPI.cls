/// Sample REST dispatch class for <class>CrunchCo.Test.OpenAPITest</class>: a path parameter, one
/// method behind two verbs, a map to another class. Never published as a web application.
Class CrunchCo.Test.SampleAPI Extends %CSP.REST
{

Parameter CONTENTTYPE = "application/json";

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
  <Route Url="/items/:id" Method="GET,PUT" Call="Item"/>
  <Route Url="/old" Method="GET" Call="Old" Disabled="true"/>
  <Map Prefix="/v2" Forward="CrunchCo.Test.SampleAPIv2"/>
</Routes>
}

/// One item. Read or replaced.
/// @query verbose required 1 adds the history
/// @response 404 No such item
ClassMethod Item(pId As %Integer) As %Status
{
    set tVerbose = $get(%request.Data("verbose", 1))
    set tFormat = %request.Get("format")
    set:pId>100 %response.Status = ..#HTTP404NOTFOUND
    quit $$$OK
}

ClassMethod Old() As %Status
{
    quit $$$OK
}

}
