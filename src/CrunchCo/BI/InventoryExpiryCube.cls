/// Tasks 2 and 4 - inventory freshness. One fact = one lot (SC.Data.ProductInventory).
/// <p>Expiry status is computed against the as-of date. The 21-day bucket matches
/// MinShelfLifeDays in CrunchCo.Util.Config (lots the FEFO API refuses to ship).</p>
Class CrunchCo.BI.InventoryExpiryCube Extends %DeepSee.CubeDefinition [ DependsOn = CrunchCo.BI.CubeUtil ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube xmlns="http://www.intersystems.com/deepsee"
      name="CrunchCoInventoryExpiry" displayName="CrunchCo Inventory Expiry"
      sourceClass="SC.Data.ProductInventory" countMeasureName="%COUNT" defaultListing="Lots">

  <dimension name="expiryStatus" displayName="Expiry status" type="data">
    <hierarchy name="H1">
      <level name="status" displayName="Status"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).DaysToExpiry(%source.expirationDate)"
             rangeExpression="(,0]:Expired;(0,21]:ExpiringSoon;(21,):Good;" nullReplacement="NoExpiry"/>
    </hierarchy>
  </dimension>

  <dimension name="inStock" displayName="In stock" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="In stock"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).InStock(%source.quantity,%source.quantityReserved)"/>
    </hierarchy>
  </dimension>

  <dimension name="product" displayName="Product" type="data">
    <hierarchy name="H1">
      <level name="category" displayName="Category"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).ProductCategory(%source.productId)"
             nullReplacement="Unknown"/>
      <level name="name" displayName="Product"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).ProductName(%source.productId)"
             nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>

  <dimension name="humiditySensitive" displayName="Humidity sensitive" type="data">
    <hierarchy name="H1">
      <level name="flag" displayName="Humidity sensitive"
             sourceExpression="##class(CrunchCo.BI.CubeUtil).HumiditySensitive(%source.productId)"/>
    </hierarchy>
  </dimension>

  <dimension name="expirationDate" displayName="Expiration date" sourceProperty="expirationDate" type="time">
    <hierarchy name="H1">
      <level name="Year" timeFunction="Year"/>
      <level name="Month" timeFunction="MonthYear"/>
      <level name="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>

  <measure name="quantity" displayName="Quantity" sourceProperty="quantity" aggregate="SUM" type="number"/>
  <measure name="availableQuantity" displayName="Available quantity"
           sourceExpression="%source.quantity-%source.quantityReserved" aggregate="SUM" type="number"/>

  <listing name="Lots" fieldList="uid,productId,siteLocationId,quantity,quantityReserved,expirationDate"/>
</cube>
}

}
