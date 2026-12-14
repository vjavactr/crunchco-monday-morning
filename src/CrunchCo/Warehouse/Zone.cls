/// A zone of a CrunchCo warehouse (our dataset, dataset-crunchco/zones.csv), with the model learnt
/// from its sensors by CrunchCo.Warehouse.ZoneModel (Embedded Python):
/// <pre>
/// vapor zone (hPa) = VaporIntercept + VaporSlope x vapor outdoor
/// temperature zone (C) = TempIntercept + TempSlope x temperature outdoor
/// </pre>
/// The zone is also an SCO location (SC_Data.Location, uid = ZoneId) and the lots stored in it have
/// SC_Data.ProductInventory.locationNumber = ZoneId.
Class CrunchCo.Warehouse.Zone Extends %Persistent
{

/// SCO location uid of the zone, e.g. LOC-WARE-001-DOCK
Property ZoneId As %String(MAXLEN = 64) [ Required ];

Property Name As %String(MAXLEN = 128);

/// SCO location uid of the warehouse
Property ParentLocation As %String(MAXLEN = 64);

/// Next to the dock doors or other openings
Property DraftExposed As %Boolean;

Property SensorId As %String(MAXLEN = 64);

Property VaporIntercept As %Numeric(SCALE = 3);

Property VaporSlope As %Numeric(SCALE = 4);

/// Share of the zone vapor variance explained by the outdoor vapor (0 to 1)
Property VaporR2 As %Numeric(SCALE = 3);

Property TempIntercept As %Numeric(SCALE = 2);

Property TempSlope As %Numeric(SCALE = 4);

Property TempR2 As %Numeric(SCALE = 3);

/// Hourly readings used for the fit
Property Samples As %Integer;

Property FittedAt As %TimeStamp;

Index ZoneIdIdx On ZoneId [ Unique ];

Index ParentIdx On ParentLocation;

/// The model as a %DynamicObject for CrunchCo.Weather.HumidityRule, "" when the zone is not fitted yet.
Method Model() As %DynamicObject
{
    quit:..FittedAt="" ""
    quit {
        "vaporIntercept": (+..VaporIntercept), "vaporSlope": (+..VaporSlope), "vaporR2": (+..VaporR2),
        "tempIntercept": (+..TempIntercept), "tempSlope": (+..TempSlope), "tempR2": (+..TempR2),
        "samples": (+..Samples), "fittedAt": (..FittedAt)
    }
}

}
