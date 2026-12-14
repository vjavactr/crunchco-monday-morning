/// KPI status from thresholds, the same bands as the SCO Workbench.
Class CrunchCo.Test.KpiStatusTest Extends %UnitTest.TestCase
{

Method TestHigherIsBetter()
{
    // watching 85, warning 75: on-time rates
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(90, 85, 75), "ok")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(85, 85, 75), "watching", "the watching threshold itself is watching")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(80, 85, 75), "watching")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(72.8, 85, 75), "warning")
}

Method TestLowerIsBetter()
{
    // watching 0, warning 10: late shipments
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(0, 0, 10), "ok")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(4, 0, 10), "watching")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(10, 0, 10), "watching")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(22, 0, 10), "warning")
}

Method TestWithoutThresholds()
{
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(361968, "", ""), "")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status("", 85, 75), "")
    do $$$AssertEquals(##class(CrunchCo.UI.KpiReader).Status(50, 20, 20), "", "equal thresholds give no band")
}

}
