/// Task 4 - store orders delivered late. One fact = one sales order (SC.Data.SalesOrder).
/// <p>Late = delivered (order Closed, latest shipment arrival) or still not delivered at the end of
/// the as-of day, more than 24 h after the committed delivery date. Orders not due yet are
/// "Pending". The requested date gives the customer's view. The packing plan dimensions come from
/// the last planning run (CrunchCo.Planning.Service), so build the cube after it.</p>
Class CrunchCo.BI.SalesOrderCube Extends %DeepSee.CubeDefinition [ DependsOn = CrunchCo.BI.CubeUtil ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee"
      name="CrunchCoSalesOrders" displayName="CrunchCo Store Orders"
      sourceClass="SC.Data.SalesOrder" countMeasureName="%COUNT" defaultListing="Orders">

  <dimension name="customer" displayName="Store" type="data">
    <hierarchy name="H1">
      <level name="name" displayName="Store"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).CustomerName(%source.customerId)" nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>

  <dimension name="orderStatus" displayName="Order status" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status" sourceProperty="orderStatus" nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>

  <dimension name="deliveryVsCommitted" displayName="Delivery vs committed date" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).SalesOrderHoursLate(%source.uid,%source.orderStatus,%source.committedDeliveryDate)"
             rangeExpression="(,24]:OnTime;(24,):Late;" nullReplacement="Pending"/>
    </hierarchy>
  </dimension>

  <dimension name="deliveryVsRequested" displayName="Delivery vs requested date" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).SalesOrderHoursLate(%source.uid,%source.orderStatus,%source.requestedDeliveryDate)"
             rangeExpression="(,24]:OnTime;(24,):Late;" nullReplacement="Pending"/>
    </hierarchy>
  </dimension>

  <dimension name="evaluated" displayName="Evaluated" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="Evaluated"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).SalesOrderEvaluated(%source.uid,%source.orderStatus,%source.committedDeliveryDate)"/>
    </hierarchy>
  </dimension>

  <dimension name="delivered" displayName="Delivered" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="Delivered"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).SalesOrderDelivered(%source.orderStatus)"/>
    </hierarchy>
  </dimension>

  <dimension name="missingItems" displayName="Missing items" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="Missing items"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).MissingItemLines(%source.uid)"
             rangeExpression="[0,0]:Complete;[1,):MissingItem;"/>
    </hierarchy>
  </dimension>

  <dimension name="packingRisk" displayName="Packing plan" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).PackingRisk(%source.uid)"/>
    </hierarchy>
  </dimension>

  <dimension name="packingAtRisk" displayName="Packing at risk" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="At risk"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).PackingAtRisk(%source.uid)"/>
    </hierarchy>
  </dimension>

  <dimension name="committedDate" displayName="Committed delivery date" sourceProperty="committedDeliveryDate" type="time">
    <hierarchy name="H1">
      <level name="Year" timeFunction="Year"/>
      <level name="Month" timeFunction="MonthYear"/>
      <level name="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>

  <measure name="orderValue" displayName="Order value" sourceProperty="orderValue" aggregate="SUM" type="number"/>
  <measure name="hoursLate" displayName="Average hours late"
           sourceExpression="##class(CrunchCo.BI.CubeUtil).SalesOrderHoursLate(%source.uid,%source.orderStatus,%source.committedDeliveryDate)"
           aggregate="AVG" type="number"/>

  <listing name="Orders" fieldList="uid,customerId,orderStatus,orderPlacedDate,requestedDeliveryDate,committedDeliveryDate,orderValue"/>
</cube>
}

}
