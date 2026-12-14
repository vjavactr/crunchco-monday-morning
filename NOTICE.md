# Third-party material

`dataset-crunchco/` is our own dataset (MIT, like the rest of this repository).

The logo, the banner and the favicon (`docs/images/`, `web/assets/favicon.png`) are original
artwork made for this project with an AI image generator (ChatGPT); the banner text is set
with Segoe UI. MIT, like the rest of this repository.

## dataset/*.csv (downloaded, not included)

`scripts/fetch-dataset.sh` downloads them from https://github.com/isc-chlangle/sc-developer-contest-setup
(commit 90f15b9).

MIT License - Copyright (c) 2026 InterSystems Corporation

## webgateway/CSP.conf, webgateway/CSP.ini, docker-compose.yml (base)

From https://github.com/intersystems-community/sco-community-setup-example

MIT License - Copyright (c) 2026 InterSystems Developer Community

## web/assets/echarts.min.js

Apache ECharts 6.1.0, https://echarts.apache.org

Apache License 2.0 - full text in [web/LICENSE-echarts.txt](web/LICENSE-echarts.txt). The file is
distributed unmodified.

## web/assets/swagger-ui/

Swagger UI 5.36.0 (npm package `swagger-ui-dist`, checked against its npm integrity hash),
https://github.com/swagger-api/swagger-ui - Copyright 2020-2021 SmartBear Software Inc.

Apache License 2.0 - full text in [web/assets/swagger-ui/LICENSE](web/assets/swagger-ui/LICENSE),
notice in [web/assets/swagger-ui/NOTICE](web/assets/swagger-ui/NOTICE). Only `swagger-ui.css` is
modified: one non-breaking space written as the CSS escape `\00a0`, because IRIS serves static
files as ISO-8859-1.

## SCO Workbench

Not included: `scripts/install-workbench.sh` clones https://github.com/intersystems-community/sco-workbench
(MIT) into `sco-workbench/`, which is not part of this repository.

Both MIT licenses grant permission to use, copy, modify and distribute the material, provided the
copyright notice and the permission notice are included. The full MIT text is in [LICENSE](LICENSE).
