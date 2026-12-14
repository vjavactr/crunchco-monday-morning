/// Zone models fitted in Embedded Python (CrunchCo.Warehouse.ZoneModel.FitPairs), on pairs built
/// from known coefficients. No database access.
Class CrunchCo.Test.ZoneModelTest Extends %UnitTest.TestCase
{

/// Saturation vapor pressure (hPa), same Magnus formula as the model
Method Es(pT As %Numeric) As %Numeric
{
    quit ##class(CrunchCo.Weather.HumidityRule).SaturationPressure(pT)
}

/// pCount pairs where vapor zone = 1.0 + 0.5 x vapor outdoor and temp zone = pT0 + pT1 x temp outdoor
Method Pairs(pCount As %Integer, pT0 As %Numeric = 10, pT1 As %Numeric = 0.3) As %DynamicArray
{
    set tOut = []
    for i = 0:1:pCount - 1 {
        set tTempOut = -5 + (i * 0.4), tRHOut = 60 + ((i * 7) # 30)
        set tVaporZone = 1.0 + (0.5 * tRHOut / 100 * ..Es(tTempOut))
        set tTempZone = pT0 + (pT1 * tTempOut)
        do tOut.%Push([ (tTempOut), (tRHOut), (tTempZone), (100 * tVaporZone / ..Es(tTempZone)) ])
    }
    quit tOut
}

Method TestRecoversTheCoefficients()
{
    set tPairs = { "Z1": (..Pairs(48)) }
    set tModels = ##class(%DynamicObject).%FromJSON(##class(CrunchCo.Warehouse.ZoneModel).FitPairs(tPairs.%ToJSON()))
    set tModel = tModels.Z1
    do $$$AssertTrue($zabs(tModel.vaporIntercept - 1.0) < 0.01, "vapor intercept "_tModel.vaporIntercept)
    do $$$AssertTrue($zabs(tModel.vaporSlope - 0.5) < 0.001, "vapor slope "_tModel.vaporSlope)
    do $$$AssertTrue(tModel.vaporR2 > 0.999, "vapor R2 "_tModel.vaporR2)
    do $$$AssertTrue($zabs(tModel.tempIntercept - 10) < 0.01, "temp intercept "_tModel.tempIntercept)
    do $$$AssertTrue($zabs(tModel.tempSlope - 0.3) < 0.001, "temp slope "_tModel.tempSlope)
    do $$$AssertEquals(tModel.samples, 48)
}

Method TestLeavesOutZonesWithTooFewHours()
{
    set tPairs = { "SHORT": (..Pairs(10)), "LONG": (..Pairs(30)) }
    set tModels = ##class(%DynamicObject).%FromJSON(##class(CrunchCo.Warehouse.ZoneModel).FitPairs(tPairs.%ToJSON()))
    do $$$AssertNotTrue(tModels.%IsDefined("SHORT"), "fewer than 24 hours: no model")
    do $$$AssertTrue(tModels.%IsDefined("LONG"))
}

Method TestRegulatedRoomHasNoTemperatureCorrelation()
{
    // A perfectly regulated room: constant temperature, the correlation is undefined
    set tPairs = { "COOL": (..Pairs(30, 13, 0)) }
    set tModel = ##class(%DynamicObject).%FromJSON(##class(CrunchCo.Warehouse.ZoneModel).FitPairs(tPairs.%ToJSON())).COOL
    do $$$AssertEquals(tModel.tempR2, 0)
    do $$$AssertTrue($zabs(tModel.tempIntercept - 13) < 0.01)
}

}
