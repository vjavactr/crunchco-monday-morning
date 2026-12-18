/* Monday Morning - renders GET api/v1/briefing. Every label from the data goes through textContent. */
(function () {
  'use strict';

  var API = '/api/crunchco/v1/briefing';
  var AUTH_KEY = 'crunchco-auth';
  var LIST_SIZE = 10;
  var EXPOSED_SIZE = 6;
  var root = document.getElementById('app');
  var charts = {};
  var data = null;

  // ---------- helpers ----------
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = String(text);
    return e;
  }
  function cssVar(name) { return getComputedStyle(root).getPropertyValue(name).trim(); }
  // fixed: always show the digits (46.0, not 46), so that the values of a column line up
  function num(n, digits, fixed) {
    if (n == null || n === '') return '\u2013';
    var d = digits == null ? 0 : digits;
    return Number(n).toLocaleString('en-US', { minimumFractionDigits: fixed ? d : 0, maximumFractionDigits: d });
  }
  function pct(n) { return n == null || n === '' ? '\u2013' : num(n, 1, true) + '%'; }
  function money(n) {
    if (n == null) return '\u2013';
    if (n >= 1e6) return '$' + num(n / 1e6, 1, true) + 'M';
    if (n >= 1e4) return '$' + num(n / 1e3, 1, true) + 'K';
    return '$' + num(n, 0);
  }
  function days(n) { return num(n, 1, true) + ' d'; }
  function celsius(n) { return n == null ? '\u2013' : num(n, 1, true) + ' \u00b0C'; }
  function weekdayTime(ts) {
    // "2026-12-11 07:00:00" (warehouse local time) -> "Fri 07:00", without time zone conversion
    var p = String(ts).split(/[- :]/);
    var d = new Date(Date.UTC(+p[0], +p[1] - 1, +p[2]));
    return ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][d.getUTCDay()] + ' ' + p[3] + ':' + p[4];
  }
  function longDate(iso) {
    var p = String(iso).split('-');
    var d = new Date(Date.UTC(+p[0], +p[1] - 1, +p[2]));
    return d.toLocaleDateString('en-US', { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric', timeZone: 'UTC' });
  }

  // ---------- status: always an icon and a label ----------
  var SVG = 'http://www.w3.org/2000/svg';
  var ICONS = {
    good: 'M8 1a7 7 0 1 1 0 14A7 7 0 0 1 8 1zm3.2 4.6L7 9.8 4.8 7.6 3.7 8.7 7 12l5.3-5.3z',
    warning: 'M8 1a7 7 0 1 1 0 14A7 7 0 0 1 8 1zm-.9 3v5h1.8V4zm0 6.5v1.8h1.8v-1.8z',
    serious: 'M8 1.5 15 14H1zm-.9 4v4.2h1.8V5.5zm0 5.5v1.7h1.8V11z',
    critical: 'M8 1.5 15 14H1zm-.9 4v4.2h1.8V5.5zm0 5.5v1.7h1.8V11z'
  };
  function statusIcon(level) {
    var svg = document.createElementNS(SVG, 'svg');
    svg.setAttribute('viewBox', '0 0 16 16');
    svg.setAttribute('class', 'status-icon');
    svg.setAttribute('aria-hidden', 'true');
    var path = document.createElementNS(SVG, 'path');
    path.setAttribute('d', ICONS[level]);
    path.setAttribute('fill', 'currentColor');
    path.setAttribute('fill-rule', 'evenodd');
    svg.appendChild(path);
    return svg;
  }
  function statusChip(level, label) {
    var span = el('span', 'status status-' + level);
    span.appendChild(statusIcon(level));
    span.appendChild(document.createTextNode(label));
    return span;
  }
  var KPI_STATUS = { ok: ['good', 'On track'], watching: ['warning', 'Watch'], warning: ['critical', 'Act now'] };
  var ACTION_STATUS = { critical: ['critical', 'Critical'], serious: ['serious', 'Important'], warning: ['warning', 'Watch'] };

  // ---------- tables ----------
  function table(columns, rows) {
    var t = el('table');
    var thead = el('thead'), tr = el('tr');
    columns.forEach(function (c) { tr.appendChild(el('th', c.num ? 'num' : null, c.label)); });
    thead.appendChild(tr);
    t.appendChild(thead);
    var tbody = el('tbody');
    rows.forEach(function (r) {
      var row = el('tr');
      columns.forEach(function (c) {
        var td = el('td', c.num ? 'num' : (c.nowrap ? 'nowrap' : null));
        var v = c.value(r);
        if (v instanceof Node) td.appendChild(v); else td.textContent = v;
        row.appendChild(td);
      });
      tbody.appendChild(row);
    });
    t.appendChild(tbody);
    return t;
  }
  function withNote(main, note) {
    var f = document.createDocumentFragment();
    f.appendChild(document.createTextNode(main));
    if (note) { f.appendChild(el('br')); f.appendChild(el('span', 'muted', note)); }
    return f;
  }
  function fill(id, node, foot) {
    var box = document.getElementById(id);
    box.replaceChildren(node);
    if (foot) box.appendChild(el('p', 'list-foot', foot));
  }

  // ---------- sections ----------
  function renderHeader() {
    document.getElementById('location').textContent = data.location.name;
    document.getElementById('asof').textContent = 'data as of ' + longDate(data.asOf);
    document.getElementById('generated').textContent = 'Generated ' + data.generatedAt + '.';
  }

  // ---------- the morning in one look ----------
  var SEVERITY_RANK = { critical: 3, serious: 2, warning: 1 };
  function lowerFirst(s) { return /^[A-Z][a-z]/.test(s) ? s.charAt(0).toLowerCase() + s.slice(1) : s; }
  function plural(n, one, many) { return num(n) + ' ' + (n === 1 ? one : many); }
  function renderHero() {
    var acts = data.actions, status = document.getElementById('headline-status');
    status.replaceChildren();
    if (!acts.length) {
      status.appendChild(statusChip('good', 'All clear'));
      document.getElementById('headline').textContent = 'Nothing urgent this morning.';
      document.getElementById('hero-sub').textContent = 'The key figures below are on track or only to watch.';
      return;
    }
    var first = acts[0], s = ACTION_STATUS[first.severity] || ACTION_STATUS.warning;
    status.appendChild(statusChip(s[0], s[1]));
    document.getElementById('headline').textContent = first.title + '.';
    var rest = acts.slice(1), parts = [];
    var critical = rest.filter(function (a) { return a.severity === 'critical'; });
    if (critical.length) parts.push('Also critical: ' + lowerFirst(critical[0].title) + (critical.length > 1 ? ', and ' + plural(critical.length - 1, 'more', 'more') : '') + '.');
    var important = rest.filter(function (a) { return a.severity === 'serious'; }).length;
    var watch = rest.filter(function (a) { return a.severity === 'warning'; }).length;
    var then = [];
    if (important) then.push(plural(important, 'important action', 'important actions'));
    if (watch) then.push(num(watch) + ' to watch');
    if (then.length) {
      var t = then.join(' and ') + ' in the list below.';
      parts.push(critical.length ? 'Then ' + t : t.charAt(0).toUpperCase() + t.slice(1));
    }
    var sub = document.getElementById('hero-sub');
    sub.textContent = parts.join(' ');
    if (data.issues && data.issues.open) {
      var link = el('a', null, 'SCO has ' + plural(data.issues.open, 'open issue', 'open issues') + ' behind these figures');
      link.href = '#issues';
      sub.appendChild(document.createTextNode(parts.length ? ' ' : ''));
      sub.appendChild(link);
      sub.appendChild(document.createTextNode('.'));
    }
  }

  // ---------- today's list: Done boxes kept in this browser, per as-of date ----------
  function doneKey() { return 'crunchco-done:' + data.asOf; }
  function actionKey(a) { return a.section + '|' + a.title; }
  function doneSet() { try { return JSON.parse(localStorage.getItem(doneKey()) || '{}'); } catch (e) { return {}; } }
  function saveDone(set) { try { localStorage.setItem(doneKey(), JSON.stringify(set)); } catch (e) { /* private mode */ } }
  // Where each action is acted upon on the page
  function actionTarget(a) {
    switch (a.section) {
      case 'humidity': return ['#exposed-head', 'Show the lots'];
      case 'expired': return ['#expired', 'List the lots'];
      case 'plan': return /^Order /.test(a.title) ? ['#supplier-options', 'Compare suppliers'] : ['#risk-head', 'See the orders'];
      case 'levels': return ['#levels-head', 'See the levels'];
      case 'stock': return ['#next-lot', 'Find the next lot'];
      case 'supply': return ['#supply', 'See the shipments'];
      case 'orders': return ['#orders', 'See the orders'];
      default: return ['#' + a.section, 'Details'];
    }
  }
  // Section of the menu each action belongs to
  var NAV_OF = { humidity: 'humidity', expired: 'stock', stock: 'stock', levels: 'stock', plan: 'plan', supply: 'supply', orders: 'orders' };

  function renderActions() {
    var list = document.getElementById('actions');
    list.replaceChildren();
    if (!data.actions.length) {
      list.appendChild(el('li', 'action empty', 'Nothing urgent today.'));
      renderProgress();
      return;
    }
    var done = doneSet();
    data.actions.forEach(function (a, i) {
      var s = ACTION_STATUS[a.severity] || ACTION_STATUS.warning;
      var li = el('li', 'action');
      if (done[actionKey(a)]) li.classList.add('is-done');
      li.appendChild(el('span', 'action-num', i + 1));
      li.appendChild(statusChip(s[0], s[1]));
      var body = el('div');
      body.appendChild(el('div', 'action-title', a.title));
      body.appendChild(el('div', 'action-detail', a.detail));
      li.appendChild(body);
      var tools = el('div', 'action-tools');
      var target = actionTarget(a);
      var go = el('a', 'tool', target[1]);
      go.href = target[0];
      tools.appendChild(go);
      var label = el('label', 'done');
      var box = el('input');
      box.type = 'checkbox';
      box.checked = !!done[actionKey(a)];
      box.setAttribute('aria-label', 'Done: ' + a.title);
      box.addEventListener('change', function () {
        var set = doneSet();
        if (box.checked) set[actionKey(a)] = true; else delete set[actionKey(a)];
        saveDone(set);
        li.classList.toggle('is-done', box.checked);
        renderProgress();
      });
      label.appendChild(box);
      label.appendChild(document.createTextNode('Done'));
      tools.appendChild(label);
      li.appendChild(tools);
      list.appendChild(li);
    });
    renderProgress();
  }

  // "3 of 7 done", and on the menu the actions left in each section, with the most severe status
  function renderProgress() {
    var done = doneSet(), left = {}, total = data.actions.length, count = 0;
    data.actions.forEach(function (a) {
      if (done[actionKey(a)]) { count++; return; }
      var nav = NAV_OF[a.section] || a.section;
      var e = left[nav] || (left[nav] = { n: 0, severity: 'warning' });
      e.n++;
      if ((SEVERITY_RANK[a.severity] || 0) > SEVERITY_RANK[e.severity]) e.severity = a.severity;
    });
    document.getElementById('progress').textContent = total ? count + ' of ' + total + ' done' : '';
    document.querySelectorAll('#sections a').forEach(function (link) {
      var key = link.getAttribute('data-section'), old = link.querySelector('.badge');
      if (old) old.remove();
      var badge;
      if (key === 'today') {
        if (!total) return;
        badge = el('span', 'badge', total - count);
        badge.setAttribute('aria-label', (total - count) + ' left to do');
      } else if (key === 'issues') {
        if (!data.issues || !data.issues.open) return;
        badge = el('span', 'badge', num(data.issues.open));
        badge.setAttribute('aria-label', plural(data.issues.open, 'open issue', 'open issues') + ' in SCO');
      } else {
        var e = left[key];
        if (!e) return;
        var s = ACTION_STATUS[e.severity] || ACTION_STATUS.warning;
        badge = el('span', 'badge status-' + s[0]);
        badge.appendChild(statusIcon(s[0]));
        badge.appendChild(document.createTextNode(e.n));
        badge.setAttribute('aria-label', plural(e.n, 'action', 'actions') + ' left, the most severe ' + s[1]);
      }
      link.appendChild(badge);
    });
  }

  // The menu shows the section in view
  function watchSections() {
    if (!('IntersectionObserver' in window)) return;
    var links = {};
    document.querySelectorAll('#sections a').forEach(function (a) { links[a.getAttribute('data-section')] = a; });
    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (!e.isIntersecting) return;
        Object.keys(links).forEach(function (k) { links[k].removeAttribute('aria-current'); });
        if (links[e.target.id]) links[e.target.id].setAttribute('aria-current', 'true');
      });
    }, { rootMargin: '-45% 0px -50% 0px' });
    Object.keys(links).forEach(function (k) { var s = document.getElementById(k); if (s) observer.observe(s); });
  }

  var TILES = [
    { key: 'supplierOnTime', label: 'Supplier on-time rate', fmt: pct, unit: '%' },
    { key: 'lateShipments', label: 'Late shipments in transit', fmt: num },
    { key: 'storeOnTime', label: 'Store orders on time', fmt: pct, unit: '%' },
    { key: 'lateOrders', label: 'Late store orders', fmt: num },
    { key: 'ordersAtRisk', label: 'Orders that cannot be packed on time', fmt: num },
    { key: 'expiringSoon', label: 'Stock expiring within 3 weeks', fmt: pct, unit: '%' },
    { key: 'expiredLots', label: 'Expired lots in stock', fmt: num },
    { key: 'humidityNow', label: 'Draft zone humidity now', fmt: pct, unit: '%' }
  ];
  // What to do about a key figure that is not on track
  var TILE_HINTS = {
    supplierOnTime: 'chase late suppliers', lateShipments: 'chase the shipments', storeOnTime: 'pack late orders first',
    lateOrders: 'ship the oldest first', ordersAtRisk: 'see the packing plan', expiringSoon: 'pack the oldest first',
    expiredLots: 'pull them off the shelves', humidityNow: 'move the sensitive lots'
  };
  function thresholdNote(k, unit) {
    if (k.watching == null || k.warning == null) return '';
    unit = unit || '';
    if (k.warning < k.watching) return 'Target ' + k.watching + unit + ' or more';
    return k.watching === 0 ? 'Target 0, alert above ' + k.warning : 'Alert above ' + k.warning + unit;
  }
  function renderTiles() {
    var box = document.getElementById('tiles');
    box.replaceChildren();
    TILES.forEach(function (t) {
      var k = data.kpis[t.key];
      var tile = el('div', 'tile');
      tile.appendChild(el('div', 'tile-label', t.label));
      tile.appendChild(el('div', 'tile-value', k.error ? 'n/a' : t.fmt(k.value)));
      var s = KPI_STATUS[k.status];
      if (s && k.status !== 'ok' && TILE_HINTS[t.key]) {
        var line = el('div', 'tile-status');
        line.appendChild(statusChip(s[0], s[1]));
        line.appendChild(el('span', 'tile-hint', TILE_HINTS[t.key]));
        tile.appendChild(line);
      } else if (s) tile.appendChild(statusChip(s[0], s[1]));
      var notes = [thresholdNote(k, t.unit)];
      if (t.key === 'humidityNow') notes.push(num(data.kpis.humidHours.value) + ' humid hours in the next 48 h');
      var issues = data.issues.byKpi[k.name];
      if (issues) notes.push(num(issues) + ' open issues in SCO');
      tile.appendChild(el('div', 'tile-note', notes.filter(Boolean).join(' \u00b7 ')));
      box.appendChild(tile);
    });
  }

  function renderLists() {
    var h = data.humidity;
    var zones = h.zones || [];
    var zoneName = {};
    zones.forEach(function (z) { zoneName[z.zoneId] = z.name; });
    var LEVEL = { HIGH: ['critical', 'High'], WATCH: ['warning', 'Watch'], OK: ['good', 'OK'] };
    document.getElementById('zones-note').textContent = zones.length ? 'now: zone sensors; forecast: zone models' : '';
    if (zones.length) {
      fill('zones', table([
        { label: 'Zone', value: function (r) { return r.name; } },
        { label: 'Now', num: true, value: function (r) { return pct(r.assessment.currentHumidity); } },
        { label: 'Peak 48 h', num: true, value: function (r) { return pct(r.assessment.maxForecastHumidity); } },
        { label: 'Humid h', num: true, value: function (r) { return num(r.assessment.forecastHoursAboveHigh); } },
        { label: 'Sensitive lots', num: true, value: function (r) { return num(r.sensitiveLots); } },
        { label: 'Status', value: function (r) { var s = LEVEL[r.assessment.level] || LEVEL.OK; return statusChip(s[0], s[1]); } }
      ], zones));
    } else {
      document.getElementById('zones').replaceChildren(el('p', 'muted', 'No zones defined: the warehouse is assessed as one draft zone.'));
    }
    var actions = document.getElementById('humidity-actions');
    actions.replaceChildren();
    (h.recommendedActions || []).forEach(function (a) { actions.appendChild(el('li', null, a)); });
    var lots = h.exposedLots || [];
    var qty = lots.reduce(function (s, l) { return s + l.availableQuantity; }, 0);
    document.getElementById('exposed-note').textContent = lots.length ? lots.length + ' lots, ' + num(qty) + ' units in the zones on watch or high' : 'none';
    if (!lots.length) {
      document.getElementById('exposed-lots').replaceChildren(el('p', 'muted', 'No humidity-sensitive lot is in a zone at risk.'));
    } else {
      fill('exposed-lots', table([
        { label: 'Product', value: function (r) { return withNote(r.product || r.item, r.category); } },
        { label: 'Zone', value: function (r) { return zoneName[r.zone] || r.zone || '\u2013'; } },
        { label: 'Expires', value: function (r) { return r.expirationDate; } },
        { label: 'Units', num: true, value: function (r) { return num(r.availableQuantity); } }
      ], lots.slice(0, EXPOSED_SIZE)), lots.length > EXPOSED_SIZE ? 'Most exposed zone first, then soonest expiry. ' + (lots.length - EXPOSED_SIZE) + ' more lots in GET /api/crunchco/v1/humidity/status.' : 'Most exposed zone first, then soonest expiry.');
    }

    var ex = data.expiredLots;
    document.getElementById('expired-note').textContent = ex.count + ' lots, ' + num(ex.quantity) + ' units';
    fill('expired-lots', table([
      { label: 'Product', value: function (r) { return r.product; } },
      { label: 'Expired on', value: function (r) { return r.expirationDate; } },
      { label: 'Days ago', num: true, value: function (r) { return num(r.daysExpired); } },
      { label: 'Units', num: true, value: function (r) { return num(r.quantity); } }
    ], ex.items));

    var ls = data.lateSupply;
    document.getElementById('supply-note').textContent = ls.summary.inTransitLines + ' lines in transit, ' + ls.summary.notShippedLines + ' not shipped';
    fill('late-supply', table([
      { label: 'Supplier', value: function (r) { return r.supplier; } },
      { label: 'Product', value: function (r) { return withNote(r.product, 'in ' + r.usedInBaskets.length + ' baskets'); } },
      { label: 'State', value: function (r) { return r.type === 'inTransit' ? 'In transit' : 'Not shipped'; } },
      { label: 'Late', num: true, value: function (r) { return days(r.daysLate); } },
      { label: 'Units', num: true, value: function (r) { return num(r.quantity); } },
      { label: 'Stock left', num: true, value: function (r) { return r.stockOut ? statusChip('critical', 'None') : num(r.shippableStock); } }
    ], ls.items.slice(0, LIST_SIZE)), 'Stock left: shippable units of the product (in stock, more than 21 days of shelf life).');

    var lo = data.lateOrders;
    document.getElementById('orders-note').textContent = lo.count + ' orders, ' + money(lo.value);
    var STATE = { Open: 'Not shipped', FullShip: 'In transit', PartialShip: 'Partly shipped' };
    fill('late-orders', table([
      { label: 'Store', value: function (r) { return r.store; } },
      { label: 'State', value: function (r) { return STATE[r.status] || r.status; } },
      { label: 'Committed', value: function (r) { return r.committedDeliveryDate; } },
      { label: 'Late', num: true, value: function (r) { return days(r.daysLate); } },
      { label: 'Value', num: true, value: function (r) { return money(r.value); } }
    ], lo.items), lo.count > lo.items.length ? 'Most late first, ' + lo.items.length + ' of ' + lo.count + '.' : '');
  }

  function shortName(name) { return String(name).replace(/\s*\(.*\)\s*$/, ''); }
  function weekLabel(iso) {
    var p = String(iso).split('-');
    return ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][+p[1] - 1] + ' ' + (+p[2]);
  }
  function renderPlanLists() {
    var p = data.planning;
    document.getElementById('reorders-note').textContent = p.reorders.length ? 'to cover the demand plan until ' + weekLabel(p.horizon) : 'none needed';
    fill('reorders', table([
      { label: 'Component', value: function (r) { return withNote(shortName(r.product), 'short from the week of ' + weekLabel(r.firstShortWeek)); } },
      { label: 'Order', num: true, value: function (r) { return num(r.suggestedOrder.quantity); } },
      { label: 'From', value: function (r) { return withNote(r.suggestedOrder.supplier, 'about ' + num(r.suggestedOrder.leadTimeDays) + ' days'); } },
      { label: 'Order by', nowrap: true, value: function (r) { return r.suggestedOrder.urgent ? statusChip('critical', 'Now') : weekdayTime(r.suggestedOrder.orderBy + ' 00:00:00').slice(0, 3) + ' ' + weekLabel(r.suggestedOrder.orderBy); } }
    ], p.reorders), 'Supplier: the most reliable one that arrives before the component runs short; see Who to order from.');

    var s = p.summary;
    document.getElementById('risk-note').textContent = s.atRisk + ' of ' + s.planned + ' open orders';
    var box = document.getElementById('orders-at-risk');
    if (!p.orders.length) { box.replaceChildren(el('p', 'muted', 'Every open store order can be packed on its ship date.')); return; }
    fill('orders-at-risk', table([
      { label: 'Store', value: function (r) { return r.store; } },
      { label: 'Ship date', value: function (r) { return r.shipDate; } },
      { label: 'Can pack on', value: function (r) { return r.packDate ? r.packDate : statusChip('critical', 'No supply'); } },
      { label: 'Short', value: function (r) { return r.blocking.map(function (b) { return shortName(b.product) + ' (' + num(b.shortfall) + ')'; }).join(', '); } }
    ], p.orders), s.atRisk > p.orders.length ? 'First ' + p.orders.length + ' of ' + s.atRisk + ', by ship date. SCO raises one issue per order.' : 'SCO raises one issue per order.');
  }

  // ---------- charts ----------
  function dayLabel(iso) { return iso ? weekdayTime(iso + ' 00:00:00').slice(0, 3) + ' ' + weekLabel(iso) : '–'; }
  function compact(n) { return n >= 1e4 ? num(n / 1e3, 1, true) + 'K' : num(n); }

  // ---------- stock levels: the inventory thresholds of the dataset ----------
  function renderLevels() {
    var lv = data.stockLevels;
    if (!lv) return;
    var below = lv.belowMinimum || [], over = lv.overMaximum || [];
    document.getElementById('below-note').textContent = below.length ? plural(below.length, 'component', 'components') : '';
    fill('below-min', below.length ? table([
      { label: 'Component', value: function (r) { return r.product; } },
      { label: 'Shippable', num: true, value: function (r) { return num(r.shippable); } },
      { label: 'Minimum', num: true, value: function (r) { return num(r.minimum); } },
      { label: 'On the way', num: true, value: function (r) { return withNote(num(r.onTheWay), r.nextArrival ? 'from ' + dayLabel(r.nextArrival) : null); } },
      { label: 'Status', value: function (r) { return r.covered ? statusChip('good', 'Covered') : (r.reorderPlanned ? statusChip('warning', 'Reorder planned') : statusChip('critical', 'Restock')); } }
    ], below) : el('p', 'muted', 'Every component has at least its minimum in shippable stock.'),
      'Shippable: lots with ' + lv.minShelfLifeDays + ' days of shelf life or more. Covered: that stock and the supply on its way reach the minimum of the inventory thresholds.');
    document.getElementById('over-note').textContent = over.length ? plural(over.length, 'component', 'components') : '';
    fill('over-max', over.length ? table([
      { label: 'Component', value: function (r) { return r.product; } },
      { label: 'Not expired', num: true, value: function (r) { return num(r.stock); } },
      { label: 'Maximum', num: true, value: function (r) { return num(r.maximum); } },
      { label: 'Expires within ' + lv.minShelfLifeDays + ' d', num: true, value: function (r) { return r.expiringSoon ? statusChip('warning', num(r.expiringSoon)) : '0'; } }
    ], over.slice(0, LIST_SIZE)) : el('p', 'muted', 'No component is over its maximum.'),
      'What expires within ' + lv.minShelfLifeDays + ' days can no longer ship: pack it first or mark it down.' + (over.length > LIST_SIZE ? ' First ' + LIST_SIZE + ' of ' + over.length + '.' : ''));
  }

  // ---------- stock by days left before expiry ----------
  var LADDER = { expired: ['critical', 'Expired', '--status-critical'], tooSoonToShip: ['warning', 'Too soon to ship', '--status-warning'], canShip: ['good', 'Can ship', '--series-1'] };
  function ladderChart() {
    var lv = data.stockLevels;
    if (!lv) return;
    var rows = lv.ladder || [], order = ['expired', 'tooSoonToShip', 'canShip'];
    var o = baseOption();
    o.grid = { left: 8, right: 16, top: 40, bottom: 8, containLabel: true };
    o.legend = { top: 0, left: 0, icon: 'roundRect', itemWidth: 12, itemHeight: 12, textStyle: { color: cssVar('--text-secondary') }, data: order.map(function (k) { return LADDER[k][1]; }) };
    o.tooltip.trigger = 'item';
    o.tooltip.formatter = function (p) { var r = rows[p.dataIndex]; return tooltipBox(num(r.quantity) + ' units', r.label + ': ' + LADDER[r.status][1], plural(r.lots, 'lot', 'lots')); };
    o.xAxis = { type: 'category', data: rows.map(function (r) { return r.label; }), axisTick: { show: false }, axisLine: { lineStyle: { color: cssVar('--baseline') } }, axisLabel: { color: cssVar('--text-secondary'), interval: 0, fontSize: 11 } };
    o.yAxis = { type: 'value', axisLabel: { color: cssVar('--text-secondary'), formatter: function (v) { return compact(v); } }, splitLine: { lineStyle: { color: cssVar('--gridline') } } };
    o.series = order.map(function (k) {
      return {
        type: 'bar', name: LADDER[k][1], stack: 'units', barMaxWidth: 36,
        data: rows.map(function (r) { return r.status === k ? r.quantity : '-'; }),
        itemStyle: { color: cssVar(LADDER[k][2]), borderRadius: [4, 4, 0, 0] },
        label: { show: true, position: 'top', color: cssVar('--text-primary'), formatter: function (p) { return p.value ? compact(p.value) : ''; } }
      };
    });
    draw('ladder', o);
    tableView('ladder', [
      { label: 'Days left', value: function (r) { return r.label; } },
      { label: 'Status', value: function (r) { var s = LADDER[r.status]; return statusChip(s[0], s[1]); } },
      { label: 'Lots', num: true, value: function (r) { return num(r.lots); } },
      { label: 'Units', num: true, value: function (r) { return num(r.quantity); } }
    ], rows);
    var soon = rows.filter(function (r) { return r.status === 'tooSoonToShip'; }).reduce(function (t, r) { return t + r.quantity; }, 0);
    document.getElementById('ladder-note').textContent = 'A lot needs ' + lv.minShelfLifeDays + ' days of shelf life left to ship: ' + num(soon) + ' units have less and cannot ship any more, the expired ones aside.';
  }

  // ---------- who to order from: the supplier options of each reorder ----------
  function setupOptions() {
    var select = document.getElementById('options-component'), reorders = data.planning.reorders || [], previous = select.value;
    select.replaceChildren();
    reorders.forEach(function (r) {
      var o = el('option', null, r.product + ' (short from the week of ' + weekLabel(r.firstShortWeek) + ')');
      o.value = r.component;
      select.appendChild(o);
    });
    if (reorders.some(function (r) { return r.component === previous; })) select.value = previous;
    renderOptions();
  }
  function renderOptions() {
    var out = document.getElementById('options-result'), component = document.getElementById('options-component').value;
    var r = (data.planning.reorders || []).filter(function (x) { return x.component === component; })[0];
    out.replaceChildren();
    if (!r) { out.appendChild(el('p', 'muted', 'Nothing to reorder on the demand plan.')); return; }
    var options = r.supplierOptions || [];
    if (!options.length) { out.appendChild(el('p', 'muted', 'No supplier has delivered this component yet.')); return; }
    var best = options[0], answer = el('p', 'lot-answer');
    answer.appendChild(statusChip('good', 'Recommended'));
    answer.appendChild(el('strong', null, ' ' + best.supplier));
    answer.appendChild(document.createTextNode(': order ' + num(r.suggestedOrder.quantity) + ' by ' + dayLabel(best.orderBy) +
      (best.inTime ? ', the most reliable supplier that arrives before the week of ' + weekLabel(r.firstShortWeek) + ', when the component runs short'
                   : '; no supplier arrives before the week of ' + weekLabel(r.firstShortWeek) + ', it is the first to arrive') +
      ' (on time ' + pct(best.onTimeRate) + ', about ' + days(best.leadTimeDays) + ' from order to arrival).'));
    out.appendChild(answer);
    var costs = options.map(function (o) { return o.cost; });
    var sameCost = costs.every(function (c) { return c != null && c === costs[0]; });
    var columns = [
      { label: 'Supplier', value: function (o) { return o.supplier; } },
      { label: 'On time', num: true, value: function (o) { return pct(o.onTimeRate); } },
      { label: 'Average delay', num: true, value: function (o) { return days(o.averageDelayDays); } },
      { label: 'Order to arrival', num: true, value: function (o) { return days(o.leadTimeDays); } },
      { label: 'Order by', nowrap: true, value: function (o) { return o.urgent ? statusChip('critical', 'Today') : dayLabel(o.orderBy); } },
      { label: 'Arrives if ordered today', nowrap: true, value: function (o) { return dayLabel(o.arrivesBy); } }
    ];
    if (!sameCost) columns.push({ label: 'Cost', num: true, value: function (o) { return o.cost == null ? '–' : money(o.cost); } });
    columns.push({ label: 'Status', value: function (o) { return o.recommended ? statusChip('good', 'Recommended') : (o.inTime ? el('span', null, 'In time') : statusChip('critical', 'Too late')); } });
    out.appendChild(table(columns, options));
    out.appendChild(el('p', 'list-foot', (sameCost ? 'Cost: about ' + money(costs[0]) + ' at every supplier (average unit price paid on their past orders). ' : '') +
      'Order to arrival: the average of their past purchase orders, delays included; on time: delivered by the committed arrival, 24 h tolerance.'));
  }

  // ---------- SCO issues: Issue Management, read through SCO's data API ----------
  var SCO_ISSUES = '/api/SC/scdata/v1/issues';
  var ISSUE_GROUPS = {
    CrunchCoLateShipmentsInTransit: ['Late shipments in transit', '#supply'],
    CrunchCoOrdersAtRisk: ['Store orders that cannot be packed on time', '#plan'],
    CrunchCoExpiredStock: ['Expired lots in stock', '#expired'],
    CrunchCoWarehouseHumidityHigh: ['Humidity in the warehouse zones', '#humidity']
  };
  var ISSUE_LIST = 5;
  function issueDay(ts) { return ts ? dayLabel(String(ts).slice(0, 10)) : '–'; }
  // What each issue is about, from the briefing: the shipment, the store order or the lot it names
  function issueLabels() {
    var labels = {}, ships = {};
    (data.lateSupply.items || []).forEach(function (l) {
      if (!l.shipmentId) return;
      var e = ships[l.shipmentId] || (ships[l.shipmentId] = { supplier: l.supplier, products: [], late: 0 });
      if (e.products.indexOf(shortName(l.product)) < 0) e.products.push(shortName(l.product));
      e.late = Math.max(e.late, l.daysLate || 0);
    });
    Object.keys(ships).forEach(function (id) {
      var e = ships[id];
      labels[id] = e.supplier + ': ' + e.products.join(', ') + ', ' + days(e.late) + ' late';
    });
    (data.planning.orders || []).forEach(function (o) {
      labels[o.orderId] = o.store + ': ships ' + dayLabel(o.shipDate) + ', short of ' + (o.blocking || []).map(function (b) { return shortName(b.product); }).join(', ');
    });
    (data.expiredLots.items || []).forEach(function (l) {
      labels[l.lotId] = l.product + ': ' + num(l.quantity) + ' units, expired ' + dayLabel(l.expirationDate);
    });
    return labels;
  }
  function loadIssues() {
    var box = document.getElementById('issue-groups'), note = document.getElementById('issues-note');
    apiGet(SCO_ISSUES)
      .then(function (r) { if (!r.ok) throw new Error('SCO answered HTTP ' + r.status + ' for ' + SCO_ISSUES + '.'); return r.json(); })
      .then(function (issues) { renderIssues(issues || []); })
      .catch(function (e) { box.replaceChildren(); note.textContent = 'The SCO issues could not be read: ' + e.message; });
  }
  function renderIssues(issues) {
    var groups = {}, open = 0, closed = 0;
    issues.forEach(function (i) {
      var g = groups[i.triggerObjectId] || (groups[i.triggerObjectId] = { key: i.triggerObjectId, open: [], closed: [] });
      if (i.status === 'open') { g.open.push(i); open++; } else { g.closed.push(i); closed++; }
    });
    var list = Object.keys(groups).map(function (k) { return groups[k]; });
    list.sort(function (a, b) { return b.open.length - a.open.length || b.closed.length - a.closed.length; });
    document.getElementById('issues-note').textContent = plural(open, 'open issue', 'open issues') + (closed ? ' and ' + num(closed) + ' closed' : '') +
      ' in SCO Issue Management for the CrunchCo KPIs. SCO raises one per late shipment, store order at risk and expired lot; the humidity pipeline raises one when a zone turns HIGH and closes it when the air is dry again.';
    var box = document.getElementById('issue-groups'), labels = issueLabels();
    box.replaceChildren();
    list.forEach(function (g) {
      var meta = ISSUE_GROUPS[g.key] || [g.key, null];
      var card = el('div', 'card');
      var head = el('div', 'card-head');
      head.appendChild(el('span', 'card-title', meta[0]));
      head.appendChild(el('span', 'card-note', num(g.open.length) + ' open' + (g.closed.length ? ' · ' + num(g.closed.length) + ' closed' : '')));
      card.appendChild(head);
      // SCO describes the issues of a KPI with the KPI's own text: once, then what each one is about
      var all = g.open.concat(g.closed), same = all.every(function (i) { return i.description === all[0].description; });
      if (same && all.length > 1) card.appendChild(el('p', 'muted issue-kind', all[0].description + '.'));
      var text = function (i) { return labels[i.impactedObjectId] || (same && all.length > 1 ? i.impactedObjectType + ' ' + String(i.impactedObjectId).slice(0, 8) : i.description); };
      var byNewest = function (a, b) { return String(b.recordCreatedTime).localeCompare(String(a.recordCreatedTime)); };
      if (g.open.length) {
        var ul = el('ul', 'issue-list');
        g.open.sort(byNewest).slice(0, ISSUE_LIST).forEach(function (i) {
          var li = el('li');
          li.appendChild(el('div', null, text(i)));
          li.appendChild(el('div', 'muted', 'Raised ' + issueDay(i.recordCreatedTime)));
          ul.appendChild(li);
        });
        card.appendChild(ul);
        if (g.open.length > ISSUE_LIST) card.appendChild(el('p', 'list-foot', 'And ' + num(g.open.length - ISSUE_LIST) + ' more open.'));
      }
      if (g.closed.length) {
        card.appendChild(el('div', 'card-head spaced', null)).appendChild(el('span', 'card-title', 'Closed'));
        var cl = el('ul', 'issue-list');
        g.closed.sort(byNewest).slice(0, 3).forEach(function (i) {
          var li = el('li');
          li.appendChild(el('div', null, text(i)));
          li.appendChild(el('div', 'muted', 'Raised ' + issueDay(i.recordCreatedTime) + ', closed ' + issueDay(i.lastUpdatedTime)));
          cl.appendChild(li);
        });
        card.appendChild(cl);
      }
      if (meta[1]) {
        var go = el('a', 'tool', 'Go to the section');
        go.href = meta[1];
        card.appendChild(go);
      }
      box.appendChild(card);
    });
  }

  function tooltipBox(value, label, extra) {
    var box = el('div');
    box.appendChild(el('div', null, value)).style.fontWeight = '600';
    box.appendChild(el('div', null, label)).style.color = cssVar('--text-secondary');
    if (extra) box.appendChild(el('div', null, extra)).style.color = cssVar('--text-secondary');
    return box;
  }
  function baseOption() {
    return {
      animation: false,
      textStyle: { fontFamily: 'system-ui, -apple-system, "Segoe UI", sans-serif', color: cssVar('--text-secondary') },
      tooltip: {
        backgroundColor: cssVar('--surface-1'), borderColor: cssVar('--border'), borderWidth: 1,
        textStyle: { color: cssVar('--text-primary') }, extraCssText: 'border-radius:8px;box-shadow:none;'
      }
    };
  }
  function rankedBars(key, rows, opts) {
    rows = rows.slice().sort(function (a, b) { return b.value - a.value; });
    var o = baseOption();
    o.grid = { left: 8, right: 64, top: 24, bottom: 8, containLabel: true };
    o.tooltip.trigger = 'item';
    o.tooltip.formatter = function (p) { var r = rows[p.dataIndex]; return tooltipBox(opts.fmt(r.value), r.label, opts.extra ? opts.extra(r) : null); };
    o.xAxis = {
      type: 'value', max: opts.max, axisLabel: { formatter: opts.axisFmt, color: cssVar('--text-secondary') },
      splitLine: { lineStyle: { color: cssVar('--gridline'), width: 1, type: 'solid' } }
    };
    o.yAxis = {
      type: 'category', inverse: true, data: rows.map(function (r) { return r.label; }),
      axisTick: { show: false }, axisLine: { lineStyle: { color: cssVar('--baseline') } },
      axisLabel: { color: cssVar('--text-secondary'), width: 190, overflow: 'truncate' }
    };
    var series = {
      type: 'bar', barMaxWidth: 20, data: rows.map(function (r) { return r.value; }),
      itemStyle: { color: cssVar('--series-1'), borderRadius: [0, 4, 4, 0] },
      emphasis: { itemStyle: { opacity: 0.8 } },
      label: { show: true, position: 'right', color: cssVar('--text-primary'), formatter: function (p) { return opts.fmt(p.value); } }
    };
    if (opts.target != null) {
      series.markLine = {
        symbol: 'none', silent: true, data: [{ xAxis: opts.target }],
        lineStyle: { color: cssVar('--text-secondary'), width: 1, type: 'solid' },
        label: { formatter: opts.targetLabel, position: 'start', color: cssVar('--text-secondary') }
      };
    }
    o.series = [series];
    draw(key, o);
    tableView(key, [
      { label: opts.labelName, value: function (r) { return r.label; } },
      { label: opts.valueName, num: true, value: function (r) { return opts.fmt(r.value); } }
    ].concat(opts.extraColumns || []), rows);
  }
  function humidityChart() {
    var h = data.humidity, readings = h.readings || [];
    var thresholds = (h.assessment && h.assessment.thresholds) || { watchPct: 60, highPct: 65, zoneTempC: 12 };
    var labels = readings.map(function (r) { return weekdayTime(r.observedAt); });
    var outdoor = readings.map(function (r) { return r.relativeHumidity; });
    // Zones shown: those holding humidity-sensitive lots that are draft exposed or not OK, most at risk first (3 at most)
    var zones = (h.zones || []).filter(function (z) { return z.sensitiveLots > 0 && (z.draftExposed || z.assessment.level !== 'OK'); }).slice(0, 3);
    if (!zones.length && h.assessment) zones = [{ name: 'Draft zone (estimated)', assessment: h.assessment }];
    var colors = [cssVar('--series-1'), cssVar('--series-2'), cssVar('--series-3')];
    var o = baseOption();
    o.grid = { left: 8, right: 110, top: 40, bottom: 8, containLabel: true };
    o.legend = { top: 0, left: 0, icon: 'rect', itemWidth: 14, itemHeight: 3, textStyle: { color: cssVar('--text-secondary') } };
    o.tooltip.trigger = 'axis';
    o.tooltip.axisPointer = { type: 'line', lineStyle: { color: cssVar('--baseline'), width: 1 } };
    o.tooltip.formatter = function (ps) {
      var i = ps[0].dataIndex, r = readings[i];
      var box = el('div');
      box.appendChild(el('div', null, (r.isForecast ? 'Forecast ' : 'Now ') + weekdayTime(r.observedAt))).style.color = cssVar('--text-secondary');
      zones.forEach(function (z, k) {
        var row = el('div'), key = el('span');
        key.style.cssText = 'display:inline-block;width:12px;height:2px;margin-right:6px;vertical-align:middle;background:' + colors[k];
        row.appendChild(key);
        row.appendChild(el('strong', null, pct(z.assessment.series[i])));
        row.appendChild(document.createTextNode(' ' + z.name));
        box.appendChild(row);
      });
      var extra = 'Outdoors ' + pct(r.relativeHumidity) + (r.temperatureC != null ? ' at ' + celsius(r.temperatureC) : '') + (r.precipitationProbability ? ' \u00b7 rain ' + r.precipitationProbability + '%' : '');
      box.appendChild(el('div', null, extra)).style.color = cssVar('--text-secondary');
      return box;
    };
    o.xAxis = {
      type: 'category', data: labels, boundaryGap: false,
      axisLine: { lineStyle: { color: cssVar('--baseline') } }, axisTick: { show: false },
      axisLabel: { interval: 11, color: cssVar('--text-secondary') }
    };
    var all = outdoor.slice();
    zones.forEach(function (z) { all = all.concat(z.assessment.series || []); });
    all = all.filter(function (v) { return v != null; });
    var lo = Math.max(0, Math.floor((Math.min.apply(null, all.concat([thresholds.watchPct])) - 10) / 10) * 10);
    o.yAxis = {
      type: 'value', min: lo, max: 100, axisLabel: { formatter: '{value}%', color: cssVar('--text-secondary') },
      splitLine: { lineStyle: { color: cssVar('--gridline'), width: 1, type: 'solid' } }
    };
    o.series = [{
      type: 'line', name: 'Outdoors', data: outdoor, showSymbol: false, silent: true,
      lineStyle: { width: 2, color: cssVar('--series-muted'), cap: 'round', join: 'round' },
      itemStyle: { color: cssVar('--series-muted') },
      endLabel: { show: true, color: cssVar('--text-secondary'), formatter: 'Outdoors' }
    }];
    zones.forEach(function (z, k) {
      var values = z.assessment.series || [];
      var ring = { color: colors[k], borderColor: cssVar('--surface-1'), borderWidth: 2 };
      var s = {
        type: 'line', name: z.name, data: values, showSymbol: false, symbolSize: 8,
        lineStyle: { width: 2, color: colors[k], cap: 'round', join: 'round' }, itemStyle: ring,
        endLabel: { show: true, color: cssVar('--text-primary'), formatter: z.name }
      };
      if (k === 0) {
        var peak = values.indexOf(Math.max.apply(null, values.filter(function (v) { return v != null; })));
        s.areaStyle = { color: cssVar('--series-1-wash') };
        s.markLine = {
          symbol: 'none', silent: true, lineStyle: { color: cssVar('--text-secondary'), width: 1, type: 'solid' },
          label: { position: 'insideEndTop', color: cssVar('--text-secondary') },
          data: [
            { yAxis: thresholds.watchPct, label: { formatter: 'Watch ' + thresholds.watchPct + '%' } },
            { yAxis: thresholds.highPct, label: { formatter: 'High ' + thresholds.highPct + '%' } }
          ]
        };
        s.markPoint = {
          symbol: 'circle', symbolSize: 8, itemStyle: ring,
          label: { position: 'top', color: cssVar('--text-primary'), formatter: function (p) { return p.name; } },
          data: values.length ? [
            { name: 'Now ' + pct(values[0]), coord: [0, values[0]], label: { position: 'top', align: 'left', offset: [-4, -2] } },
            { name: 'Peak ' + pct(values[peak]), coord: [peak, values[peak]] }
          ] : []
        };
      }
      o.series.push(s);
    });
    draw('humidity', o);
    var fits = (h.zones || []).filter(function (z) { return z.model; }).map(function (z) { return z.name + ' R\u00b2 ' + num(z.model.vaporR2, 2); });
    document.getElementById('humidity-note').textContent = fits.length
      ? 'Zone forecasts from models learnt on ' + num(h.zones[0].model.samples) + ' hours of sensor history with Embedded Python (' + fits.join(', ') + '). Now: the zone sensors.'
      : 'Draft zone: outdoor air brought to ' + num(thresholds.zoneTempC) + ' \u00b0C, the temperature near the dock doors.';
    var columns = [
      { label: 'Time', value: function (r) { return weekdayTime(r.observedAt); } },
      { label: 'Reading', value: function (r) { return r.isForecast ? 'Forecast' : 'Now'; } }
    ];
    zones.forEach(function (z) { columns.push({ label: z.name, num: true, value: function (r) { return pct(z.assessment.series[readings.indexOf(r)]); } }); });
    columns.push({ label: 'Outdoors', num: true, value: function (r) { return pct(r.relativeHumidity); } });
    columns.push({ label: 'Temperature', num: true, value: function (r) { return celsius(r.temperatureC); } });
    tableView('humidity', columns, readings);
  }
  function planChart() {
    var series = (data.planning.projection || []).slice(0, 3);
    var colors = [cssVar('--series-1'), cssVar('--series-2'), cssVar('--series-3')];
    var weeks = series.length ? series[0].weeks.map(function (w) { return w.weekStart; }) : [];
    var o = baseOption();
    o.color = colors;
    o.grid = { left: 8, right: 210, top: 40, bottom: 8, containLabel: true };
    o.legend = { top: 0, left: 0, icon: 'rect', itemWidth: 14, itemHeight: 3, textStyle: { color: cssVar('--text-secondary') } };
    o.tooltip.trigger = 'axis';
    o.tooltip.axisPointer = { type: 'line', lineStyle: { color: cssVar('--baseline'), width: 1 } };
    o.tooltip.formatter = function (ps) {
      var box = el('div');
      box.appendChild(el('div', null, 'Week of ' + weekLabel(weeks[ps[0].dataIndex]))).style.color = cssVar('--text-secondary');
      ps.forEach(function (p) {
        var row = el('div');
        var key = el('span');
        key.style.cssText = 'display:inline-block;width:12px;height:2px;margin-right:6px;vertical-align:middle;background:' + p.color;
        row.appendChild(key);
        var v = el('strong', null, num(p.value));
        row.appendChild(v);
        row.appendChild(document.createTextNode(' ' + p.seriesName));
        box.appendChild(row);
      });
      return box;
    };
    o.xAxis = { type: 'category', data: weeks.map(weekLabel), boundaryGap: false, axisTick: { show: false },
      axisLine: { lineStyle: { color: cssVar('--baseline') } }, axisLabel: { color: cssVar('--text-secondary') } };
    var maxAbs = 0;
    series.forEach(function (c) { c.weeks.forEach(function (w) { maxAbs = Math.max(maxAbs, Math.abs(w.projected)); }); });
    // One style per axis: compact (5K) when the axis reaches 10,000
    o.yAxis = { type: 'value', axisLabel: { color: cssVar('--text-secondary'), formatter: function (v) { return maxAbs >= 1e4 && v !== 0 ? num(v / 1e3) + 'K' : num(v); } },
      splitLine: { lineStyle: { color: cssVar('--gridline'), width: 1, type: 'solid' } } };
    o.series = series.map(function (c, i) {
      var s = {
        type: 'line', name: shortName(c.product), data: c.weeks.map(function (w) { return w.projected; }),
        showSymbol: false, symbolSize: 8, lineStyle: { width: 2, color: colors[i], cap: 'round', join: 'round' },
        itemStyle: { color: colors[i], borderColor: cssVar('--surface-1'), borderWidth: 2 },
        endLabel: { show: true, color: cssVar('--text-primary'), formatter: function (p) { return shortName(c.product) + '  ' + num(p.value); } }
      };
      if (i === 0) s.markLine = { symbol: 'none', silent: true, data: [{ yAxis: 0 }],
        lineStyle: { color: cssVar('--text-secondary'), width: 1, type: 'solid' },
        label: { position: 'insideStartBottom', formatter: 'Out of stock', color: cssVar('--text-secondary') } };
      return s;
    });
    draw('plan', o);
    document.getElementById('plan-note').textContent = 'Stock left at the end of each week after serving the demand plan; below zero, the demand that cannot be served.';
    var rows = [];
    series.forEach(function (c) { c.weeks.forEach(function (w) { rows.push({ product: c.product, week: w.weekStart, demand: w.demand, arrivals: w.arrivals, projected: w.projected }); }); });
    tableView('plan', [
      { label: 'Component', value: function (r) { return r.product; } },
      { label: 'Week of', value: function (r) { return weekLabel(r.week); } },
      { label: 'Demand', num: true, value: function (r) { return num(r.demand); } },
      { label: 'Arriving', num: true, value: function (r) { return num(r.arrivals); } },
      { label: 'Projected stock', num: true, value: function (r) { return num(r.projected); } }
    ], rows);
  }
  function renderCharts() {
    var k = data.kpis;
    humidityChart();
    if (data.planning.projection.length) planChart();
    rankedBars('suppliers', k.supplierOnTime.values || [], {
      fmt: pct, axisFmt: '{value}%', max: 100, target: k.supplierOnTime.watching, targetLabel: 'Target ' + k.supplierOnTime.watching + '%',
      labelName: 'Supplier', valueName: 'On-time rate',
      extra: function (r) { return num(r.raw) + ' of ' + num(r.base) + ' due shipments on time'; },
      extraColumns: [{ label: 'Shipments on time', num: true, value: function (r) { return num(r.raw); } }, { label: 'Due shipments', num: true, value: function (r) { return num(r.base); } }]
    });
    rankedBars('revenue', k.revenue.values || [], {
      fmt: money, axisFmt: function (v) { return money(v); }, labelName: 'Basket', valueName: 'Revenue'
    });
    ladderChart();
    rankedBars('expiring', k.expiringSoon.values || [], {
      fmt: pct, axisFmt: '{value}%', max: 100, labelName: 'Category', valueName: 'Expiring within 3 weeks',
      extra: function (r) { return num(r.raw) + ' of ' + num(r.base) + ' units'; },
      extraColumns: [{ label: 'Units expiring', num: true, value: function (r) { return num(r.raw); } }, { label: 'Units in stock', num: true, value: function (r) { return num(r.base); } }]
    });
  }
  function figure(key) { return document.querySelector('[data-chart="' + key + '"]'); }
  function draw(key, option) {
    var dom = figure(key).querySelector('.chart');
    if (!charts[key]) charts[key] = echarts.init(dom, null, { renderer: 'svg' });
    charts[key].setOption(option, true);
  }
  function tableView(key, columns, rows) {
    figure(key).querySelector('.table-view').replaceChildren(table(columns, rows));
  }

  // ---------- next lot to pack: GET /v1/lots (FEFO order, the next lot flagged) ----------
  var SCO_PRODUCTS = '/api/SC/scdata/v1/products';
  var LOT_STATUS = {
    tooSoonToShip: function () { return statusChip('warning', 'Too soon'); },
    expired: function () { return statusChip('critical', 'Expired'); },
    noStock: function () { return el('span', 'muted', 'No stock'); },
    shippable: function () { return el('span', null, 'Good to ship'); }
  };
  var lotFormReady = false;
  function apiGet(url) {
    return fetch(url, { headers: { Accept: 'application/json', Authorization: 'Basic ' + auth() }, credentials: 'omit' });
  }
  // The components in stock, from SCO's data API (type Part); the products of the briefing otherwise
  function briefingProducts() {
    var seen = {}, list = [];
    function add(id, name) { if (id && !seen[id]) { seen[id] = 1; list.push({ id: id, name: name || id }); } }
    (data.humidity.exposedLots || []).forEach(function (l) { add(l.item, l.product); });
    (data.expiredLots.items || []).forEach(function (l) { add(l.productId, l.product); });
    (data.lateSupply.items || []).forEach(function (l) { add(l.productId, l.product); });
    (data.planning.reorders || []).forEach(function (r) { add(r.component, r.product); });
    return list;
  }
  function setupLotForm() {
    if (lotFormReady) return;
    lotFormReady = true;
    var select = document.getElementById('lot-item');
    apiGet(SCO_PRODUCTS)
      .then(function (r) { return r.ok ? r.json() : null; })
      .catch(function () { return null; })
      .then(function (products) {
        var list = Array.isArray(products)
          ? products.filter(function (p) { return p.type === 'Part'; }).map(function (p) { return { id: p.uid, name: p.name }; })
          : briefingProducts();
        list.sort(function (a, b) { return a.name.localeCompare(b.name); });
        select.replaceChildren();
        list.forEach(function (p) { var o = el('option', null, p.name); o.value = p.id; select.appendChild(o); });
        // First answer without a click: the product of the most exposed lot, a cookie or a candy
        var exposed = (data.humidity.exposedLots || [])[0];
        if (exposed && list.some(function (p) { return p.id === exposed.item; })) select.value = exposed.item;
        if (list.length) findLot();
      });
  }
  function findLot() {
    var f = document.getElementById('lot-form'), out = document.getElementById('lot-result');
    var item = f.item.value, minDays = f.minDays.value, product = f.item.selectedOptions[0] ? f.item.selectedOptions[0].textContent : item;
    out.replaceChildren(el('p', 'muted', 'Looking for the lot…'));
    apiGet('/api/crunchco/v1/lots?item=' + encodeURIComponent(item) + '&minDays=' + encodeURIComponent(minDays))
      .then(function (r) { return r.json().then(function (j) { return { status: r.status, body: j }; }); })
      .then(function (res) {
        var d = res.body, lots = (d && d.lots) || [];
        out.replaceChildren();
        if (res.status !== 200 && res.status !== 404) { out.appendChild(el('p', 'error', (d && d.error) || ('HTTP ' + res.status))); return; }
        if (!lots.length) { out.appendChild(el('p', 'lot-answer', 'No lot of ' + product + ' in the warehouse.')); return; }
        var next = lots.filter(function (l) { return l.next; })[0];
        var answer = el('p', 'lot-answer');
        if (next) {
          answer.appendChild(statusChip('good', 'Pack next'));
          answer.appendChild(el('strong', null, ' Lot ' + String(next.lotId).slice(0, 8)));
          answer.appendChild(document.createTextNode(': ' + num(next.availableQuantity) + ' ' + (next.uom || 'units') + ' in ' + (next.zone || next.location) +
            ', expires ' + longDate(next.expirationDate) + ' (' + plural(next.daysToExpiry, 'day', 'days') + ' left).'));
        } else {
          answer.appendChild(statusChip('critical', 'None to ship'));
          answer.appendChild(document.createTextNode(' No lot of ' + product + ' has ' + minDays + ' days of shelf life left.'));
        }
        out.appendChild(answer);
        var sk = d.summary || {}, skipped = [];
        if (sk.tooSoonToShip) skipped.push(plural(sk.tooSoonToShip, 'lot expires', 'lots expire') + ' within ' + d.minShelfLifeDays + ' days');
        if (sk.expired) skipped.push(plural(sk.expired, 'lot has', 'lots have') + ' expired');
        if (sk.noStock) skipped.push(plural(sk.noStock, 'lot has', 'lots have') + ' no stock left');
        if (skipped.length) out.appendChild(el('p', 'muted', 'Skipped before it: ' + skipped.join(', ') + '.'));
        out.appendChild(table([
          { label: 'Lot', value: function (l) { return String(l.lotId).slice(0, 8); } },
          { label: 'Zone', value: function (l) { return l.zone || l.location; } },
          { label: 'Expires', nowrap: true, value: function (l) { return l.expirationDate || '–'; } },
          { label: 'Days left', num: true, value: function (l) { return num(l.daysToExpiry); } },
          { label: 'Units', num: true, value: function (l) { return num(l.availableQuantity); } },
          { label: 'Status', value: function (l) { return l.next ? statusChip('good', 'Pack next') : (LOT_STATUS[l.status] || LOT_STATUS.shippable)(); } }
        ], lots.slice(0, LIST_SIZE)));
        if (lots.length > LIST_SIZE) out.appendChild(el('p', 'list-foot', 'First ' + LIST_SIZE + ' of ' + lots.length + ' lots, in the order to use them.'));
      })
      .catch(function (e) { out.replaceChildren(el('p', 'error', e.message)); });
  }

  // ---------- load, refresh, theme ----------
  function render() {
    renderHeader();
    renderHero();
    renderActions();
    renderTiles();
    renderCharts();
    renderLists();
    renderPlanLists();
    renderLevels();
    setupOptions();
    setupLotForm();
    loadIssues();
  }
  // Sign-in: the page is static; the API asks for the SCO user. The Basic credentials stay in
  // this browser tab only (sessionStorage) and go to the same origin only.
  function auth() { try { return sessionStorage.getItem(AUTH_KEY); } catch (e) { return null; } }
  function showSignin(message) {
    var box = document.getElementById('signin'), err = document.getElementById('signin-error');
    err.textContent = message || '';
    err.hidden = !message;
    box.hidden = false;
    document.querySelector('#signin-form input[name="password"]').focus();
  }
  function load() {
    var token = auth();
    if (!token) { showSignin(''); return Promise.resolve(); }
    root.setAttribute('aria-busy', 'true');
    var error = document.getElementById('error');
    return fetch(API, { headers: { Accept: 'application/json', Authorization: 'Basic ' + token }, credentials: 'omit' })
      .then(function (r) {
        if (r.status === 401) {
          try { sessionStorage.removeItem(AUTH_KEY); } catch (e) { /* ignore */ }
          showSignin('Wrong user or password.');
          return null;
        }
        if (!r.ok) throw new Error('The briefing could not be loaded (HTTP ' + r.status + ').');
        return r.json();
      })
      .then(function (json) {
        if (!json) return;
        data = json; error.hidden = true;
        document.getElementById('signin').hidden = true;
        render();
      })
      .catch(function (e) { error.textContent = e.message; error.hidden = false; })
      .finally(function () { root.setAttribute('aria-busy', 'false'); });
  }
  document.getElementById('signin-form').addEventListener('submit', function (ev) {
    ev.preventDefault();
    var f = ev.target;
    // btoa needs Latin-1: encode the UTF-8 bytes first
    var token = btoa(unescape(encodeURIComponent(f.user.value + ':' + f.password.value)));
    try { sessionStorage.setItem(AUTH_KEY, token); } catch (e) { /* private mode */ }
    f.password.value = '';
    load();
  });
  document.getElementById('signout').addEventListener('click', function () {
    try { sessionStorage.removeItem(AUTH_KEY); } catch (e) { /* ignore */ }
    data = null;
    showSignin('');
  });
  // Themes: crunchco (default, the logo colors), light, dark, holiday; the head script applies the
  // saved one before the first paint, the charts read the colors of the theme when they are drawn
  var THEMES = ['crunchco', 'light', 'dark', 'holiday'];
  function setTheme(theme) {
    if (THEMES.indexOf(theme) < 0) theme = 'crunchco';
    document.documentElement.setAttribute('data-theme', theme);
    try { localStorage.setItem('crunchco-theme', theme); } catch (e) { /* private mode */ }
    if (data) renderCharts();
  }
  var themeSelect = document.getElementById('theme');
  themeSelect.value = THEMES.indexOf(document.documentElement.getAttribute('data-theme')) < 0 ? 'crunchco' : document.documentElement.getAttribute('data-theme');
  themeSelect.addEventListener('change', function () { setTheme(themeSelect.value); });
  document.getElementById('refresh').addEventListener('click', load);
  document.getElementById('print').addEventListener('click', function () { window.print(); });
  document.getElementById('lot-form').addEventListener('submit', function (ev) { ev.preventDefault(); findLot(); });
  document.getElementById('options-component').addEventListener('change', renderOptions);
  document.getElementById('options-form').addEventListener('submit', function (ev) { ev.preventDefault(); });
  watchSections();
  document.querySelectorAll('.table-toggle').forEach(function (b) {
    b.addEventListener('click', function () {
      var fig = b.closest('figure');
      var tv = fig.querySelector('.table-view'), chart = fig.querySelector('.chart');
      var showTable = tv.hidden;
      tv.hidden = !showTable;
      chart.hidden = showTable;
      b.textContent = showTable ? 'Chart' : 'Table';
      if (!showTable) Object.keys(charts).forEach(function (k) { charts[k].resize(); });
    });
  });
  window.addEventListener('resize', function () { Object.keys(charts).forEach(function (k) { charts[k].resize(); }); });
  load();
})();
