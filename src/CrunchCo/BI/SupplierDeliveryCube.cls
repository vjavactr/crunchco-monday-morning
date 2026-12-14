/// Task 1 - supplier on-time delivery. One fact = one supply shipment (SC.Data.SupplyShipment).
/// <p>Late = arrived, or still in transit at the end of the as-of day, more than 24 h after the
/// committed time of arrival. Shipments not due yet are "Pending" and excluded from the rate
/// through the <i>evaluated</i> dimension. The <i>arrived</i> dimension isolates late shipments
/// still in transit, the ones that can still block baskets.</p>
Class CrunchCo.BI.SupplierDeliveryCube Extends %DeepSee.CubeDefinition [ DependsOn = CrunchCo.BI.CubeUtil ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee"
      name="CrunchCoSupplierDelivery" displayName="CrunchCo Supplier Delivery"
      sourceClass="SC.Data.SupplyShipment" countMeasureName="%COUNT" defaultListing="Shipments">

  <dimension name="supplier" displayName="Supplier" type="data">
    <hierarchy name="H1">
      <level name="name" displayName="Supplier"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).SupplierName(%source.supplierId)"
             nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>

  <dimension name="deliveryVsCommitted" displayName="Delivery vs committed date" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).HoursLate(%source.committedTimeOfArrival,%source.actualTimeOfArrival)"
             rangeExpression="(,24]:OnTime;(24,):Late;" nullReplacement="Pending"/>
    </hierarchy>
  </dimension>

  <dimension name="deliveryVsRequested" displayName="Delivery vs requested date" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).HoursLate(%source.requestedTimeOfArrival,%source.actualTimeOfArrival)"
             rangeExpression="(,24]:OnTime;(24,):Late;" nullReplacement="Pending"/>
    </hierarchy>
  </dimension>

  <dimension name="evaluated" displayName="Evaluated" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="Evaluated"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).IsEvaluated(%source.committedTimeOfArrival,%source.actualTimeOfArrival)"/>
    </hierarchy>
  </dimension>

  <dimension name="arrived" displayName="Arrived" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="Arrived"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).IsArrived(%source.actualTimeOfArrival)"/>
    </hierarchy>
  </dimension>

  <dimension name="committedDate" displayName="Committed arrival date" sourceProperty="committedTimeOfArrival" type="time">
    <hierarchy name="H1">
      <level name="Year" timeFunction="Year"/>
      <level name="Month" timeFunction="MonthYear"/>
      <level name="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>

  <measure name="hoursLate" displayName="Average hours late"
           sourceExpression="##class(CrunchCo.BI.CubeUtil).HoursLate(%source.committedTimeOfArrival,%source.actualTimeOfArrival)"
           aggregate="AVG" type="number"/>

  <listing name="Shipments" fieldList="uid,supplierId,committedTimeOfArrival,actualTimeOfArrival"/>
</cube>
}

}
