/// Task 2 for BI tools: one row per lot in stock (SC_Data.ProductInventory) with its product, its
/// warehouse zone and its expiry status at the as-of date, as in the CrunchCoInventoryExpiry cube.
/// FEFO order = ExpirationDate ascending among the lots with DaysToExpiry above MinShelfLifeDays.
Class CrunchCo.Views.InventoryLot [ ClassType = view, CompileAfter = CrunchCo.Views.Fn, DdlAllowed, Owner = {_SYSTEM}, Not ProcedureBlock, SqlTableName = InventoryLot, ViewQuery = {
SELECT i.uid AS InventoryId,
       i.lotNumber AS LotNumber,
       i.productId AS ProductId,
       COALESCE(p.name, i.productId) AS Product,
       p.productCategory AS Category,
       p.productFamily AS Family,
       i.siteLocationId AS SiteId,
       i.locationNumber AS ZoneId,
       COALESCE(z.Name, i.locationNumber) AS Zone,
       i.quantity AS Quantity,
       i.quantityReserved AS Reserved,
       i.quantity - COALESCE(i.quantityReserved, 0) AS Available,
       i.inventoryValue AS InventoryValue,
       CAST(i.expirationDate AS DATE) AS ExpirationDate,
       CrunchCo_Views.DaysToExpiry(i.expirationDate) AS DaysToExpiry,
       CrunchCo_Views.ExpiryStatus(i.expirationDate) AS ExpiryStatus,
       CrunchCo_Views.HumiditySensitive(p.productCategory) AS HumiditySensitive
FROM SC_Data.ProductInventory i
LEFT JOIN SC_Data.Product p ON p.uid = i.productId
LEFT JOIN CrunchCo_Warehouse.Zone z ON z.ZoneId = i.locationNumber
} ]
{

}
