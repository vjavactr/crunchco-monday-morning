/// Task 4 - revenue by basket. One fact = one sales order line (SC.Data.SalesOrderLine).
Class CrunchCo.BI.SalesLineCube Extends %DeepSee.CubeDefinition [ DependsOn = CrunchCo.BI.CubeUtil ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee"
      name="CrunchCoSalesLines" displayName="CrunchCo Sales Lines"
      sourceClass="SC.Data.SalesOrderLine" countMeasureName="%COUNT" defaultListing="Lines">

  <dimension name="product" displayName="Basket" type="data">
    <hierarchy name="H1">
      <level name="family" displayName="Family"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).ProductFamily(%source.productId)" nullReplacement="Unknown"/>
      <level name="name" displayName="Basket"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).ProductName(%source.productId)" nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>

  <dimension name="lineStatus" displayName="Line status" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status" sourceProperty="status" nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>

  <dimension name="orderPlacedDate" displayName="Order placed date" type="time"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).SalesOrderPlacedDate(%source.salesOrderId)">
    <hierarchy name="H1">
      <level name="Year" timeFunction="Year"/>
      <level name="Month" timeFunction="MonthYear"/>
      <level name="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>

  <measure name="revenue" displayName="Revenue" sourceProperty="value" aggregate="SUM" type="number"/>
  <measure name="quantity" displayName="Quantity" sourceProperty="quantity" aggregate="SUM" type="number"/>

  <listing name="Lines" fieldList="uid,salesOrderId,lineNumber,productId,quantity,value,valueCurrency"/>
</cube>
}

}
