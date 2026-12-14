/// Class the <class>CrunchCo.Test.SampleAPI</class> map forwards /v2 to.
Class CrunchCo.Test.SampleAPIv2 Extends %CSP.REST
{

Parameter CONTENTTYPE = "application/json";

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
  <Route Url="/ping" Method="GET" Call="Ping"/>
</Routes>
}

ClassMethod Ping() As %Status
{
    set %response.Status = "201 Created"
    quit $$$OK
}

}
