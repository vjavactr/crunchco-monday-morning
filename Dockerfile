# CrunchCo Monday Morning - online demo image, for InterSystems Developer Cloud
# (https://cloud.sandbox.developer.intersystems.com/), which builds this file on every push.
# One self-contained SCO container: CrunchCo is installed at build time, and the web server built
# into the SCO image serves the page, the APIs and the weather mock (cloud/httpd-local.conf).
# Sign in with the read-only demo account (user demo, password demo, cloud/CloudDemo.cls); the
# predefined accounts get a random password, so the default SYS one does not work here. On Developer
# Cloud, superuser opens with the password of the deployment shown on the project page.
#
# For a local install use docker-compose.yml and scripts/install.sh instead. Local test of this image:
#   docker build -t crunchco-demo . && docker run -d -p 52780:52773 crunchco-demo
#   then open http://localhost:52780/ once the container is healthy
ARG SCO_IMAGE=containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3
FROM ${SCO_IMAGE}

COPY --chown=irisowner:irisowner src /opt/crunchco/src
COPY --chown=irisowner:irisowner dataset /opt/crunchco/dataset
COPY --chown=irisowner:irisowner dataset-crunchco /opt/crunchco/dataset-crunchco
COPY --chown=irisowner:irisowner kpi /opt/crunchco/kpi
COPY --chown=irisowner:irisowner web /opt/crunchco/web
COPY --chown=irisowner:irisowner weather-mock /opt/crunchco/weather-mock
COPY --chown=irisowner:irisowner cloud /opt/crunchco/cloud
COPY --chown=irisowner:irisowner cloud/httpd-local.conf /usr/irissys/httpd/conf/httpd-local.conf

USER irisowner

# The sign-in boxes of the two pages suggest the demo account; the link to the SCO Workbench
# dashboard goes (a separate Node.js container, scripts/install-workbench.sh, not hosted here); the
# portal link opens the production monitor, the portal page the demo account can see
RUN cd /opt/crunchco/web \
    && sed -i -e 's#The demo instance uses superuser / SYS\.#This online demo uses demo / demo (read only).#' \
              -e 's#required value="superuser"#required value="demo"#' index.html docs.html \
    && sed -i -e '/id="workbench-link"/d' \
              -e 's#<a id="portal-link" href="[^"]*"\(.*\)>SCO portal</a>#<a id="portal-link" href="/csp/sc/EnsPortal.ProductionMonitor.zen?$NAMESPACE=SC"\1>Production monitor</a>#' index.html \
    && grep -q 'value="demo"' index.html && grep -q 'value="demo"' docs.html && ! grep -q 'workbench-link' index.html \
    && grep -q 'EnsPortal.ProductionMonitor.zen?$NAMESPACE=SC".*>Production monitor<' index.html

# Same installer as scripts/install.sh (dataset download, models, cubes, KPIs, web applications,
# production items), then the demo settings of cloud/CloudDemo.cls
RUN iris start IRIS quietly \
    && iris session IRIS -U SC < /opt/crunchco/cloud/build.script \
    && iris stop IRIS quietly
