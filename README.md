# ![CrunchCo Monday Morning: the warehouse manager's first screen, today's actions, built on InterSystems Supply Chain Orchestrator](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/images/banner.jpg)

**TL;DR** - The screen Sam, CrunchCo's warehouse manager, opens on a Monday morning in December.
Built on InterSystems Supply Chain Orchestrator Community Edition 2026.1-1.7.3, it starts with
today's actions (damp air coming, expired lots to remove, components to reorder, store orders that
cannot be packed on time, suppliers to chase),
then shows the SCO Business KPIs behind them: supplier on-time rate, late shipments, store orders
on time, stock expiring within 3 weeks, humidity. It ingests the warehouse weather over HTTP through
Interoperability (Open-Meteo, or a bundled container that imitates it for the demo) and raises SCO issues, gives the packing team the next lot to use (FEFO
REST API), and ships a ready-made SCO Workbench dashboard and an interactive Power BI report. Install: `bash scripts/install.sh`, then
open `http://localhost:52773/crunchco/index.html` (user `superuser`, password `SYS`).

**Online demo:** <https://crunchco-monday-morning-demo.developer.iris-cloud.app/>, user `demo`, password
`demo` (read only), see [Online demo](#online-demo).

**Video:** <https://youtu.be/ZGS0b_Vtdlg>, Sam's Monday morning in 4 minutes 20 (English voice-over and
captions).

![Monday Morning page](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/monday-morning.png)

## What Sam gets

| Problem | What the app does | SCO features |
|---|---|---|
| One screen | **Monday Morning page**: the morning in one sentence and the 8 key figures at the top, a menu to the sections with the actions left in each, today's actions to tick off and print, then one section per topic with a chart and the list to act on, the next lot to pack on demand, and the open SCO issues with what each one is about; four themes (CrunchCo, the logo colors, by default; Light; Dark; Holiday), a table view for every chart. Plus a 14-tile **SCO Workbench dashboard** over the same KPIs and the SCO issues | Business KPI, Analytics Cube, Issue Management, Dashboard |
| Late suppliers | On-time delivery rate per supplier and per month; one SCO issue per late shipment still in transit; the list of late shipments and unshipped order lines with the baskets they feed and the shippable stock left | Analytics Cube, Business KPI, Issue Management, IRIS REST API |
| Expiring stock | `GET /api/crunchco/v1/lots/next-expiring?item=...` returns the in-stock lot that expires next and the zone to pick it from, skipping expired lots and lots expiring within 21 days; `GET /api/crunchco/v1/lots?item=...` lists every lot of the item in that order with its status; KPIs for stock expiring soon and expired lots still on the shelves (one SCO issue per lot); the stock by days left before expiry, and the components below their minimum (shippable stock, with the supply on its way) or over their maximum (with what expires within 21 days), against the inventory thresholds of the dataset | SCO inventory data, IRIS REST API, Business KPI, Issue Management |
| Packing plan | Every open store order is planned against stock, the supply on its way (arrival dates corrected by each supplier's average delay) and the bills of materials: the orders that cannot be packed on their ship date and the component that blocks them (one SCO issue per order); the demand plan is projected week by week to tell which components run short, how many to reorder, from which supplier and by when; for each reorder, every supplier that delivered the component compared on its record, the most reliable one that arrives in time recommended | Analytics Cube, Business KPI, Issue Management, SCO supply chain data |
| Humidity | Hourly weather and 48 h forecast for the warehouse (Open-Meteo, or the storm and dry scenarios of a weather mock container), turned into a forecast for each warehouse zone by models learnt from the zone sensors with Embedded Python (our own dataset: zones, lot locations, three weeks of sensor readings); the alert names the zone and its lots; KPIs for that humidity now and the humid hours ahead; a HIGH risk raises one SCO issue, closed automatically when the air is dry again; the exposed cookie and candy lots and what to do | Data Integration, Analytics Cube, Business KPI, Issue Management |
| Store orders | Late store orders not delivered yet, store orders on time, orders shipped with a missing item, revenue by basket | Analytics Cube, Business KPI |

All date rules use an **as-of date** (default `2026-12-11`, the dataset snapshot), so the numbers
are the ones Sam would see on that day, whatever the real date is.

## Online demo

<https://crunchco-monday-morning-demo.developer.iris-cloud.app/>, hosted on InterSystems Developer Cloud.
Sign in with user `demo`, password `demo`: a read-only account.

- The link opens the Monday Morning page, with the same data and scenario as a local install (as-of
  date 2026-12-11, storm weather from the bundled weather mock).
- **API docs** lists every REST application of the namespace; **Try it out** calls them with the
  demo account (reads only: creating, changing or deleting a KPI or an issue is refused).
- **Production monitor** (the SCO portal link of a local install): the demo account can open the Interoperability production monitor
  (`/csp/sc/EnsPortal.ProductionMonitor.zen?$NAMESPACE=SC`) and see the three CrunchCo items; the
  configuration and development pages are refused.
- Not hosted: the SCO Workbench dashboard (a separate Node.js container) and the Power BI report
  (Power BI Desktop). See [SCO Workbench dashboard](#sco-workbench-dashboard) and
  [Power BI report](#power-bi-report) for screenshots, or install locally.

The demo is built from [Dockerfile](https://github.com/vjavactr/crunchco-monday-morning/blob/main/Dockerfile): one SCO container, CrunchCo installed
at build time by the same installer as `scripts/install.sh`, plus the demo settings of
[cloud/](https://github.com/vjavactr/crunchco-monday-morning/tree/main/cloud) (built-in web server, demo account, weather mock served by the same container).

## Prerequisites

| Platform | What you need |
|---|---|
| Linux (x86-64) | Docker Engine with Docker Compose v2, usable by your user. If your user needs `sudo` for docker, run the scripts with `sudo bash scripts/install.sh`. git, bash, curl. |
| macOS | Docker Desktop, git, curl (bash comes with macOS). |
| Windows | Docker Desktop (WSL 2 backend) and Git for Windows; run the scripts in **Git Bash**. If Git Bash does not find `docker`, add Docker's `resources\bin` folder to your PATH. |

All platforms: about 8 GB of free disk space (the SCO image is 5.7 GB), 4 GB of memory for Docker,
free ports 52773 and 41972 (and 3000 for the optional Workbench), and Internet access during the
installation (container images, contest dataset). The application itself then runs offline.

No other `sudo` step: on Linux the installer gives the durable data folder `./external` to the
IRIS user (uid 51773) through the SCO image itself.

## Installation

1. Clone the repository:
   ```bash
   git clone https://github.com/vjavactr/crunchco-monday-morning.git
   cd crunchco-monday-morning
   ```
2. Run the installer:
   ```bash
   bash scripts/install.sh
   ```
   It downloads the contest dataset from the
   [sc-developer-contest-setup](https://github.com/isc-chlangle/sc-developer-contest-setup)
   repository (pinned commit, files checked against `dataset/SHA256SUMS`), starts SCO, the Web
   Gateway and the weather mock, waits until SCO answers, compiles the `CrunchCo` classes, loads the
   dataset into the SCO data model (with the CSV to SC_Data column mapping), plans the store orders,
   loads our warehouse dataset and fits the zone models (Embedded Python), builds the cubes,
   deploys the Business KPIs, creates the web applications and adds the humidity pipeline to the SCO
   production. The first start of SCO takes a few minutes. The script can be re-run safely and stops
   with a message if a step fails.
3. Open the Monday Morning page: `http://localhost:52773/crunchco/index.html` and sign in with
   user `superuser`, password `SYS`.
4. Optional, the SCO Workbench with the CrunchCo dashboard (the first build takes a few minutes):
   ```bash
   bash scripts/install-workbench.sh
   ```
   Then open `http://localhost:3000` and choose **Dashboard** in the menu.

Default credentials: user `superuser`, password `SYS`, namespace `SC`. Override them with the
`SCO_USER`, `SCO_PASSWORD` and `SCO_NS` environment variables.

### Install with IPM

The application is also an IPM package ([module.xml](https://github.com/vjavactr/crunchco-monday-morning/blob/main/module.xml)): IPM compiles the `CrunchCo`
classes, copies the files the installer needs (KPI definitions, the page, our warehouse dataset,
the column map and the checksums of the contest dataset) to `<IRIS manager directory>/crunchco/app/`,
then runs `CrunchCo.Setup.Installer.Run`, which does everything else from IRIS: it downloads the
contest dataset from its repository, deploys the KPIs through SCO's KPI classes, and so on. The
package contains no file of the contest dataset.

The SCO image does not include IPM. Two ways to install the package:

**From the community registry**, the published package alone: on a fresh clone, instead of
`bash scripts/install.sh`,

```bash
bash scripts/install.sh --registry
```

It starts the containers and waits for SCO as `install.sh` does, installs IPM (as below), then runs
`zpm "install crunchco-monday-morning"`: IPM downloads the package from
[pm.community.intersystems.com](https://pm.community.intersystems.com/packages/crunchco-monday-morning)
and runs the installer, which downloads the contest dataset itself. On an SCO that already has IPM,
the same command in an SCO terminal (`docker compose exec -it sco iris session IRIS -U SC`):

```objectscript
zpm "install crunchco-monday-morning"
```

**From this repository**, after `bash scripts/install.sh`:

```bash
bash scripts/install-ipm.sh
```

It downloads IPM 0.10.11 from its [GitHub releases](https://github.com/intersystems/ipm/releases)
(checked against its SHA-256), installs it in `%SYS`, enables it in every namespace with the
community registry (`zpm "enable -community"`), then installs this repository with
`zpm "load /opt/crunchco -v"` in the `SC` namespace.

To check the installation:

- `zpm "list"` shows `crunchco-monday-morning 1.0.3` next to SCO's own modules;
- the install log ends with `== Done` and `Activate SUCCESS`;
- `curl -u superuser:SYS http://localhost:52773/api/crunchco/v1/health` answers `{"status":"ok",...}`;
- after `zpm "load /opt/crunchco"`, `zpm "crunchco-monday-morning test"` runs the unit tests
  (the published package does not contain the tests).

Outside this docker-compose (no weather mock), the humidity pipeline uses the live Open-Meteo
weather.

> **IPM on the SCO image:** install IPM in `%SYS`, as the script does. The image keeps the data of
> the IPM that installed SCO (0.10.7, in `%SYS` and `SC`) but not its code. IPM loaded in the `SC`
> namespace only fails with `ERROR #5770: Object open failed because 'Name' key value of 'zpm' was
> not found`, and no package registry is configured until `zpm "enable -community"`.

## Using it

### Monday Morning page

`http://localhost:52773/crunchco/index.html`, read top to bottom:

1. **The morning in one look**: the most urgent action as a headline, what else is waiting
   (the other critical action, how many important ones and to watch, the open SCO issues), and a
   strip of 8 SCO Business KPIs with their status (On track, Watch, Act now) from the KPI
   thresholds and the number of open SCO issues behind them.
2. **A menu that stays at the top**: one entry per section, with the number of actions left in it
   and the status of the most severe one; the section in view is underlined.
3. **Today**: the actions, most urgent first, each with a button to the list where Sam acts on it
   and a **Done** box. The boxes are kept in the browser for the as-of date (nothing is written to
   SCO, so they work with a read-only account too); the menu counts update as Sam ticks them.
   **Print the list** prints the actions and their boxes only.
4. **Humidity**, **Packing plan**, **Stock**, **Suppliers**, **Store orders**: a chart (with a
   table view) and the list to act on: exposed lots, reorders and orders at risk, expired lots,
   late supply, late store orders.
5. **Next lot to pack**, in the Stock section: pick a component (the list comes from SCO's data
   API, `GET /api/SC/scdata/v1/products`) and the shelf life it needs, and the page shows the lot to
   pack, its zone and why the lots before it were skipped, with every lot in the order to use them
   (the [FEFO API](#next-lot-to-pack-fefo)).
6. **Stock levels**, in the Stock section, against the inventory thresholds of the contest dataset
   (`SC_Data.InventoryThreshold`): the components whose **shippable** stock (21 days of shelf life
   or more) is below their minimum, with the supply on its way and whether it covers them (a Today
   action when one is below), and the components over their maximum, with the part that expires
   within 21 days and can no longer ship. Next to it, the **stock by days left before expiry**:
   expired, too soon to ship (1 to 21 days), can ship (`CrunchCo.Inventory.StockLevels`, unit tested).
7. **Who to order from**, in the Packing plan section: the supplier options of each reorder (see
   [Packing plan](#packing-plan)).
8. **SCO issues**: the issues SCO Issue Management holds for the CrunchCo KPIs, read from SCO's data
   API (`GET /api/SC/scdata/v1/issues`), by KPI, with the shipment, store order or lot each one is
   about; for humidity, also the issues the pipeline closed when the air was dry again.

The key figures that are not on track say what to do (chase late suppliers, pull the expired lots
off the shelves...).

**Themes** (Theme, in the toolbar; kept in the browser): **CrunchCo**, the colors of the logo, by
default; **Light**; **Dark**; **Holiday**, pine green, cranberry and gold around the data. The data
colors keep their meaning in every theme: the status colors (on track, watch, act now) never change,
and the CrunchCo series are the logo blue and orange, checked for color-blind separation on white.

The page is static (`web/`); it signs in to the CrunchCo API with the SCO user and gets everything
in one call, `GET /api/crunchco/v1/briefing`. The KPI values come from SCO's own KPI REST API.

### Packing plan

```bash
curl -u superuser:SYS "http://localhost:52773/api/crunchco/v1/planning"
curl -u superuser:SYS "http://localhost:52773/api/crunchco/v1/planning?refresh=1"   # plan again
```

`CrunchCo.Planning.Service` plans the open store orders (and the unshipped lines of partly shipped
ones) in order of committed ship date. For each order it finds the earliest day when every
component of its baskets is available, using stock first (oldest good stock first, with more than
21 days of shelf life left on that day) and then the supply on its way. Expected arrival: estimated
arrival or requested delivery date, plus the supplier's average delay measured on its past
deliveries. Orders that cannot be packed on their ship date feed the `CrunchCoOrdersAtRisk` KPI,
and SCO raises one issue per order.

The same supply is then projected week by week against the demand plan (baskets x bills of
materials) until the end of January: for each component that runs short, the page gives the week it
runs out, the quantity to order (the peak unserved demand), the supplier and the date to order by
(that week minus the supplier's lead time). **Who to order from** compares every supplier that
delivered the component on its own record: on-time rate, average delay, lead time from order to
arrival (delays included), the date to order by and the arrival if ordered today, and the average
unit price paid. The recommended supplier is the most reliable one whose order arrives before the
week the component runs short; when none can, the one that arrives first
(`CrunchCo.Planning.Service.RankSuppliers`, unit tested). The reorder in the Today list is that
recommendation.

![Packing plan](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/packing-plan.png)

### SCO Workbench dashboard

`bash scripts/install-workbench.sh` builds the [SCO Workbench](https://github.com/intersystems-community/sco-workbench)
(release 1.1.0) and loads [dashboard/workbench-layout.json](https://github.com/vjavactr/crunchco-monday-morning/blob/main/dashboard/workbench-layout.json): 13 KPI
tiles and the SCO issue list. A click on a KPI tile shows its thresholds and opens its issues.

The other menus (Getting Started, Features) are the Workbench's own and show the same SCO data:
**Business KPI** lists our 11 KPIs, **Issue Management** their issues. Do not use **Load sample
data** on this instance: it adds another company's sample data to the SCO tables, and every number
of the page, the KPIs and the plan would change.

![SCO Workbench dashboard](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/workbench-dashboard.png)

### Next lot to pack (FEFO)

```bash
curl -u superuser:SYS "http://localhost:52773/api/crunchco/v1/lots/next-expiring?item=PART003"
```

Optional parameters: `location` (default `LOC-WARE-001`), `asOf` (`YYYY-MM-DD`), `minDays` (default 21).
The answer contains the lot, the warehouse zone to pick it from, its available quantity and expiry,
and how many lots were skipped (expired, too soon to ship, out of stock). HTTP 404 means there is no
shippable lot.

All the lots of the item, in the order to use them, with the same parameters:

```bash
curl -u superuser:SYS "http://localhost:52773/api/crunchco/v1/lots?item=PART003"
```

Each lot has its zone, available quantity, days to expiry and status (`shippable`,
`tooSoonToShip`, `expired`, `noStock`); the lot `next-expiring` returns has `"next": true` and is
always the first shippable lot of the list: two lots that expire the same day are taken in lot id
order. The same answer is on the page, in the **Next lot to pack** form of the Stock section.
PART003 on the as-of date: 8 lots, the first 5 expire before the cutoff (2027-01-01), the next lot
to pack expires on 2027-01-11 in the packing area.

### REST API documentation (community idea DPI-I-767)

`http://localhost:52773/crunchco/docs.html`, or **API docs** at the top of the Monday Morning page:
interactive documentation of every REST application of the `SC` namespace, ours and the six APIs
of SCO itself, built from their dispatch classes when the page loads. It implements the
Community Opportunity idea
[DPI-I-767 Automatically Expose Interactive API Documentation](https://ideas.intersystems.com/ideas/DPI-I-767).

![REST API documentation](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/api-docs.png)

- `GET /api/docs/apps` lists the web applications of the namespace that have a dispatch class.
- `GET /api/docs/openapi.json?app=/api/crunchco` builds the OpenAPI document of one of them each
  time it is asked: nothing to write, generate or deploy, and the documentation follows the class
  as it changes.
  - Spec-first applications (SCO's APIs: a `.spec` class with an OpenAPI XData block): their own
    specification, with its base path set to the web application.
  - Code-first applications (a `%CSP.REST` subclass, like ours): an OpenAPI 3.0 document built from
    the UrlMap (routes, maps to other classes, `:name` path parameters typed from the method
    arguments), the method comments, and the query parameters and HTTP status codes found in each
    method's code. Optional `@query name [required] description` and `@response 404 description`
    lines in a method comment add what the code cannot tell.
- The page shows them with Swagger UI 5.36.0, bundled (it works offline and never calls the online
  validator). **Try it out** sends the call with the SCO user of the sign-in page.

![Trying the next-lot API from its documentation](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/api-docs-try-it.png)

How it helps Sam: the packing stations and the store systems call the CrunchCo API. Their
developers find the next-lot API documented, with its parameters and answers, and try it with a
product id, without reading code or waiting for Sam's team. Sam's IT can explore SCO's own data API
(orders, shipments, inventory) with the same login to connect another tool.

The two classes, [CrunchCo.REST.OpenAPI](https://github.com/vjavactr/crunchco-monday-morning/blob/main/src/CrunchCo/REST/OpenAPI.cls) (the documents) and
[CrunchCo.REST.Docs](https://github.com/vjavactr/crunchco-monday-morning/blob/main/src/CrunchCo/REST/Docs.cls) (the `/api/docs` web application), do not depend
on the rest of the application: with [web/docs.html](https://github.com/vjavactr/crunchco-monday-morning/blob/main/web/docs.html) they document the REST
applications of any namespace. Tests: [OpenAPITest](https://github.com/vjavactr/crunchco-monday-morning/blob/main/tests/CrunchCo/Test/OpenAPITest.cls).

### Late supply

```bash
curl -u superuser:SYS "http://localhost:52773/api/crunchco/v1/supply/late"
```

Most late first: shipments in transit more than 24 h past their committed arrival time, and
purchase order lines not shipped more than 24 h after their requested ship date. Each item gives
the supplier, purchase order, product, quantity, days late, the baskets that use the product and
the shippable stock left (`stockOut` is true when none is left).

### Humidity alerts

```bash
curl -u superuser:SYS "http://localhost:52773/api/crunchco/v1/humidity/status"
```

The answer gives the risk level (OK, WATCH or HIGH), the humidity now and over the next 48 hours,
the open SCO issue, every humidity-sensitive lot exposed (cookies and candy, most exposed zone first,
then soonest expiry) and the actions to take.

What spoils cookies is the air of the zone where they wait, not the outdoor air. Our own dataset
([dataset-crunchco](https://github.com/vjavactr/crunchco-monday-morning/tree/main/dataset-crunchco)) gives the warehouse 4 zones (dock doors, packing area, core
storage, chocolate cool room), the zone of each lot, and three weeks of hourly readings from one
humidity sensor per zone and a weather station on the roof.

At install, **Embedded Python** (`CrunchCo.Warehouse.ZoneModel`) learns from those readings how
each zone follows the outdoor air: the share of outdoor water vapor that reaches it (0.85 at the
dock doors, 0.05 in the air-conditioned cool room) and its temperature. Every hour, each zone is
then assessed: its sensor gives the humidity now, its model turns the weather forecast into the
zone forecast, and the rule alerts above 65 percent (watch above 60). A cold damp winter night is
fine (95 percent outside, under 60 percent at the docks); a mild wet storm is not.

![Humidity](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/humidity.png)

Every hour the **CrunchCo Weather Poll** service gets the weather of the warehouse (its
coordinates come from the SCO location `LOC-WARE-001`). The **CrunchCo Humidity Alert Process**
assesses every zone, stores the readings with the humidity of the most exposed zone, refreshes the
`CrunchCoHumidity` cube and its two KPIs, then, for each zone holding humidity-sensitive lots,
raises an SCO issue when the risk is HIGH (one per zone, refreshed at each poll) and closes it
through SCO when the air is back to normal.

The weather always comes in over HTTP, in the Open-Meteo forecast format. For the demo, the
**weather-mock** container of `docker-compose.yml` imitates the Open-Meteo API with two scenarios
of the as-of day (files in [weather-mock](https://github.com/vjavactr/crunchco-monday-morning/tree/main/weather-mock), regenerated by `weather-mock/generate.py`):
a mild wet storm (14 humid hours, the default) and dry weather. Switch from an IRIS terminal
(`docker compose exec sco iris session IRIS -U SC`):

```objectscript
// dry weather: the open humidity issue is closed automatically
do ##class(CrunchCo.Setup.Installer).SetWeatherSource("dry")
// the storm again: a new issue is raised
do ##class(CrunchCo.Setup.Installer).SetWeatherSource("storm")
// real weather from https://api.open-meteo.com (needs Internet access)
do ##class(CrunchCo.Setup.Installer).SetWeatherSource("live")
```

Each call polls at once. The same settings are visible in the Management Portal (production
`SC.Core.BP.SCDefaultProduction`, item **CrunchCo Weather Operation**).

### KPIs and issues

Management Portal: `http://localhost:52773/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC`

- KPIs: see [kpi/README.md](https://github.com/vjavactr/crunchco-monday-morning/blob/main/kpi/README.md)
- Issues: SCO Issue Management. SCO raises them itself for `CrunchCoLateShipmentsInTransit`
  (one per late shipment) and `CrunchCoExpiredStock` (one per expired lot); the humidity pipeline
  raises `CrunchCoWarehouseHumidityHigh`

### Power BI report

[powerbi](https://github.com/vjavactr/crunchco-monday-morning/tree/main/powerbi) holds a Power BI project (PBIP: semantic model in TMDL, report in PBIR, both
plain text) over eight SQL views of the `CrunchCo_Views` schema. The views apply the rules of the
cubes and KPIs, against the same as-of date, so the report shows the numbers of the Monday Morning
page.

| Page | Sam's question | What it shows |
|---|---|---|
| Monday Morning | What needs me first? | 8 key figures, open SCO issues by KPI (click a column to filter the list) and their list |
| Suppliers | Whom do I call? | On-time rate by supplier, **supplier to call first** (most hours overdue in transit), late shipments still in transit with the products they bring; pick a supplier (slicer or bar) to see only its shipments |
| Expiry (FEFO) | Which lot do I pack? | Units by product and expiry status; pick a product: its **next lot to pack** (first to expire among the lots still good for 21 days) and its lots in the order to use them |
| Humidity | Do I protect a zone? | 48 h forecast of the most exposed zone against the 60 and 65 percent thresholds, humid hours ahead, sensor history and model by zone (zone slicer) |
| Store orders | Which orders slip? | Orders at risk by store, with the component that blocks them and the order value at stake (store slicer) |

![Power BI report, Monday Morning page](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/powerbi-monday-morning.png)

Pick a supplier, and the page shows its on-time rate and its late shipments still in transit,
with the products they bring and the hours they are overdue:

![Power BI report, Suppliers page with one supplier picked](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/powerbi-suppliers.png)

Pick a product, and the page names the lot to pack next. Here the five lots that expire first are
not good for 21 more days, so the next lot is the first good one, in the packing area:

![Power BI report, Expiry page with one product picked](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/powerbi-expiry.png)

![Power BI report, Humidity page](https://raw.githubusercontent.com/vjavactr/crunchco-monday-morning/main/docs/screenshots/powerbi-humidity.png)

To open it, on Windows:

1. Install Power BI Desktop and the 64-bit InterSystems IRIS ODBC driver ("InterSystems IRIS
   ODBC35", see the [InterSystems driver packages](https://intersystems-community.github.io/iris-driver-distribution/odbc.html)).
2. Open `powerbi/CrunchCo.pbip` and click **Refresh**.
3. When Power BI asks for the credentials of the ODBC source, choose **Database** and enter
   `superuser` / `SYS`.

The report connects to `localhost`, port `41972` (the SQL port published by
[docker-compose.yml](https://github.com/vjavactr/crunchco-monday-morning/blob/main/docker-compose.yml)), namespace `SC`: these are the parameters Server, Port
and Namespace, under Transform data > Edit parameters.

Any SQL client can use the views (ODBC or JDBC, port 41972, namespace `SC`):

| View | One row per |
|---|---|
| `CrunchCo_Views.SupplierShipment` | Supply shipment: purchase order, products, hours late and delivery status against the committed arrival |
| `CrunchCo_Views.InventoryLot` | Stock lot: zone, days to expiry, expiry status, humidity sensitive |
| `CrunchCo_Views.StoreOrder` | Store order: delivery status, lines shipped without an item, packing plan result and the products that block it |
| `CrunchCo_Views.ZoneReading` | Hourly sensor reading of a warehouse zone, with its humidity band |
| `CrunchCo_Views.WeatherForecast` | Weather hour (observed or forecast) with the estimated humidity of the most exposed zone |
| `CrunchCo_Views.Zone` | Warehouse zone with its fitted model |
| `CrunchCo_Views.Issue` | SCO issue with the label of the KPI that raised it and its severity band |
| `CrunchCo_Views.Snapshot` | One row: as-of date and thresholds |

## How it works

```
dataset/*.csv --DataLoader--> SC_Data.* (SCO data model) --Planning.Service--> orders at risk,
                                 |                                            component outlook
        +---------------+--------+--------+----------------+
        |               |                 |                |
 SupplierDelivery  InventoryExpiry   SalesOrders /    LotFinder --> /v1/lots, /v1/lots/next-expiring
      cube              cube         SalesLines cubes
        |               |                 |
        +-------- 11 Business KPIs (kpi/*.json) --------+--> SCO Workbench dashboard
                        |                               |
                        +--> SCO issues (KPI task)      +--> /v1/briefing --> Monday Morning page
                                                                 ^
Open-Meteo or weather-mock (HTTP)                                |
   |                                                             |
WeatherPollService -> HumidityAlertProcess -> WeatherOperation   |
   (every hour)          |  stores CrunchCo.Weather.Reading, rebuilds the Humidity cube
                         |  HumidityRule: OK / WATCH / HIGH
                         +--> SC.Data.Issue (one open issue per location, closed when dry)
```

The `CrunchCo_Views` SQL views read the same tables with the same rules (`CrunchCo.Views.Fn`), for
the Power BI report or any SQL client.

## Configuration

Settings are stored in `^CrunchCo.Config` (see `CrunchCo.Util.Config`):

| Key | Default | Meaning |
|---|---|---|
| AsOfDate | 2026-12-11 | "Today" for every date rule; `TODAY` uses the system date |
| MinShelfLifeDays | 21 | A lot must still be good this many days after the as-of date to ship |
| DraftZoneTempC | 12 | Temperature of the draft zones, used to estimate their humidity |
| HumidityWatchPct / HumidityHighPct | 60 / 65 | Draft zone relative humidity thresholds |
| HumidityHighHours | 6 | Forecast hours at or above the high threshold that make the risk HIGH |
| HumiditySensitiveCategories | Cookies,Candy | Product categories that spoil in damp air |
| ScoWebHost / ScoWebPort | webgateway / 80 | Where the briefing reaches the SCO KPI REST API |

## Tests

```bash
docker compose exec -T sco iris session IRIS -U SC < scripts/run-tests.script
```

## Project layout

| Path | Contents |
|---|---|
| `src/CrunchCo` | ObjectScript and Embedded Python sources (API, cubes, interoperability, issues, planning, zone models, page data, REST API documentation, SQL views for BI tools, setup) |
| `tests/CrunchCo` | Unit tests |
| `web` | Monday Morning page (HTML, CSS, JavaScript, ECharts) and REST API documentation page (Swagger UI) |
| `dashboard` | SCO Workbench dashboard layout |
| `dataset` | Column mapping and checksums of the contest dataset (the CSV files are downloaded) |
| `dataset-crunchco` | Our own dataset: warehouse zones, lot locations, humidity sensor readings, and its generator |
| `weather-mock` | Imitation of the Open-Meteo API: nginx configuration and the two scenarios |
| `kpi` | Business KPI definitions |
| `powerbi` | Power BI project (PBIP) over the `CrunchCo_Views` SQL views |
| `scripts` | Install, IPM install, dataset download, Workbench, KPI deployment and test scripts |
| `webgateway` | Web Gateway configuration |
| `Dockerfile`, `cloud` | Online demo image for InterSystems Developer Cloud: one SCO container, installed at build time, read-only `demo` account |

## Bonus table

| Bonus Title | Proof | Added |
|---|---|---|
| Build Your Own Dataset | [dataset-crunchco](https://github.com/vjavactr/crunchco-monday-morning/tree/main/dataset-crunchco): 4 warehouse zones (also SCO locations), the zone of the 120 lots (`SC_Data.ProductInventory.locationNumber`) and 2,560 hourly humidity sensor readings, generated by [generate.py](https://github.com/vjavactr/crunchco-monday-morning/blob/main/dataset-crunchco/generate.py); loaded at install and used by the humidity alerts | + |
| Business Intelligence Visualization | [powerbi](https://github.com/vjavactr/crunchco-monday-morning/tree/main/powerbi): Power BI project (PBIP, plain text) over eight SQL views ([CrunchCo.Views](https://github.com/vjavactr/crunchco-monday-morning/tree/main/src/CrunchCo/Views)) that apply the rules of the cubes and KPIs; five pages, one per decision Sam takes on Monday morning (whom to call, which lot to pack, whether to protect a zone, which orders slip), with slicers, cross-filtering and decision cards "Supplier to call first" and "Next lot to pack (FEFO)"; see [Power BI report](#power-bi-report). Tests: [ViewsTest](https://github.com/vjavactr/crunchco-monday-morning/blob/main/tests/CrunchCo/Test/ViewsTest.cls) | + |
| Embedded Python | [CrunchCo.Warehouse.ZoneModel](https://github.com/vjavactr/crunchco-monday-morning/blob/main/src/CrunchCo/Warehouse/ZoneModel.cls): Python methods read the sensor history with `iris.sql` and fit, for each zone, how its air follows the outdoor air (`statistics.linear_regression`); the models drive the zone humidity forecasts and alerts. Unit tests: [ZoneModelTest](https://github.com/vjavactr/crunchco-monday-morning/blob/main/tests/CrunchCo/Test/ZoneModelTest.cls) | + |
| Docker Container Usage | [docker-compose.yml](https://github.com/vjavactr/crunchco-monday-morning/blob/main/docker-compose.yml) runs SCO, the Web Gateway and the weather mock; [scripts/install.sh](https://github.com/vjavactr/crunchco-monday-morning/blob/main/scripts/install.sh) installs everything; see [Installation](#installation) and, to try a warehouse task, [Next lot to pack](#next-lot-to-pack-fefo) | + |
| IPM Package Deployment | Package [crunchco-monday-morning](https://pm.community.intersystems.com/packages/crunchco-monday-morning) on the community registry, published from [Open Exchange](https://openexchange.intersystems.com/package/crunchco-monday-morning) ([module.xml](https://github.com/vjavactr/crunchco-monday-morning/blob/main/module.xml)); on a fresh clone, `bash scripts/install.sh --registry` installs IPM and runs `zpm "install crunchco-monday-morning"`; how to check it: see [Install with IPM](#install-with-ipm) | + |
| Online Demo | <https://crunchco-monday-morning-demo.developer.iris-cloud.app/> on InterSystems Developer Cloud, user `demo`, password `demo` (read only), built from [Dockerfile](https://github.com/vjavactr/crunchco-monday-morning/blob/main/Dockerfile) and [cloud/](https://github.com/vjavactr/crunchco-monday-morning/tree/main/cloud); see [Online demo](#online-demo) | + |
| Implement InterSystems Community Idea | [DPI-I-767 Automatically Expose Interactive API Documentation](https://ideas.intersystems.com/ideas/DPI-I-767): every REST application of the namespace (ours and SCO's six APIs) gets interactive documentation built from its dispatch class, Swagger UI with Try it out, see [REST API documentation](#rest-api-documentation-community-idea-dpi-i-767); [CrunchCo.REST.OpenAPI](https://github.com/vjavactr/crunchco-monday-morning/blob/main/src/CrunchCo/REST/OpenAPI.cls), tests [OpenAPITest](https://github.com/vjavactr/crunchco-monday-morning/blob/main/tests/CrunchCo/Test/OpenAPITest.cls) | + |
| Find a Bug in Supply Chain Orchestrator | Two reports with steps to reproduce: [#89](https://github.com/intersystems-community/sco-bug-reports/issues/89) the cubes key customers, suppliers and carriers by name, so two records with the same name become one member and per-customer or per-supplier KPIs merge them; [#90](https://github.com/intersystems-community/sco-bug-reports/issues/90) `KpiApiImpl.DeleteKpiDefinition` deletes the KPI, then fails with `<UNDEFINED> %response` when called from ObjectScript | + |
| Complete the Survey | Supply Chain Orchestrator Contest Participant Questionnaire answered on 2026-12-16 | + |
| First Article on Developer Community | [CrunchCo Monday Morning: Sam's first screen on InterSystems Supply Chain Orchestrator, from KPIs to today's actions](https://community.intersystems.com/post/crunchco-monday-morning-sams-first-screen-intersystems-supply-chain-orchestrator-kpis-todays): what Sam sees first, how the app uses SCO (data model, cubes and Business KPIs, Issue Management, data API, Interoperability, Workbench), the zone humidity models fitted with Embedded Python, the FEFO API and the supplier comparison | + |
| Second Article on Developer Community | | |
| Video | [CrunchCo Monday Morning](https://youtu.be/ZGS0b_Vtdlg) on YouTube, 4 min 20, English voice-over and captions: Sam's Monday morning through the page (today's actions, humidity by zone, packing plan, next lot to pack, stock levels, supplier options, SCO issues, themes), the interactive API documentation and the CrunchCo items in SCO's production and Workbench | + |

## Credits and license

MIT, see [LICENSE](https://github.com/vjavactr/crunchco-monday-morning/blob/main/LICENSE). The installer downloads the dataset from
[sc-developer-contest-setup](https://github.com/isc-chlangle/sc-developer-contest-setup); the
Web Gateway configuration comes from
[sco-community-setup-example](https://github.com/intersystems-community/sco-community-setup-example),
both MIT licensed. The page uses [Apache ECharts](https://echarts.apache.org) 6.1.0 (Apache License
2.0). See [NOTICE.md](https://github.com/vjavactr/crunchco-monday-morning/blob/main/NOTICE.md).
