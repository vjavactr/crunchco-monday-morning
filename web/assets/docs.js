/* REST API documentation page (InterSystems Ideas DPI-I-767): Swagger UI over the OpenAPI
   documents that /api/docs builds from the dispatch classes of the namespace.
   ASCII only: IRIS serves the static files as ISO-8859-1. */
(function () {
  'use strict';
  var APPS = '/api/docs/apps';
  var DEFAULT_APP = '/api/crunchco';
  // Same key as the Monday Morning page: signed in there, signed in here (same browser tab)
  var AUTH_KEY = 'crunchco-auth';

  function auth() { try { return sessionStorage.getItem(AUTH_KEY); } catch (e) { return null; } }
  function forget() { try { sessionStorage.removeItem(AUTH_KEY); } catch (e) { /* ignore */ } }
  function showSignin(message) {
    var err = document.getElementById('signin-error');
    err.textContent = message || '';
    err.hidden = !message;
    document.getElementById('signin').hidden = false;
    document.querySelector('#signin-form input[name="password"]').focus();
  }
  function showError(message) {
    var err = document.getElementById('error');
    err.textContent = message || '';
    err.hidden = !message;
  }
  function sameOrigin(url) {
    try { return new URL(url, window.location.href).origin === window.location.origin; } catch (e) { return false; }
  }

  function render(list) {
    var apps = list.applications || [];
    if (!apps.length) { showError('No REST application in namespace ' + list.namespace + '.'); return; }
    var urls = apps.map(function (a) { return { url: a.openapi, name: a.name + ' - ' + a.title }; });
    var wanted = new URLSearchParams(window.location.search).get('app') || DEFAULT_APP;
    var primary = urls[0].name;
    apps.forEach(function (a, i) { if (a.name === wanted) primary = urls[i].name; });
    document.getElementById('swagger').innerHTML = '';
    window.SwaggerUIBundle({
      dom_id: '#swagger',
      urls: urls,
      'urls.primaryName': primary,
      presets: [window.SwaggerUIBundle.presets.apis, window.SwaggerUIStandalonePreset],
      layout: 'StandaloneLayout',
      docExpansion: 'list',
      defaultModelsExpandDepth: -1,
      displayRequestDuration: true,
      filter: true,
      // no call to the online validator of swagger.io: the page works offline
      validatorUrl: null,
      // the OpenAPI documents and the "Try it out" calls carry the SCO user, to this server only;
      // a user given with the Authorize button wins
      requestInterceptor: function (req) {
        var token = auth();
        if (token && sameOrigin(req.url) && !req.headers.Authorization) req.headers.Authorization = 'Basic ' + token;
        return req;
      }
    });
  }

  function start() {
    var token = auth();
    if (!token) { showSignin(''); return; }
    showError('');
    fetch(APPS, { headers: { Accept: 'application/json', Authorization: 'Basic ' + token }, credentials: 'omit' })
      .then(function (r) {
        if (r.status === 401) { forget(); showSignin('Wrong user or password.'); return null; }
        if (!r.ok) {
          return r.json().catch(function () { return {}; }).then(function (j) {
            throw new Error(j.error || ('The REST applications could not be listed (HTTP ' + r.status + ').'));
          });
        }
        return r.json();
      })
      .then(function (list) {
        if (!list) return;
        document.getElementById('signin').hidden = true;
        render(list);
      })
      .catch(function (e) { showError(e.message); });
  }

  document.getElementById('signin-form').addEventListener('submit', function (ev) {
    ev.preventDefault();
    var f = ev.target;
    // btoa needs Latin-1: encode the UTF-8 bytes first
    var token = btoa(unescape(encodeURIComponent(f.user.value + ':' + f.password.value)));
    try { sessionStorage.setItem(AUTH_KEY, token); } catch (e) { /* private mode */ }
    f.password.value = '';
    start();
  });
  document.getElementById('signout').addEventListener('click', function () {
    forget();
    document.getElementById('swagger').innerHTML = '';
    showSignin('');
  });
  start();
})();
