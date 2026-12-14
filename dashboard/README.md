# Warehouse dashboards (task 4)

Two views over the same SCO Business KPIs.

## Monday Morning page

`http://localhost:52773/crunchco/index.html`, files in [../web](../web). Built for Sam: today's
actions first, then the key figures, then one section per topic (humidity, packing plan, stock,
suppliers, store orders) with a chart and the list to act on. Data from `GET /api/crunchco/v1/briefing`
(`CrunchCo.UI.Briefing`), KPI values from SCO's KPI REST API.

Charts follow one set of rules: one hue for single-series charts (validated for light and dark
surfaces), ranked bars with the value at the tip, a 2 px line with a 10 percent area wash for the
humidity forecast, thresholds and targets as labelled hairlines, a hover tooltip on every mark and
a table view for every chart. Status always comes as an icon plus a label (On track, Watch,
Act now), never as color alone.

## SCO Workbench dashboard

[workbench-layout.json](workbench-layout.json) is the body of `PUT /api/dashboard/layout` of the SCO
Workbench; `scripts/install-workbench.sh` loads it. 14 tiles, read top to bottom:

1. Today's alerts: late store orders not delivered, store orders that cannot be packed on time,
   late supply shipments in transit, humid hours ahead.
2. Suppliers: on-time rate by supplier, overall on-time rate.
3. Store orders: revenue by basket, store orders on time.
4. Stock and humidity: stock expiring within 3 weeks by category, expired lots, expiring rate,
   orders with a missing item, humidity now in the most exposed zone.
5. The SCO issue list.

The Workbench picks the chart type of each KPI tile (a bullet bar with the threshold bands for a
count, a ring for a percentage, bars for a KPI expanded by a dimension); a click on a tile shows
the KPI health and opens its issues. The Workbench keeps a single dashboard per installation.
