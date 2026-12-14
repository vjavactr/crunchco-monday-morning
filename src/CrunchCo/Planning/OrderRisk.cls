/// Result of the last planning run for one store order (CrunchCo.Planning.Service.Run).
/// Read by the CrunchCoSalesOrders cube, so that the CrunchCoOrdersAtRisk KPI and its SCO issues
/// follow the plan.
Class CrunchCo.Planning.OrderRisk Extends %Persistent
{

Property OrderId As %String(MAXLEN = 64) [ Required ];

/// onTime, late or noSupply
Property Status As %String(VALUELIST = ",onTime,late,noSupply") [ Required ];

Property ShipDate As %Date;

/// Earliest day the order can be packed, empty when no supply is planned
Property PackDate As %Date;

Property DaysLate As %Integer;

/// Comma-separated components short on the ship date
Property Blocking As %String(MAXLEN = 500);

Property RunAt As %TimeStamp;

Index OrderIdIdx On OrderId [ Unique ];

}
