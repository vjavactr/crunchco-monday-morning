# Business KPI definitions

Each `*.json` file is one SCO Business KPI, in the body format of the SCO KPI REST API
(`POST /api/SC/scbi/v1/kpi/definitions`). `scripts/deploy-kpis.sh` creates each one, or updates it
if it already exists. The file name must match the KPI `name`.

| KPI | Cube | Value | Thresholds (watching / warning) | Raises issues |
|---|---|---|---|---|
| CrunchCoSupplierOnTimeRate | CrunchCoSupplierDelivery | percentage of due shipments delivered within 24 h of the committed time | 85 / 75 (higher is better) | no |
| CrunchCoLateShipmentsInTransit | CrunchCoSupplierDelivery | count of shipments more than 24 h late and not arrived yet | 0 / 10 | yes, one per shipment, severity 2 |
| CrunchCoInventoryExpiringSoon | CrunchCoInventoryExpiry | percentage of available quantity expiring within 21 days | 20 / 35 | no |
| CrunchCoExpiredStock | CrunchCoInventoryExpiry | count of expired lots still in stock | 0 / 5 | yes, one per lot, severity 3 |
| CrunchCoLateSalesOrders | CrunchCoSalesOrders | count of store orders more than 24 h past their committed delivery date and not delivered | 0 / 20 | no |
| CrunchCoSalesOnTimeRate | CrunchCoSalesOrders | percentage of due store orders delivered within 24 h of the committed date | 85 / 75 (higher is better) | no |
| CrunchCoOrdersMissingItems | CrunchCoSalesOrders | count of store orders with a shipment line shipped with quantity 0 | 0 / 100 | no |
| CrunchCoOrdersAtRisk | CrunchCoSalesOrders | count of open store orders that cannot be packed on their committed ship date (packing plan) | 0 / 10 | yes, one per order, severity 2 |
| CrunchCoRevenue | CrunchCoSalesLines | value of the active store order lines, by basket, family or month | none | no |
| CrunchCoWarehouseHumidityNow | CrunchCoHumidity | humidity now in the most exposed zone holding sensitive lots (zone sensor), percent | 60 / 65 | no |
| CrunchCoWarehouseHumidityHigh | CrunchCoHumidity | forecast hours at 65 percent or more in the most exposed zone (zone sensor models) in the next 48 h | 0 / 5 | raised by the humidity process (one per zone, severity 2) |

Values on the contest dataset (as of 2026-12-11): on-time rate 73 percent (71 to 79 by supplier),
22 late shipments in transit, 53 percent of the stock expiring within 3 weeks, 8 expired lots.
Humidity with the storm scenario of the weather mock: 50.7 percent now at the dock doors, 12 humid hours ahead.
Packing plan: 10 of 504 open store orders cannot be packed on their ship date (candy canes).
Store orders: 89 late and not delivered, 66.2 percent on time, 380 with a missing item, revenue 361,968 dollars.

The humidity issues are raised by `CrunchCo.Interop.HumidityAlertProcess`, not by SCO's KPI task:
the readings live in an application table (`CrunchCo.Weather.Reading`), not in an SCO data object,
so SCO cannot list them as impacted records. The issues use the KPI name as `triggerObjectId`, so
they are grouped with the KPI in Issue Management.

How SCO handles them (checked on SCO 2026.1-1.7.3):

- Percentages are returned from 0 to 100, rounded **up** to an integer (192 of 270 = 71.1 percent
  comes back as 72), with the numerator and the denominator in `details`; the Monday Morning page
  recomputes the exact value from them (`GET /api/SC/scbi/v1/kpi/values/{name}?expandDimension={dimension}`).
- Threshold direction comes from their order: warning below watching means higher is better.
- For `issueKpi` KPIs, SCO itself creates one issue per impacted record (`triggerType` KPI,
  `triggerObjectId` the KPI name, `impactedObjectType` the baseObject).
- A condition accepts only one member key; several conditions are combined with AND. The cubes
  therefore expose helper members such as `[evaluated].[H1].[flag].&[Yes]` and
  `[arrived].[H1].[flag].&[No]`.

Not built on purpose: an "in full" rate. On this dataset every delivered purchase order line was
received in full (2465 out of 2465), so the rate would be 100 percent everywhere. The open
quantities are covered by `GET /api/crunchco/v1/supply/late` instead.
