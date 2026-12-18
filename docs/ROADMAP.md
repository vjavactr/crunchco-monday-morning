# Roadmap

## 0. Spike: verify the skeleton against a running SCO (first thing to do)

The skeleton was written from the SCO Workbench sources, without a running SCO. Each point below
is marked `TODO(spike)` in the code.

- [x] `docker compose up -d` starts (healthy in about 15 s); `iris session IRIS -U SC` runs without
      asking for credentials. Checked 2026-12-08.
- [x] `superuser` has ChangePassword = 1 on a fresh instance (REST calls get 401): `scripts/install.sh`
      now clears it before waiting for the API.
- [x] Column mapping verified: the 17 files load with the same row counts as the CSV files, 0 rejected
      rows, idempotent reload. Only `products.ImageUrl` (junk values) and `salesOrders.Type` (no
      column) are not loaded. `BOM.isAlternate` is a bit column: YES/NO converted to 1/0.
- [x] All 20 CrunchCo classes compile against SCO, including both cubes and `SC.Data.Issue`
      properties. Product category column is `productCategory`.
- [x] SC_Data dates are SQL `timestamp` (logical `YYYY-MM-DD HH:MM:SS`); date-only CSV values load as `00:00:00`.
- [x] `SC.Data.Issue`: a direct `%Save()` works and gives the same fields as SCO's own KPI issues.
      Limits: `description` 128 characters, `issueData` 512 characters. Closing goes through
      `SC.Core.API.KPI.IssueApiImpl.closeIssueWithComment`.
- [x] Active production in namespace SC: `SC.Core.BP.SCDefaultProduction`, started automatically.
- [x] Items added to it (`Ens.Config.Production` + `UpdateProduction`, no SaveToClass) survive a
      container restart, with their settings, and restart with the production.
- [x] KPI member keys exist after the cube build. Percentages come back from 0 to 100, rounded.
      Threshold direction comes from their order (warning below watching = higher is better).
- [x] `issueKpi = true`: the SCO task `SC_MasterTask` (every minute) creates one issue per impacted
      record, within a minute of the KPI deployment.
- [x] `$zdatetimeh` throws `<VALUE OUT OF RANGE>` with an empty erropt: `Config.ToSeconds` uses -1 plus try/catch.

## 1. Supplier performance KPI - done 2026-12-08

- [x] Cube `CrunchCoSupplierDelivery` (on time vs committed and vs requested, in-transit overdue counted as late)
- [x] KPI `CrunchCoSupplierOnTimeRate`: 73 percent overall, 71 (North Pole) to 79 (Cocoa Ridge); thresholds 85 / 75
- [x] KPI `CrunchCoLateShipmentsInTransit`: 22 shipments; SCO raised one issue per shipment (severity 2)
- [x] `GET /v1/supply/late`: 22 shipments in transit (44 lines) + 33 unshipped order lines, with baskets and shippable stock
- [x] Thresholds on the inventory KPIs (expiring soon 53 percent, 8 expired lots raising 8 issues)
- [-] In full / OTIF rate: not built, every delivered order line of the dataset was received in full
- [ ] Whether a late item really blocks store orders needs demand: see step 5 (orders at risk)

## 2. Next-expiring lot API

- [x] `GET /v1/lots/next-expiring` + pure FEFO rule (`LotFinder.LotStatus`, shared with the shippable
      stock figures) + unit tests (7 FEFO + 5 humidity + 2 issue data, all passing)
- [x] End-to-end test on the dataset, 2026-12-08: PART003 -> lot expiring 2027-01-11 (5 lots too soon);
      PART004 -> 2027-01-04 (1 expired lot of 320 units, 4 too soon); unknown item -> 404; bad parameters -> 400
- [x] `GET /v1/lots?item=` (2026-12-15): all lots of an item in FEFO order with their zone and status,
      the next lot flagged (same rule as next-expiring, which now gives the zone too); tests
- [x] OpenAPI description: built from the dispatch class, see the community idea DPI-I-767 below

## 3. Humidity alerts - done 2026-12-08

- [x] Interop pipeline in the SCO production: poll service (hourly, coordinates from SC_Data.Location),
      weather operation over HTTP (Open-Meteo live through `CrunchCoSSL`, or the weather-mock container), alert process
- [x] Readings history; readings of different sources never mixed (latest poll wins, same source only)
- [x] Cube `CrunchCoHumidity` rebuilt after each poll; KPIs `CrunchCoWarehouseHumidityNow` and
      `CrunchCoWarehouseHumidityHigh` (storm scenario: 43.4 percent now in the draft zone, 14 humid hours)
- [x] One open SCO issue per location (compact data under 512 characters, refreshed at each poll),
      closed through SCO when the risk is back to OK; dry scenario to show it
- [x] `GET /v1/humidity/status`: level, assessment, open issue, 44 exposed lots, actions
- [x] `SetWeatherSource(storm|dry|live)` + `PollNow()` for the demo
- [x] Live test 2026-12-08: real Harrisburg forecast (53 percent now, 93 percent peak, 6 humid hours) gave HIGH
- [x] Rule calibrated on the draft zone humidity (see 3b)
- [ ] Option (decision pending): make the readings an SCO custom object (scmodel API, create-only)
      so that SCO raises the humidity issues itself through `issueKpi`

## 4. Warehouse dashboard - done 2026-12-08

- [x] Decision: SCO Workbench dashboard + our own Monday Morning page (IRIS BI dropped: dated UX)
- [x] Cubes `CrunchCoSalesOrders` (late vs committed and requested, delivered, missing items) and
      `CrunchCoSalesLines` (revenue by basket); KPIs `CrunchCoLateSalesOrders` (89),
      `CrunchCoSalesOnTimeRate` (66.2 percent), `CrunchCoOrdersMissingItems` (380), `CrunchCoRevenue`
- [x] Workbench 1.1.0 built by `scripts/install-workbench.sh`, 14-tile layout loaded through its API
- [x] Monday Morning page (`/crunchco/index.html`): actions, 8 KPI tiles, 4 charts with table views,
      4 action lists, light and dark themes, sign-in; data from `GET /v1/briefing` in about 1 s
- [x] KPI values through SCO's KPI REST API (the KPI engine class writes a %request dump on 1.7.3)
- [x] Static page app: `ServeFilesTimeout` 0 (IRIS caches static files 1 hour by default); IRIS
      serves them as ISO-8859-1, so the HTML uses entities and the scripts load as UTF-8
- [ ] Workbench: its renderer gives each supplier its own hue on bar tiles (not ours to change)
- [x] Favicon, logo, banner and social preview (2026-12-14)

## 5. Monday morning extras - done 2026-12-09

- [x] Packing plan (`CrunchCo.Planning`): open store orders x bills of materials x stock lots (shelf
      life on the packing day) x supply on its way (arrival + supplier average delay). 10 of 504
      orders cannot be packed on their ship date (candy canes, packable on Dec 13)
- [x] KPI `CrunchCoOrdersAtRisk` on a new dimension of the store order cube; SCO raised 10 issues
- [x] Component outlook on the demand plan until Jan 31 with reorder suggestions: Dark Chocolate
      Santas short from Dec 19 (10,699 to order by Dec 13), Gingerbread Cookies from Jan 2 (4,880),
      Butter Sugar Cookies from Jan 23 (701)
- [x] Page: Packing plan section (projected stock chart, reorders, orders at risk), two new actions
- [x] Unit tests: allocation (4 cases) and outlook (2 cases)
- [x] Today's actions cover the weekly list: suppliers to chase, lots to push, zones to protect
- [ ] Suggested supplier: best on-time rate; in this dataset every supplier delivered every
      component, a real catalog (SC_Data.ProductSupplier) would narrow the choice

## 3b. Humidity rule calibration - done 2026-12-09

- [x] Rule on the estimated draft zone humidity (outdoor vapor pressure brought to 12 °C, Magnus
      formula), thresholds 60 / 65 percent; the live forecast of Dec 9 (95 percent outside) stays OK
      where the outdoor rule raised a false alarm; config migration keeps hand-set values
- [x] Storm scenario regenerated as a mild wet storm (14 humid hours in the zone, peak 89 percent)
- [x] Page chart: draft zone (accent) against outdoor air (gray), unit tests for the conversion

## 5b. Alignment with the organizers' answers - 2026-12-09

- [x] Weather from a source external to IRIS: the file replay is replaced by the `weather-mock`
      container (nginx, Open-Meteo format, storm and dry scenarios); live Open-Meteo unchanged
- [x] Dataset downloaded by the installer from the contest repository (commit 90f15b9), checked
      against `dataset/SHA256SUMS`; the CSV files are no longer in the repository
- [x] Linux: `./external` handed to irisowner (uid 51773) through the SCO image, no sudo;
      `UnExpireUserPasswords("*")`; Docker Compose v2 check; platform requirements in the README
- [x] `install.sh` stops with a message when the installation inside SCO fails
- [x] Bonus table in the official format (Bonus Title, Proof, Added; 12 rows)

## 6. Submission (code freeze: 2026-12-20 23:59 ET)

- [x] Clean install test (2026-12-15) from a fresh clone of the working tree, new container, on
      Windows / Docker Desktop: `install.sh` OK in 2 min 46 s, the 11 KPIs as in development,
      every endpoint 200, 8 tests classes passed; `install-ipm.sh` OK in 3 min, `zpm test`
      44 methods / 221 assertions passed
- [x] Repeated from GitHub (2026-12-15, commit `f2f014e`, fresh clone, new containers): `install.sh`
      OK in 3 min 50 s, same KPIs and actions as in development, dry/storm weather closes and
      reopens the humidity issue, 49 test methods passed; `install-ipm.sh` OK in 2 min 42 s,
      `zpm test` 49 methods / 255 assertions; Workbench dashboard loaded (14 tiles); 8 SQL views read
      through ODBC
- [x] Build Your Own Dataset (2026-12-10): `dataset-crunchco` - 4 zones (SCO locations), the zone
      of the 120 lots (`locationNumber`), 2,560 hourly sensor readings; generator in the folder
- [x] Embedded Python (2026-12-10): `CrunchCo.Warehouse.ZoneModel` fits each zone's response to the
      outdoor air from the sensors (`iris.sql`, `statistics.linear_regression`); humidity alerts by
      zone (sensor now, model forecast), one SCO issue per zone; tests `ZoneModelTest`
- [x] Installer autonomous inside IRIS (dataset download with checksums, KPIs through
      `SC.Core.API.KPI.KpiApiImpl`, weather source detection), `module.xml` written
- [x] IPM (2026-12-14): `scripts/install-ipm.sh` installs IPM 0.10.11 (pinned, SHA-256) in `%SYS`,
      `enable -community`, then `zpm "load /opt/crunchco"`; module files (`FileCopy`) copied to
      `<mgr>/crunchco/app`; tested: load, 32 tests through `zpm test`, package (no contest CSV),
      uninstall then install from the package alone (dataset downloaded, all endpoints 200)
- [x] IPM: published on the community registry with the Open Exchange app (2026-12-16); 1.0.0
      installed but `zpm "install"` ended with `<COMMAND> *NoTransaction` (Ens.Director.UpdateProduction
      commits IPM's transaction when it starts new items), fixed in 1.0.1; `bash scripts/install.sh
      --registry` on a fresh clone installs 1.0.1 from the registry with no error, same results
- [x] IPM 1.0.2 (2026-12-17): the sign-in box of the page was outside the element that holds the
      colors and the font (unreadable), the API documentation listed no application to a user
      without %All (now the list saved at install); published with "Add new release" on Open
      Exchange (saving the app with 1.0.1 still in `module.xml` fails with "already published");
      `bash scripts/install.sh --registry` on a fresh clone installs 1.0.2 with no error (258 s)
- [x] Page (2026-12-18): the morning in one look at the top (headline from the most urgent action,
      what else is waiting, strip of the 8 KPIs), a menu that stays at the top with the actions left
      in each section, Done boxes kept in the browser, Print the list, and a Next lot to pack form
      (components from SCO's data API, lots from `/v1/lots`); toolbar link to the Power BI report,
      online demo: the portal link opens the production monitor. FEFO: two lots that expire the
      same day are taken in lot id order, so the next lot is always the first shippable lot of the
      list (it depended on the order SQL returned the lots); test `TestSameDateFollowsTheListOrder`
- [x] Page (2026-12-18, second part): SCO issues section (SCO's data API, by KPI, each issue
      labelled with its shipment, store order or lot; the humidity issues the pipeline closed);
      stock against the inventory thresholds of the dataset (below the minimum in shippable stock,
      with the supply on its way, a Today action; over the maximum, with what expires within 21
      days) and stock by days left before expiry (`CrunchCo.Inventory.StockLevels`,
      `StockLevelsTest`); Who to order from: every supplier of a reorder compared on its record,
      the most reliable one that arrives in time recommended (`RankSuppliers`, two tests in
      `PlanningTest`), the suggested reorder follows it; a verb on the key figures that need action;
      the Today actions sorted by severity
- [x] Logo and themes (2026-12-18): the CrunchCo logo on the page, its sign-in box and the API
      documentation page; four themes picked in the toolbar and kept in the browser: CrunchCo (the
      logo blue #176dd4 and orange #f16b29, validated for color-blind separation on white; default),
      Light, Dark, Holiday (pine green, cranberry and gold around the data); the status colors
      never change
- [ ] IPM 1.0.3 (2026-12-18): the package with the new page, the stock levels, the supplier options
      and the FEFO fix; to publish with "Add new release" on Open Exchange, then test from the registry
- [x] Community idea DPI-I-767 (2026-12-14): `/api/docs` builds the OpenAPI document of every REST
      application of the namespace from its dispatch class (spec-first: its spec; code-first: UrlMap,
      comments, parameters and status codes from the code), `/crunchco/docs.html` = Swagger UI 5.36.0
      with Try it out (tested on our API and SCO's data API); `OpenAPITest`
- [ ] Bonuses without code: SCO bug reports (KPI engine %request dump, KPI percentages rounded up,
      closeIssueWithComment without closeTime, DeleteKpiDefinition fails without %response, image keeps
      the IPM 0.10.7 data without its code: IPM in the SC namespace fails with ERROR #5770, no registry), video, articles, survey, online demo (email
      openexchange.team@intersystems.com for the 20 Developer Cloud credits)
- [x] README: "work in progress" banner removed (2026-12-15)
- [ ] Bonus table: fill in the rows left (IPM after publication, then the bonuses without code)
- [ ] Open Exchange listing with the same TL;DR as the README

## 7. Business Intelligence Visualization: Power BI (2026-12-14/15)

- [x] SQL port: the container publishes its superserver on host port 41972 (`CRUNCHCO_SQL_PORT`),
      not 1972, so that it does not collide with a locally installed IRIS
- [x] Eight SQL views (`CrunchCo.Views`, schema `CrunchCo_Views`) and SQL functions applying the
      rules of the cubes and KPIs at the as-of date; the 11 key figures of the briefing come out
      the same from the views; tests `ViewsTest` (rules, one row per source record, same late
      shipments as `/v1/supply/late`, same orders at risk as the packing plan)
- [x] Power BI project in `powerbi/` (PBIP, TMDL + PBIR, ODBC with Server/Port/Namespace
      parameters): 8 tables, 2 relationships, 30 measures, 5 pages; opens in Power BI Desktop
- [x] Interactive (bonus rule: "helps Sam make a decision"): slicers by supplier, product, zone and
      store; decision cards "Supplier to call first" and "Next lot to pack (FEFO)"
- [x] First refresh with data, every page checked with and without a slicer selection; fixes:
      22 weather readings stored with shifted columns (ODBC error 22018) deleted, valid visual
      types, unique visual names, wrapped table columns, zone colours shared by the two humidity
      charts, cards show 0 instead of blank
- [x] Views: purchase order and products of each supplier shipment, products that block a store
      order, KPI label of each issue (tests in `ViewsTest`)
- [x] Screenshots (report canvas only) in the README, bonus table row
