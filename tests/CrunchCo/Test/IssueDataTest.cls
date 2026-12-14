/// Compact humidity issue data: must always fit SC.Data.Issue.issueData (512 characters).
Class CrunchCo.Test.IssueDataTest Extends %UnitTest.TestCase
{

Method Assessment() As %DynamicObject
{
    quit { "level": "HIGH", "currentHumidity": 79, "maxForecastHumidity": 93, "maxForecastAt": "2026-12-12 05:00:00",
           "forecastHoursAboveHigh": 15, "thresholds": { "highPct": 85 } }
}

Method Lots(pCount As %Integer) As %DynamicArray
{
    set tLots = []
    for i = 1:1:pCount {
        do tLots.%Push({ "lotId": ("LOT-"_i), "item": ("PART00"_(i # 6 + 1)), "category": ($select(i # 2: "Cookies", 1: "Candy")),
                         "availableQuantity": (100 * i), "expirationDate": "2027-01-15" })
    }
    quit tLots
}

Method TestFitsWithManyLots()
{
    set tJSON = ##class(CrunchCo.Issue.IssueService).CompactHumidityData(..Assessment(), ..Lots(44), 512)
    do $$$AssertTrue($length(tJSON) <= 512, "length "_$length(tJSON)_" <= 512")
    set tData = ##class(%DynamicObject).%FromJSON(tJSON)
    do $$$AssertEquals(tData.exposedLots, 44)
    do $$$AssertEquals(tData.exposedQuantity, 99000, "sum of 100 x (1..44)")
    do $$$AssertEquals(tData.quantityByCategory.Cookies + tData.quantityByCategory.Candy, 99000)
    do $$$AssertTrue(tData.firstLots.%Size() > 0, "keeps the first lots that fit")
    do $$$AssertTrue(tData.firstLots.%Size() < 44, "drops the lots that do not fit")
}

Method TestKeepsAllLotsWhenFew()
{
    set tData = ##class(%DynamicObject).%FromJSON(##class(CrunchCo.Issue.IssueService).CompactHumidityData(..Assessment(), ..Lots(2), 512))
    do $$$AssertEquals(tData.firstLots.%Size(), 2)
    do $$$AssertEquals(tData.humidHours, 15)
}

}
