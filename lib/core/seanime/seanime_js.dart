/// The JavaScript side of Seanime extensions.
///
/// Seanime runs an extension's payload in Goja with its own globals; this
/// rebuilds the ones extensions use on top of the Nuvio engine's polyfill
/// (which already brings `fetch`, `cheerio`, `CryptoJS`, `Buffer`, `URL` and
/// timers):
///
/// - `fetch` resolving to Seanime's response, whose `text()` and `json()` are
///   synchronous and whose `headers` is a plain object;
/// - `LoadDoc` / `Doc`, the goquery selection API, where `length()` is a
///   method and callbacks receive selections rather than nodes;
/// - `$getUserPreference`, `$store`, `$sleep`, `$toString`, `$toBytes`,
///   `$clone`, `$habari`, `$scannerUtils` and `$torrentUtils`.
///
/// [seanimeInvoke] then runs one operation against `new Provider()`.
library;

import 'dart:convert';

/// The globals, with the person's settings for the extension ([prefs]) and
/// what its `$store` kept ([store]).
String seanimePrelude({
  required Map<String, String> prefs,
  required Map<String, dynamic> store,
}) =>
    '(function (G) {\n'
    'G.__seanime_prefs = ${jsonEncode(prefs)};\n'
    'G.__seanime_store = ${jsonEncode(store)};\n'
    '})(globalThis);\n'
    '$_shim';

/// The payload as the engine loads it: Seanime's payloads declare a
/// top-level `class Provider`, which the engine's CommonJS shell would keep
/// to itself, so it is handed out through `module.exports`.
String seanimeModule(String payload) =>
    '$payload\n'
    ';module.exports.Provider = '
    "(typeof Provider === 'function') ? Provider : undefined;\n";

/// Runs [op] with [args] and reports `{result, store}` or `{error, store}`.
///
/// - `call`: `args.method` with `args.args`, as Seanime calls a method;
/// - `streams`: an online-streaming provider's sources for one episode;
/// - `episodes`: the episodes an online-streaming provider lists for a title;
/// - `torrents`: a torrent provider's magnets for one episode.
String seanimeInvoke(String op, Map<String, dynamic> args) =>
    '(async function () {\n'
    '  var store = function () { return globalThis.__seanime_store_dump(); };\n'
    '  function finish(doc) {\n'
    '    doc.store = store();\n'
    '    var text;\n'
    '    try { text = JSON.stringify(doc); } catch (e) {\n'
    "      text = JSON.stringify({ error: 'The extension returned something that is not JSON', store: doc.store });\n"
    '    }\n'
    '    __nuvio_result(text);\n'
    '  }\n'
    '  try {\n'
    '    var result = await globalThis.__seanime_ops[${jsonEncode(op)}](${jsonEncode(args)});\n'
    '    finish({ result: result === undefined ? null : result });\n'
    '  } catch (e) {\n'
    '    var say = globalThis.__seanime_message;\n'
    '    finish({ error: say ? say(e) : (e && e.message) ? String(e.message) : String(e) });\n'
    '  }\n'
    '})();\n';

// The shim is a raw string: JavaScript's `$` names stay as they are.
const String _shim = r'''
(function (G) {
  'use strict';
  var PREFS = G.__seanime_prefs || {};
  var STORE = G.__seanime_store || {};
  var has = Object.prototype.hasOwnProperty;
  var bytes = G.__nuvio_bytes;

  function copy(value) {
    return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
  }

  // ------------------------------------------------------------ preferences
  G.$getUserPreference = function (key) {
    key = String(key);
    return has.call(PREFS, key) ? PREFS[key] : undefined;
  };

  // ------------------------------------------------------------------ store
  // Seanime's $store lives as long as the extension is loaded; here it is
  // kept between calls, which is what extensions use it for (cached bases,
  // tokens).
  G.$store = {
    get: function (key) { key = String(key); return has.call(STORE, key) ? copy(STORE[key]) : undefined; },
    set: function (key, value) {
      if (value === undefined) { delete STORE[String(key)]; return; }
      try { STORE[String(key)] = copy(value); } catch (e) { /* not storable */ }
    },
    has: function (key) { return has.call(STORE, String(key)); },
    remove: function (key) { delete STORE[String(key)]; },
    keys: function () { return Object.keys(STORE); },
    values: function () { return Object.keys(STORE).map(function (k) { return copy(STORE[k]); }); },
    clear: function () { Object.keys(STORE).forEach(function (k) { delete STORE[k]; }); }
  };
  G.$store['delete'] = G.$store.remove;
  G.__seanime_store_dump = function () { return STORE; };

  // ---------------------------------------------------------------- helpers
  // Seanime's $sleep blocks; here it is a promise, which `await $sleep(n)`
  // waits for and a bare `$sleep(n)` simply goes past.
  G.$sleep = function (ms) {
    return new Promise(function (resolve) { setTimeout(resolve, Math.max(0, Number(ms) || 0)); });
  };
  G.$toString = function (value) {
    if (typeof value === 'string') return value;
    if (value instanceof ArrayBuffer || ArrayBuffer.isView(value)) return bytes.str(bytes.toU8(value));
    if (Array.isArray(value)) return bytes.str(new Uint8Array(value));
    return value == null ? '' : String(value);
  };
  G.$toBytes = function (value) {
    if (value instanceof ArrayBuffer || ArrayBuffer.isView(value)) return bytes.toU8(value);
    return bytes.utf8(String(value == null ? '' : value));
  };
  G.$clone = copy;
  G.__isOffline__ = false;

  // ------------------------------------------------------------------ fetch
  var nuvioFetch = G.fetch;
  function canonical(name) {
    return String(name).split('-').map(function (part) {
      return part ? part.charAt(0).toUpperCase() + part.slice(1).toLowerCase() : part;
    }).join('-');
  }
  function cookieMap(list) {
    var out = {};
    (list || []).forEach(function (line) {
      var pair = String(line).split(';')[0];
      var at = pair.indexOf('=');
      if (at > 0) out[pair.slice(0, at).trim()] = pair.slice(at + 1).trim();
    });
    return out;
  }
  // The last answer an extension couldn't have meant to read: a refusal, an
  // error, or a web page where data was asked for. An extension that goes on
  // to read it fails with "cannot read property 'map' of null", which says
  // nothing to a viewer - see [message].
  var badAnswer = null;
  function botCheck(t) {
    return /Just a moment|__CF\$cv\$params|challenge-platform|cf-chl|DDoS-Guard|captcha/i.test(String(t).slice(0, 20000));
  }
  function SeanimeResponse(raw) {
    var body = raw._bodyBase64 ? null : raw._body;
    var base64 = raw._bodyBase64;
    function text() {
      if (body === null) body = bytes.str(base64Bytes(base64));
      return body;
    }
    var headers = {};
    var rawHeaders = {};
    Object.keys(raw.headers._map).forEach(function (k) {
      var value = raw.headers._map[k];
      headers[canonical(k)] = value;
      rawHeaders[canonical(k)] = [value];
    });
    if (raw.setCookies && raw.setCookies.length) {
      rawHeaders['Set-Cookie'] = raw.setCookies.slice();
      headers['Set-Cookie'] = raw.setCookies[0];
    }
    // Extensions written against the browser's fetch read headers through
    // get(), and in any case: neither shows when the object is listed.
    Object.defineProperty(headers, 'get', {
      value: function (name) { return raw.headers.get(name); }
    });
    Object.defineProperty(headers, 'has', { value: function (name) { return raw.headers.has(name); } });
    this.status = raw.status;
    this.statusText = raw.statusText;
    this.ok = raw.ok;
    this.url = raw.url;
    this.redirected = raw.redirected;
    this.headers = headers;
    this.rawHeaders = rawHeaders;
    this.cookies = cookieMap(raw.setCookies);
    this.contentType = raw.headers.get('content-type') || '';
    this.text = text;
    if (!raw.ok && raw.status >= 400) {
      badAnswer = 'the site answered HTTP ' + raw.status +
        (!base64 && botCheck(text()) ? ' with a bot check' : '');
    }
    this.json = function () {
      var t = text();
      try { return t === '' ? null : JSON.parse(t); } catch (e) {
        if (raw.ok) {
          badAnswer = botCheck(t) ? 'the site answered with a bot check' : 'the site answered a web page where data was expected';
        }
        return null;
      }
    };
    // Not Seanime's, but extensions check for it before reading bytes.
    this.arrayBuffer = function () {
      return Promise.resolve((base64 ? base64Bytes(base64) : bytes.utf8(text())).buffer);
    };
    Object.defineProperty(this, 'body', {
      get: function () { return base64 ? base64Bytes(base64) : bytes.utf8(text()); }
    });
  }
  function base64Bytes(b64) {
    var bin = G.atob(b64);
    var out = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  function plainObject(value) {
    return value !== null && typeof value === 'object' && !Array.isArray(value) &&
      !(value instanceof ArrayBuffer) && !ArrayBuffer.isView(value) &&
      !(G.FormData && value instanceof G.FormData) &&
      !(G.URLSearchParams && value instanceof G.URLSearchParams);
  }
  // Some extensions reach sites through the Seanime server's own proxy
  // (`http://127.0.0.1:43211/api/v1/proxy?url=…&headers=…`). There is no such
  // server here, so the request goes straight to the site with those headers.
  var seanimeProxy = /^https?:\/\/(?:127\.0\.0\.1|localhost):43211\/api\/v1\/proxy\?/i;
  function unproxied(url, headers) {
    if (!seanimeProxy.test(url)) return url;
    var params = new G.URLSearchParams(url.slice(url.indexOf('?') + 1));
    var target = params.get('url');
    if (!target) return url;
    var extra = params.get('headers');
    if (extra) {
      try {
        var parsed = JSON.parse(extra);
        Object.keys(parsed || {}).forEach(function (k) {
          if (headers[k] === undefined) headers[k] = String(parsed[k]);
        });
      } catch (e) { /* not JSON: ignore */ }
    }
    return target;
  }
  G.fetch = function (input, options) {
    options = options || {};
    var url = typeof input === 'string' ? input : String((input && (input.url || input.href)) || input);
    var headers = {};
    var given = options.headers || {};
    if (given && typeof given.forEach === 'function' && !Array.isArray(given)) {
      given.forEach(function (v, k) { headers[k] = String(v); });
    } else {
      Object.keys(given).forEach(function (k) {
        if (given[k] !== undefined && given[k] !== null) headers[k] = String(given[k]);
      });
    }
    var body = options.body;
    if (plainObject(body)) {
      // Seanime sends a plain object as JSON.
      body = JSON.stringify(body);
      if (!Object.keys(headers).some(function (k) { return k.toLowerCase() === 'content-type'; })) {
        headers['Content-Type'] = 'application/json';
      }
    }
    url = unproxied(url, headers);
    var redirect = options.redirect === 'manual' || options.redirect === 'error' ? 'manual' : 'follow';
    var request = nuvioFetch(url, {
      method: options.method || 'GET',
      headers: headers,
      body: body,
      redirect: redirect,
      signal: options.signal
    }).then(function (raw) {
      // Seanime's fetch rejects when no answer came at all.
      if (raw._networkError) throw new Error(raw._networkError);
      if (options.redirect === 'error' && raw.status >= 300 && raw.status < 400) {
        throw new Error('fetch: redirect not allowed for ' + url);
      }
      return new SeanimeResponse(raw);
    });
    // Seanime's `timeout` is in seconds.
    var seconds = Number(options.timeout);
    if (!(seconds > 0)) return request;
    return new Promise(function (resolve, reject) {
      var timer = G.setTimeout(function () {
        reject(new Error('fetch: timed out after ' + seconds + 's: ' + url));
      }, seconds * 1000);
      request.then(function (r) { G.clearTimeout(timer); resolve(r); },
        function (e) { G.clearTimeout(timer); reject(e); });
    });
  };

  // --------------------------------------------------------------- ChromeDP
  // Seanime's headless Chrome, on hidden pages of the app's own browser:
  // each step goes to the app, which drives the page.
  function browserStep(action, rest) {
    var id = 'd' + (++G.__nuvio_seq);
    return new Promise(function (resolve, reject) {
      G.__nuvio_pending[id] = {
        resolve: resolve,
        reject: function (e) { reject(new Error(String(e))); }
      };
      var message = { id: id, action: action };
      Object.keys(rest || {}).forEach(function (k) { message[k] = rest[k]; });
      sendMessage('nuvio_browser', JSON.stringify(message));
    });
  }
  // Seanime's timeout is in seconds; a payload that gave milliseconds meant
  // those.
  function cdpTimeout(options) {
    var t = Number(options && options.timeout);
    if (!(t > 0)) return 30000;
    return t > 1000 ? t : t * 1000;
  }
  // As Seanime runs it: an expression's value, a script with a return in
  // it as it is.
  function cdpScript(js) {
    js = String(js);
    return js.indexOf('return') >= 0 ? js : '(function () { return (' + js + '); })()';
  }
  function onElement(selector, body) {
    return '(function () { var e = document.querySelector(' + JSON.stringify(String(selector)) +
      '); if (!e) return { missing: true }; ' + body + ' })()';
  }
  function elementValue(selector) {
    return function (answer) {
      if (answer && answer.missing === true) throw new Error('No element matches ' + selector);
      return answer;
    };
  }
  function unsupported(what) {
    return function () { return Promise.reject(new Error('ChromeDP ' + what + ' is not available here')); };
  }
  function CdpBrowser(id, timeout) {
    function step(action, rest) {
      rest = rest || {};
      rest.browser = id;
      rest.timeoutMs = timeout;
      return browserStep(action, rest);
    }
    function wait(selector) {
      return step('waitFor', { script: '!!document.querySelector(' + JSON.stringify(String(selector)) + ')' })
        .then(function () { return undefined; });
    }
    function read(selector, body) {
      return step('evaluate', { script: onElement(selector, body) }).then(elementValue(selector));
    }
    this.navigate = function (url) {
      return step('navigate', { url: String(url) }).then(function () { return undefined; });
    };
    this.waitVisible = wait;
    this.waitReady = wait;
    this.click = function (selector) {
      return read(selector, 'e.click(); return true;').then(function () { return undefined; });
    };
    this.sendKeys = function (selector, text) {
      return read(selector, 'e.focus(); e.value = (e.value || "") + ' + JSON.stringify(String(text)) +
        '; e.dispatchEvent(new Event("input", { bubbles: true }));' +
        ' e.dispatchEvent(new Event("change", { bubbles: true })); return true;')
        .then(function () { return undefined; });
    };
    this.evaluate = function (js) { return step('evaluate', { script: cdpScript(js) }); };
    this.innerHTML = function (selector) { return read(selector, 'return e.innerHTML;'); };
    this.outerHTML = function (selector) { return read(selector, 'return e.outerHTML;'); };
    this.text = function (selector) { return read(selector, 'return e.innerText || e.textContent || "";'); };
    this.attribute = function (selector, name) {
      return read(selector, 'return e.getAttribute(' + JSON.stringify(String(name)) + ');');
    };
    this.sleep = function (ms) {
      return new Promise(function (resolve) { G.setTimeout(resolve, Number(ms) || 0); });
    };
    this.close = function () { return step('close').then(function () { return undefined; }); };
    this.screenshot = unsupported('screenshots');
    this.fullScreenshot = unsupported('screenshots');
    this.listenBrowser = unsupported('events');
    this.listenTarget = unsupported('events');
    this.executeCDP = unsupported('protocol commands');
  }
  function newBrowser(options) {
    var timeout = cdpTimeout(options);
    return browserStep('open', { timeoutMs: timeout }).then(function (id) {
      return new CdpBrowser(id, timeout);
    });
  }
  // A one-shot page: opened, sent to [url], waited on, read, closed.
  function oneShot(url, options, read) {
    return newBrowser(options).then(function (browser) {
      var done = browser.navigate(url).then(function () {
        if (options && options.waitSelector) return browser.waitVisible(options.waitSelector);
      }).then(function () {
        var ms = Number(options && options.waitDuration);
        if (ms > 0) return browser.sleep(ms);
      }).then(function () { return read(browser); });
      return done.then(function (value) {
        return browser.close().then(function () { return value; }, function () { return value; });
      }, function (e) {
        return browser.close().then(function () { throw e; }, function () { throw e; });
      });
    });
  }
  G.ChromeDP = {
    newBrowser: newBrowser,
    scrape: function (url, options) {
      return oneShot(url, options, function (b) { return b.outerHTML('html'); });
    },
    evaluate: function (url, js, options) {
      return oneShot(url, options, function (b) { return b.evaluate(js); });
    },
    screenshot: unsupported('screenshots')
  };

  // --------------------------------------------------------------- LoadDoc
  // goquery's selection API on the engine's cheerio.
  function Sel(api, s) {
    this._api = api;
    this._s = s;
  }
  function wrap(api, s) { return new Sel(api, s); }
  function one(self, i) { return wrap(self._api, self._s.eq(i)); }
  function opt(sel) { return sel === undefined || sel === null || sel === '' ? undefined : String(sel); }
  function keep(self, test) {
    var flags = [];
    for (var i = 0; i < self._s.length; i++) flags.push(!!test.call(self, i, one(self, i)));
    return flags;
  }
  var P = Sel.prototype;
  P.length = function () { return this._s.length; };
  P.html = function () { if (!this._s.length) return null; var h = this._s.html(); return h == null ? null : h; };
  P.text = function () { return this._s.text(); };
  P.attr = function (name) { if (!this._s.length) return undefined; var v = this._s.attr(String(name)); return v == null ? undefined : v; };
  P.attrs = function () {
    var out = {};
    var el = this._s.get(0);
    var a = el && el.attribs;
    if (a) Object.keys(a).forEach(function (k) { out[k] = a[k]; });
    return out;
  };
  P.data = function (name) {
    if (!this._s.length) return undefined;
    if (name === undefined || name === null) {
      var all = this.attrs(), out;
      Object.keys(all).forEach(function (k) {
        if (k.indexOf('data-') === 0) { out = out || {}; out[k] = all[k]; }
      });
      return out;
    }
    return this.attr('data-' + name);
  };
  P.find = function (sel) { return wrap(this._api, this._s.find(String(sel))); };
  P.children = function (sel) { return wrap(this._api, this._s.children(opt(sel))); };
  P.parent = function (sel) { return wrap(this._api, this._s.parent(opt(sel))); };
  P.parents = function (sel) { return wrap(this._api, this._s.parents(opt(sel))); };
  P.parentsUntil = function (sel) {
    var all = this._s.parents();
    var stop = all.length;
    if (sel) {
      for (var i = 0; i < all.length; i++) {
        if (all.eq(i).is(String(sel))) { stop = i; break; }
      }
    }
    return wrap(this._api, all.slice(0, stop));
  };
  P.closest = function (sel) { return wrap(this._api, this._s.closest(String(sel || '*'))); };
  P.next = function (sel) { return wrap(this._api, this._s.next(opt(sel))); };
  P.nextAll = function (sel) { return wrap(this._api, this._s.nextAll(opt(sel))); };
  P.nextUntil = function (sel) { return wrap(this._api, this._s.nextUntil(opt(sel))); };
  P.prev = function (sel) { return wrap(this._api, this._s.prev(opt(sel))); };
  P.prevAll = function (sel) { return wrap(this._api, this._s.prevAll(opt(sel))); };
  P.prevUntil = function (sel) { return wrap(this._api, this._s.prevUntil(opt(sel))); };
  P.siblings = function (sel) { return wrap(this._api, this._s.siblings(opt(sel))); };
  P.contents = function () { return wrap(this._api, this._s.contents()); };
  P.contentsFiltered = function (sel) { return wrap(this._api, this._s.contents().filter(String(sel))); };
  P.first = function () { return wrap(this._api, this._s.first()); };
  P.last = function () { return wrap(this._api, this._s.last()); };
  P.eq = function (i) { return wrap(this._api, this._s.eq(Number(i) || 0)); };
  P.end = function () { return wrap(this._api, this._s.end()); };
  P.has = function (sel) { return wrap(this._api, this._s.has(String(sel))); };
  P.filter = function (test) {
    if (typeof test !== 'function') return wrap(this._api, this._s.filter(String(test)));
    var flags = keep(this, test);
    return wrap(this._api, this._s.filter(function (i) { return flags[i]; }));
  };
  P.not = function (test) {
    if (typeof test !== 'function') return wrap(this._api, this._s.not(String(test)));
    var flags = keep(this, test);
    return wrap(this._api, this._s.filter(function (i) { return !flags[i]; }));
  };
  P.is = function (test) {
    if (typeof test !== 'function') return this._s.is(String(test));
    return keep(this, test).indexOf(true) >= 0;
  };
  P.each = function (fn) {
    for (var i = 0; i < this._s.length; i++) fn(i, one(this, i));
    return this;
  };
  P.map = function (fn) {
    var out = [];
    for (var i = 0; i < this._s.length; i++) out.push(fn(i, one(this, i)));
    return out;
  };
  // Not goquery's, but common in extensions written for cheerio.
  P.toArray = function () { var out = []; for (var i = 0; i < this._s.length; i++) out.push(one(this, i)); return out; };
  P[Symbol.iterator] = function () { return this.toArray()[Symbol.iterator](); };

  G.LoadDoc = function (html) {
    var api = G.cheerio.load(String(html == null ? '' : html));
    return function (selector) {
      if (selector instanceof Sel) return selector;
      return wrap(api, api(String(selector)));
    };
  };
  G.Doc = function (html) {
    var api = G.cheerio.load(String(html == null ? '' : html));
    return wrap(api, api.root());
  };

  // ---------------------------------------------------------- $scannerUtils
  // Seanime's title normalisation, which torrent extensions match with.
  var NOISE = {};
  ('the a an of to in for on with at by from as is it that this be are was were ' +
   'no wa wo ga ni de ka mo ya e he anime ova ona oad tv movie nc nced ncop extras ' +
   'ending opening preview special specials sp finale season uncensored censored bluray')
    .split(' ').forEach(function (w) { NOISE[w] = true; });
  var FORMAT = {};
  'ova ona oad oav sp special specials movie film tv nc nced ncop extras opening ending preview finale'
    .split(' ').forEach(function (w) { FORMAT[w] = true; });
  var ROMAN = { ii: 2, iii: 3, iv: 4, v: 5, vi: 6, vii: 7, viii: 8, ix: 9, xi: 11, xii: 12, xiii: 13 };
  var ORDINAL = { first: 1, second: 2, third: 3, fourth: 4, fifth: 5, sixth: 6, seventh: 7, eighth: 8, ninth: 9, tenth: 10 };
  var SEASON_EXPLICIT = /\b(?:season|s|series)\s*0*(\d+)\b/i;
  var SEASON_ORDINAL = /\b(\d+)(?:st|nd|rd|th)\s*(?:part|season|series)\b/i;
  var SEASON_WORD = /\b(first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth)\s+season\b/i;
  var SEASON_SUFFIX = /(\d+)\s*(?:期|シーズン)/;
  var PART_EXPLICIT = /\b(?:part|cour)\s*0*(\d+)\b/i;
  var PART_ORDINAL = /\b(\d+)(?:st|nd|rd|th)\s*(?:part|cour)\b/i;
  var PART_ROMAN = /\b(?:part|cour)\s+(i{1,3}|iv|vi?i?i?|ix|x)\b/i;
  function gReplace(re) { return new RegExp(re.source, re.flags.indexOf('g') >= 0 ? re.flags : re.flags + 'g'); }
  function replaceWord(s, word, by) {
    return s.replace(new RegExp('(^|[^a-z0-9])' + word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '(?=$|[^a-z0-9])', 'g'), function (m, pre) { return pre + by; });
  }
  function extractSeason(t) {
    var m = String(t).match(SEASON_EXPLICIT) || String(t).match(SEASON_ORDINAL) || String(t).match(SEASON_SUFFIX);
    if (m) return parseInt(m[1], 10);
    m = String(t).match(SEASON_WORD);
    if (m) return ORDINAL[m[1].toLowerCase()] || -1;
    var r = String(t).toLowerCase().match(/\s(ii|iii|iv|v|vi|vii|viii|ix)$/);
    return r ? ROMAN[r[1]] : -1;
  }
  function extractPart(t) {
    t = String(t).toLowerCase();
    var m = t.match(PART_EXPLICIT) || t.match(PART_ORDINAL);
    if (m) return parseInt(m[1], 10);
    m = t.match(PART_ROMAN);
    if (m && m[1] !== 'i' && m[1] !== 'x' && ROMAN[m[1]]) return ROMAN[m[1]];
    return -1;
  }
  function extractYear(t) {
    var m = String(t).match(/\((\d{4})\)/);
    if (m && +m[1] >= 1900 && +m[1] <= 2100) return +m[1];
    m = String(t).match(/\b(19\d{2}|20\d{2})\b/);
    return m ? +m[1] : -1;
  }
  function normalizeString(s) {
    s = String(s).toLowerCase().replace(/ō/g, 'ou').replace(/ū/g, 'uu')
      .replace(/@/g, 'a').replace(/×/g, ' x ').replace(/꞉/g, ':').replace(/＊/g, ' * ');
    s = replaceWord(s, 'the animation', '');
    s = replaceWord(s, 'the', '');
    s = replaceWord(s, 'episode', '');
    s = replaceWord(s, 'oad', 'ova');
    s = replaceWord(s, 'oav', 'ova');
    s = replaceWord(s, 'specials', 'sp');
    s = replaceWord(s, 'special', 'sp');
    s = s.split('(tv)').join('');
    s = s.split('&').join(' and ');
    s = s.replace(/['’`]s/g, ' ').replace(/['’`"“”]/g, '');
    s = s.replace(/[^a-z0-9 ]+/g, ' ');
    [SEASON_EXPLICIT, SEASON_ORDINAL, SEASON_WORD, SEASON_SUFFIX, PART_EXPLICIT, PART_ORDINAL, PART_ROMAN]
      .forEach(function (re) { s = s.replace(gReplace(re), ' '); });
    return s.replace(/\s+/g, ' ').trim();
  }
  function normalizeTitle(title) {
    title = String(title || '');
    if (!title) return { original: '', normalized: '', cleanBaseTitle: '', denoisedTitle: '', tokens: [], season: 0, part: 0, year: 0, isMain: false, isExtra: false };
    var normalized = normalizeString(title);
    var base = normalized.replace(/\b\d+\b$/, ' ').split(/\s+/).filter(Boolean);
    var clean = [], denoised = [];
    base.forEach(function (t) {
      if (FORMAT[t] || ROMAN[t]) return;
      if (!NOISE[t]) denoised.push(t);
      clean.push(t);
    });
    return {
      original: title, normalized: normalized,
      cleanBaseTitle: clean.join(' '), denoisedTitle: denoised.join(' '),
      tokens: normalized ? normalized.split(' ') : [],
      season: extractSeason(title), part: extractPart(title), year: extractYear(title),
      isMain: false, isExtra: false
    };
  }
  function significant(tokens) {
    return (tokens || []).filter(function (t) { return !NOISE[t] && t.length > 1; });
  }
  function weightedRatio(a, b) {
    if (!a.length || !b.length) return 0;
    var set = {};
    b.forEach(function (t) { set[t] = true; });
    var total = 0, matched = 0;
    a.forEach(function (t) {
      var w = NOISE[t] ? 0.3 : (/^(19|20)\d\d$/.test(t) ? 0.5 : 1);
      total += w;
      if (set[t]) matched += w;
    });
    return total ? matched / total : 0;
  }
  function sanitize(s) { return String(s || '').replace(/[()[\]{}|"'~*?\\^!]/g, ' ').replace(/\s{2,}/g, ' ').trim(); }
  function searchForm(t) {
    var n = normalizeTitle(t);
    return sanitize(n.denoisedTitle || n.cleanBaseTitle || n.normalized);
  }
  function ordinal(n) {
    var s = ['th', 'st', 'nd', 'rd'], v = n % 100;
    return n + (s[(v - 20) % 10] || s[v] || s[0]);
  }
  G.$scannerUtils = {
    normalizeTitle: normalizeTitle,
    extractSeasonNumber: extractSeason,
    extractPartNumber: extractPart,
    extractYear: extractYear,
    compareTitles: function (a, b) {
      return weightedRatio(normalizeTitle(a).tokens, normalizeTitle(b).tokens);
    },
    findBestMatch: function (target, candidates) {
      var t = normalizeTitle(target).tokens, best = '', score = -1;
      (candidates || []).forEach(function (c) {
        var r = weightedRatio(t, normalizeTitle(c).tokens);
        if (r > score) { score = r; best = c; }
      });
      return best;
    },
    getSignificantTokens: function (s) {
      return significant(Array.isArray(s) ? s : normalizeTitle(s).tokens);
    },
    buildSearchQuery: searchForm,
    sanitizeQuery: sanitize,
    buildAdvancedQuery: function (titles) {
      var seen = {}, parts = [];
      (titles || []).forEach(function (t) {
        var q = t ? searchForm(t) : '';
        if (q && !seen[q]) { seen[q] = true; parts.push(q); }
      });
      return parts.length > 1 ? '(' + parts.join(' | ') + ')' : (parts[0] || '');
    },
    buildSeasonQuery: function (title, season) {
      var base = searchForm(title);
      season = parseInt(season, 10);
      if (!(season > 1)) return base;
      var pad = season < 10 ? '0' + season : String(season);
      return '(' + [base + ' S' + pad, base + ' S' + season, base + ' Season ' + season, base + ' ' + ordinal(season) + ' Season'].join(' | ') + ')';
    },
    buildPartQuery: function (title, part) {
      var base = searchForm(title);
      part = parseInt(part, 10);
      if (!(part > 1)) return base;
      var roman = Object.keys(ROMAN).filter(function (k) { return ROMAN[k] === part; })[0];
      var variants = [base + ' Part ' + part];
      if (roman) variants.push(base + ' Part ' + roman.toUpperCase());
      variants.push(base + ' ' + ordinal(part) + ' Cour');
      return '(' + variants.join(' | ') + ')';
    },
    buildSmartSearchTitles: function (titles) {
      var season = -1, part = -1, seen = {}, out = [];
      function add(t) {
        t = String(t || '').trim();
        if (!t || seen[t.toLowerCase()]) return;
        seen[t.toLowerCase()] = true;
        out.push(t);
      }
      (titles || []).forEach(function (t) {
        if (typeof t !== 'string' || !t) return;
        var s = extractSeason(t), p = extractPart(t);
        if (s > 0 && season <= 0) season = s;
        if (p > 0 && part <= 0) part = p;
        var n = normalizeTitle(t);
        add(sanitize(n.denoisedTitle || n.cleanBaseTitle || n.normalized));
        if (n.cleanBaseTitle) add(sanitize(n.cleanBaseTitle));
        [t.indexOf(':'), t.indexOf(' - ')].forEach(function (cut) {
          if (cut > 0 && t.slice(0, cut).trim().length >= 5) add(searchForm(t.slice(0, cut)));
        });
      });
      return { titles: out, season: season, part: part };
    }
  };

  // ---------------------------------------------------------------- $habari
  // A release-name parser in the spirit of habari (anitomy): what torrent
  // extensions read from a name.
  function habari(name) {
    var meta = {};
    var s = String(name || '');
    var ext = s.match(/\.(mkv|mp4|avi|webm|m4v|ts)$/i);
    if (ext) { meta.file_extension = ext[1]; s = s.slice(0, -ext[0].length); }
    meta.file_name = String(name || '');
    var group = s.match(/^\s*[\[(【]([^\])】]+)[\])】]/);
    if (group) { meta.release_group = group[1].trim(); s = s.slice(group[0].length); }
    var checksum = s.match(/[\[(]([0-9A-F]{8})[\])]/i);
    if (checksum) meta.file_checksum = checksum[1];
    var res = s.match(/\b(\d{3,4}[pP]|\d{3,4}x\d{3,4}|4[kK]|2160p)\b/);
    if (res) meta.video_resolution = res[1];
    var year = s.match(/[\[( ](19\d{2}|20\d{2})[\]) ]/);
    if (year) meta.year = year[1];
    // Bracketed tags carry no title.
    var bare = s.replace(/[\[(【][^\])】]*[\])】]/g, ' ');
    var se = bare.match(/\bS(\d{1,2})\s*E(\d{1,4})(?:\s*-\s*E?(\d{1,4}))?\b/i);
    var cut = -1;
    if (se) {
      meta.season_number = [String(parseInt(se[1], 10))];
      meta.episode_number = [String(parseInt(se[2], 10))];
      if (se[3]) meta.episode_number.push(String(parseInt(se[3], 10)));
      cut = se.index;
    } else {
      var season = bare.match(/\b(?:S|Season\s*)(\d{1,2})\b/i);
      if (season) { meta.season_number = [String(parseInt(season[1], 10))]; cut = season.index; }
      var ep = bare.match(/\s-\s(\d{1,4})(?:v\d)?(?:\s*-\s*(\d{1,4}))?(?=\s|$)/) ||
               bare.match(/\b(?:EP?|Episode\s*)\.?\s?(\d{1,4})(?:v\d)?\b/i) ||
               bare.match(/\s(\d{1,4})(?:v\d)?(?=\s*$)/);
      if (ep) {
        meta.episode_number = [String(parseInt(ep[1], 10))];
        if (ep[2]) meta.episode_number.push(String(parseInt(ep[2], 10)));
        if (cut < 0 || ep.index < cut) cut = ep.index;
      }
    }
    var title = (cut >= 0 ? bare.slice(0, cut) : bare)
      .replace(/\b(\d{3,4}p|x26[45]|hevc|aac|flac|web-?dl|bd(rip)?|blu-?ray|multi-?subs?|batch|complete)\b/gi, ' ')
      .replace(/[._]/g, ' ').replace(/\s+-\s*$/, '').replace(/\s+/g, ' ').trim();
    if (title) { meta.title = title; meta.formatted_title = title; }
    if (/\bbatch\b|\bcomplete\b/i.test(s)) meta.release_information = ['Batch'];
    return meta;
  }
  G.$habari = { parse: habari };

  // ---------------------------------------------------------- $torrentUtils
  G.$torrentUtils = {
    // Building a magnet needs the .torrent's info hash; without a bencode
    // reader none is made, as Seanime answers when the data is unreadable.
    getMagnetLinkFromTorrentData: function () { return ''; }
  };

  // ------------------------------------------------------------- operations
  function lev(a, b) {
    a = String(a || '').toLowerCase(); b = String(b || '').toLowerCase();
    if (a === b) return 0;
    var prev = [], cur, i, j;
    for (j = 0; j <= b.length; j++) prev[j] = j;
    for (i = 1; i <= a.length; i++) {
      cur = [i];
      for (j = 1; j <= b.length; j++) {
        cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a.charAt(i - 1) === b.charAt(j - 1) ? 0 : 1));
      }
      prev = cur;
    }
    return prev[b.length];
  }
  // Accents folded away first, so "Épisode" and "Español" stay words.
  function fold(t) {
    t = String(t || '').replace(/ō/g, 'ou').replace(/ū/g, 'uu').replace(/Ō/g, 'Ou').replace(/Ū/g, 'Uu');
    try { t = t.normalize('NFD'); } catch (e) { /* kept as it is */ }
    return t.replace(/[\u0300-\u036f]/g, '');
  }
  function words(t) { return significant(normalizeString(fold(t)).split(' ')); }
  // Whether [w] is in [ws], allowing a long word a slip of spelling.
  function hasWord(ws, w) {
    for (var i = 0; i < ws.length; i++) {
      var s = ws[i];
      if (s === w) return true;
      if (s.length > 4 && w.length > 4 && lev(s, w) <= Math.floor(Math.max(s.length, w.length) / 5)) return true;
    }
    return false;
  }
  function within(small, big) {
    if (!small.length) return false;
    for (var i = 0; i < small.length; i++) if (!hasWord(big, small[i])) return false;
    return true;
  }
  // Words a site puts beside a title without naming another one: the
  // audio, the subtitles' language, the season and the like.
  var GENERIC = Object.create(null);
  ('sub subs subbed dub dubs dubbed dual audio vostfr vf vo ita eng english jp jap japanese raw ' +
    'legendado legendada dublado dublada dublagem latino castellano espanol subtitulado indo ' +
    'indonesia sezon saison temporada staffel stagione musim season seasons part parte partie cour ' +
    'tv series serie anime hd fhd uhd uncensored uncut complete completo bd bluray web multi final')
    .split(' ').forEach(function (w) { GENERIC[w] = true; });
  var FILM_WORDS = ['movie', 'movies', 'film', 'films', 'gekijouban', 'pelicula'];
  // Whether [result] can be the title [t] names: no words of its own beyond
  // the media's names and the generic ones (so not "One Piece: Heroines"
  // for One Piece), and close in spelling or one's words all in the
  // other's ("Frieren" and "Frieren: Saison 1"). A title in another
  // script, or none at all, can't be judged and passes.
  function plausible(result, t, allowed) {
    var name = fold(result.title);
    var mine = words(name);
    if (!mine.length) return true;
    // A name of the media's in another script says nothing either way.
    var theirs = words(t);
    if (!theirs.length) return false;
    allowed = allowed || theirs;
    for (var i = 0; i < mine.length; i++) {
      var w = mine[i];
      if (!GENERIC[w] && !/^\d+$/.test(w) && !hasWord(allowed, w)) return false;
    }
    if (within(theirs, mine) || within(mine, theirs)) return true;
    var longest = Math.max(name.length, String(t).length) || 1;
    return 1 - lev(name, fold(t)) / longest >= 0.6;
  }
  // The scripts other than Latin that [t] is written in.
  function scriptsOf(t) {
    var found = {};
    t = String(t || '');
    for (var i = 0; i < t.length; i++) {
      var c = t.charCodeAt(i);
      if (c < 0x370) continue;
      var tag = c >= 0x3040 && c <= 0x30ff ? 'kana'
        : (c >= 0x3400 && c <= 0x9fff) || (c >= 0xf900 && c <= 0xfaff) ? 'han'
        : (c >= 0xac00 && c <= 0xd7af) || (c >= 0x1100 && c <= 0x11ff) ? 'hangul'
        : c >= 0x400 && c <= 0x52f ? 'cyrillic'
        : c >= 0x370 && c <= 0x3ff ? 'greek'
        : c >= 0x590 && c <= 0x5ff ? 'hebrew'
        : c >= 0x600 && c <= 0x6ff ? 'arabic'
        : c >= 0xe00 && c <= 0xe7f ? 'thai'
        : null;
      if (tag) found[tag] = true;
    }
    return found;
  }
  function bare(t) {
    return String(t || '').toLowerCase()
      .replace(/[\s!-\/:-@\[-`{-~\u3000-\u303f\u30fb\uff01-\uff0f\uff1a-\uff20]/g, '');
  }
  // Whether [name], with no word in Latin script, can be the title: one of
  // the media's names in its script in it, or it in one, or close. Where
  // the media has no name in that script it can't be judged, and passes.
  function foreignFits(name, titles) {
    var mine = scriptsOf(name), judged = false;
    for (var i = 0; i < titles.length; i++) {
      var theirs = scriptsOf(titles[i]), shared = false;
      for (var k in mine) if (theirs[k]) shared = true;
      if (!shared) continue;
      judged = true;
      var a = bare(name), b = bare(titles[i]);
      if (!a || !b) continue;
      if (a.indexOf(b) >= 0 || b.indexOf(a) >= 0) return true;
      if (1 - lev(a, b) / Math.max(a.length, b.length) >= 0.5) return true;
    }
    return !judged;
  }
  // Every word of the media's names: a result may carry any of them.
  function allowedWords(titles, media) {
    var all = [];
    titles.forEach(function (t) { words(t).forEach(function (w) { if (all.indexOf(w) < 0) all.push(w); }); });
    if (media && media.format === 'MOVIE') all = all.concat(FILM_WORDS);
    return all;
  }
  // Seanime's choice: the result whose title is closest to one of the
  // media's titles - among those that can be it at all, so a site that
  // doesn't have the title isn't answered with whatever it found instead.
  function bestResult(results, titles, allowed) {
    var best = null, distance = Infinity;
    allowed = allowed || allowedWords(titles);
    results.forEach(function (r) {
      if (!r || r.id === undefined || r.id === null) return;
      // A title in another script, by the media's names in that script.
      if (!words(r.title).length && !foreignFits(String(r.title || ''), titles)) return;
      titles.forEach(function (t) {
        if (!plausible(r, t, allowed)) return;
        var d = lev(r.title, t);
        if (d < distance) { distance = d; best = r; }
      });
    });
    return best;
  }
  // The episodes a result names as its share of a long series: "One
  // Piece: Saga 2 Alabasta [Episode 62 à 143]", "[Episode 1156 à ...]".
  function rangeOf(title) {
    var t = fold(title);
    var m = t.match(/\b(?:episodes?|episodios?|eps?|folgen?)\.?\s*(\d+)\s*(?:a|to|-|–|~|bis|al|ate|au)\s*(\d+|\.{2,}|…|\?+)/i) ||
      t.match(/[\[(]\s*(\d+)\s*[-–~]\s*(\d+|\.{2,}|…)\s*[\])]/);
    if (!m) return null;
    var from = +m[1], to = /^\d+$/.test(m[2]) ? +m[2] : Infinity;
    return from > 0 && to >= from ? { from: from, to: to } : null;
  }
  // The ranged results that are shares of this title, by their name
  // before the share's own: [from, to, id] in order.
  function partsOf(results, titles, allowed) {
    var parts = [];
    results.forEach(function (r) {
      if (!r || r.id === undefined || r.id === null) return;
      var range = rangeOf(r.title);
      if (!range) return;
      var head = String(r.title || '').split(/:| - |\[|\(/)[0];
      var fits = titles.some(function (t) { return plausible({ title: head }, t, allowed); });
      if (fits) parts.push([range.from, range.to === Infinity ? 0 : range.to, String(r.id)]);
    });
    parts.sort(function (x, y) { return x[0] - y[0]; });
    return parts;
  }
  var PARTS = 'seanime-parts:';
  // The share of [parts] holding [number]: the last, past them all.
  function partFor(parts, number) {
    for (var i = 0; i < parts.length; i++) {
      if (number >= parts[i][0] && (!parts[i][1] || number <= parts[i][1])) return parts[i];
    }
    return parts[parts.length - 1];
  }
  function list(value) { return Array.isArray(value) ? value : []; }
  function message(e) {
    var m = (e && e.message) ? String(e.message) : String(e);
    // An extension tripping over an answer it couldn't read: the answer.
    if (badAnswer && e && (e instanceof TypeError || e instanceof SyntaxError) && m.indexOf(badAnswer) < 0) {
      return badAnswer.charAt(0).toUpperCase() + badAnswer.slice(1) + ' (' + m + ')';
    }
    return m;
  }
  G.__seanime_message = message;
  function provider() {
    var P = module.exports.Provider;
    if (typeof P !== 'function') throw new Error('The extension has no Provider class');
    return new P();
  }
  async function settingsOf(p) {
    return (typeof p.getSettings === 'function' ? await p.getSettings() : null) || {};
  }

  // What a title is searched for: its romaji and English titles first,
  // then, when those find nothing, their part before a colon and its
  // other Latin-script names ("Frieren: Beyond Journey's End" → "Frieren").
  function searchTitles(media) {
    var first = [], then = [];
    function add(into, t) {
      t = String(t || '').trim();
      if (t.length > 1 && first.indexOf(t) < 0 && then.indexOf(t) < 0) into.push(t);
    }
    [media.romajiTitle, media.englishTitle].forEach(function (t) { add(first, t); });
    first.slice().forEach(function (t) {
      [t.indexOf(':'), t.indexOf(' - ')].forEach(function (cut) {
        if (cut > 2) add(then, t.slice(0, cut));
      });
    });
    list(media.synonyms).forEach(function (t) {
      // Not initials ("OP"): a site answers those with anything.
      t = String(t || '');
      if (t.length > 3 && /^[\x20-\x7e\u00c0-\u024f]+$/.test(t)) add(then, t);
    });
    return { first: first, then: then.slice(0, 4) };
  }

  async function match(p, a, dub) {
    var key = a.media.id + '|' + (dub ? 'dub' : 'sub');
    var cached = a.matches && a.matches[key];
    if (cached) return chosen(String(cached), true);
    function chosen(saved, wasCached) {
      if (saved.indexOf(PARTS) !== 0) return { id: saved, key: key, saved: saved, cached: wasCached };
      var part = partFor(JSON.parse(saved.slice(PARTS.length)), a.episode || Infinity);
      return { id: part[2], from: part[0], key: key, saved: saved, cached: wasCached };
    }
    var asked = searchTitles(a.media);
    var results = [], seen = {}, failure = null;
    async function ask(queries) {
      var answers = await Promise.all(queries.map(function (q) {
        return Promise.resolve().then(function () {
          return p.search({
            media: a.media, query: q, dub: dub,
            year: (a.media.startDate && a.media.startDate.year) || 0
          });
        }).then(list, function (e) { failure = e; return []; });
      }));
      answers.forEach(function (found) {
        found.forEach(function (r) {
          if (r && r.id !== undefined && r.id !== null && !seen[r.id]) { seen[r.id] = true; results.push(r); }
        });
      });
    }
    await ask(asked.first);
    if (!results.length && asked.then.length) await ask(asked.then);
    var titles = asked.first.concat(asked.then, list(a.media.synonyms));
    var allowed = allowedWords(titles, a.media);
    var best = bestResult(results, titles, allowed);
    // A long series a site splits into shares of its episodes: the share
    // holding the episode, unless the site has the whole of it too.
    var parts = partsOf(results, titles, allowed);
    function named(t) { return words(t).filter(function (w) { return !GENERIC[w]; }).join(' '); }
    var whole = best && titles.some(function (t) { return named(best.title) === named(t); });
    if (parts.length && !whole) return chosen(PARTS + JSON.stringify(parts), false);
    if (!best) throw new Error(failure ? message(failure) : 'No match for ' + (asked.first[0] || 'this title'));
    return chosen(String(best.id), false);
  }

  function pick(episodes, number, media, from) {
    var exact = episodes.filter(function (e) { return Number(e.number) === number; })[0];
    if (exact) return exact;
    // A share of a long series that counts from its own first episode.
    if (from > 1) {
      exact = episodes.filter(function (e) { return Number(e.number) === number - from + 1; })[0];
      if (exact) return exact;
    }
    // Providers that count from the first season on: AniList's numbering
    // plus the seasons before.
    var offset = Number(media.absoluteSeasonOffset) || 0;
    if (offset) {
      exact = episodes.filter(function (e) { return Number(e.number) === number + offset; })[0];
      if (exact) return exact;
    }
    var sorted = episodes.slice().sort(function (x, y) { return Number(x.number) - Number(y.number); });
    // A film or a one-episode title: whatever the site numbers it.
    if (number === 1 && (media.format === 'MOVIE' || media.episodeCount === 1)) return sorted[0];
    if (media.episodeCount && sorted.length === media.episodeCount) return sorted[number - 1];
    return null;
  }

  async function episodesFor(p, a, dub) {
    var m = await match(p, a, dub);
    var episodes;
    try {
      episodes = list(await p.findEpisodes(m.id));
    } catch (e) {
      if (!m.cached) throw e;
      episodes = [];
    }
    if (!episodes.length && m.cached) {
      // The saved match went stale: match again.
      delete a.matches[m.key];
      m = await match(p, a, dub);
      episodes = list(await p.findEpisodes(m.id));
    }
    if (!episodes.length) throw new Error('The extension lists no episodes for this title');
    return { match: m, episodes: episodes };
  }

  // The season a title's own names give, 0 when none does.
  function mediaSeason(media) {
    var names = [media.romajiTitle, media.englishTitle].concat(list(media.synonyms));
    for (var i = 0; i < names.length; i++) {
      if (!names[i]) continue;
      var n = extractSeason(names[i]);
      if (n > 0) return n;
    }
    return 0;
  }

  var MAX_SERVERS = 8;

  G.__seanime_ops = {
    call: async function (a) {
      var p = provider();
      if (typeof p[a.method] !== 'function') throw new Error('The extension has no ' + a.method + ' method');
      return await p[a.method].apply(p, list(a.args));
    },

    episodes: async function (a) {
      var p = provider();
      var found = await episodesFor(p, a, !!a.dub);
      var matches = {};
      matches[found.match.key] = found.match.saved;
      return {
        matches: matches,
        episodes: found.episodes.map(function (e) {
          return { number: Number(e.number) || 0, title: e.title || '' };
        })
      };
    },

    streams: async function (a) {
      var p = provider();
      var settings = await settingsOf(p);
      var servers = list(settings.episodeServers).slice(0, MAX_SERVERS);
      if (!servers.length) servers = [''];
      var variants = [false];
      if (settings.supportsDub && a.dub) variants.push(true);
      var matches = {}, errors = [], sources = [];
      await Promise.all(variants.map(async function (dub) {
        try {
          var found = await episodesFor(p, a, dub);
          matches[found.match.key] = found.match.saved;
          var episode = pick(found.episodes, a.episode, a.media, found.match.from);
          if (!episode) throw new Error('Episode ' + a.episode + ' is not listed');
          var settled = await Promise.all(servers.map(function (server) {
            return Promise.resolve().then(function () {
              return p.findEpisodeServer(episode, server);
            }).then(function (r) { return { server: server, value: r }; },
              function (e) { return { server: server, error: message(e) }; });
          }));
          settled.forEach(function (s) {
            if (s.error) { errors.push((s.server || 'server') + ': ' + s.error); return; }
            var r = s.value || {};
            var headers = Object.assign({}, r.headers || {});
            sources.push({
              dub: dub,
              server: r.server || s.server,
              headers: headers,
              // Played directly, not through a Seanime server's proxy.
              videoSources: list(r.videoSources).map(function (v) {
                if (!v || typeof v.url !== 'string') return v;
                return Object.assign({}, v, { url: unproxied(v.url, headers) });
              })
            });
          });
        } catch (e) {
          errors.push((dub ? 'dub: ' : '') + message(e));
        }
      }));
      return { sources: sources, matches: matches, errors: errors };
    },

    torrents: async function (a) {
      var p = provider();
      var settings = await settingsOf(p);
      var media = a.media;
      var titles = [];
      [media.romajiTitle, media.englishTitle].forEach(function (t) {
        if (t && titles.indexOf(t) < 0) titles.push(t);
      });
      var title = titles[0] || '';
      var single = (media.episodeCount === 1) || media.format === 'MOVIE';
      var season = mediaSeason(media);

      function episodeOf(t) {
        if (typeof t.episodeNumber === 'number' && t.episodeNumber > 0) return [t.episodeNumber];
        var parsed = habari(t.name || '');
        return list(parsed.episode_number).map(Number);
      }
      // The season a release names: S02E03, "S2 - 03", "2nd Season - 03".
      function seasonOf(t) {
        var parsed = habari(t.name || '');
        var n = parseInt(list(parsed.season_number)[0], 10);
        if (n > 0) return n;
        n = extractSeason(parsed.title || '');
        return n > 0 ? n : 0;
      }
      // The releases for this episode, and those naming another season:
      // kept only when the title names no season of its own (a "Final
      // Season" may be S04) and nothing else turns up.
      function choose(found) {
        var fits = [], otherSeason = [];
        found.forEach(function (t) {
          if (!t || !t.name) return;
          if (!single && !t.isBatch) {
            var numbers = episodeOf(t);
            if (!numbers.length) return;
            if (numbers.length === 2 ? (a.episode < numbers[0] || a.episode > numbers[1]) : numbers[0] !== a.episode) return;
          }
          var s = seasonOf(t);
          if (!s || s === (season || 1)) fits.push(t); else otherSeason.push(t);
        });
        return { fits: fits, otherSeason: season ? [] : otherSeason };
      }

      // Each way of asking in turn, until one finds this episode: the
      // extension's smart search, then each title with and without the
      // episode's number.
      var asks = [];
      if (settings.canSmartSearch && typeof p.smartSearch === 'function') {
        asks.push(function () {
          return p.smartSearch({
            media: media, query: title, batch: false,
            episodeNumber: single ? 0 : a.episode, resolution: '',
            anidbAID: 0, anidbEID: 0, bestReleases: false
          });
        });
      }
      if (typeof p.search === 'function') {
        var pad = a.episode < 10 ? '0' + a.episode : String(a.episode);
        var queries = [];
        if (!single) titles.forEach(function (t) { queries.push(t + ' ' + pad); });
        titles.forEach(function (t) { queries.push(t); });
        queries.forEach(function (q) {
          asks.push(function () { return p.search({ media: media, query: q }); });
        });
      }
      var picked = [], fallback = [], failure = null, answered = false;
      for (var i = 0; i < asks.length && !picked.length; i++) {
        try {
          var chosen = choose(list(await asks[i]()));
          picked = chosen.fits;
          if (!fallback.length) fallback = chosen.otherSeason;
          answered = true;
        } catch (e) { failure = e; }
      }
      if (!answered && failure) throw failure;
      if (!picked.length) picked = fallback;

      picked.sort(function (x, y) {
        if (!!x.isBatch !== !!y.isBatch) return x.isBatch ? 1 : -1;
        return (Number(y.seeders) || 0) - (Number(x.seeders) || 0);
      });
      picked = picked.slice(0, a.limit || 12);

      var out = await Promise.all(picked.map(async function (t) {
        var magnet = t.magnetLink || '';
        if (!magnet && t.infoHash) {
          magnet = 'magnet:?xt=urn:btih:' + t.infoHash + '&dn=' + encodeURIComponent(t.name);
        }
        if (!magnet && typeof p.getTorrentMagnetLink === 'function') {
          try { magnet = String(await p.getTorrentMagnetLink(t) || ''); } catch (e) { /* skipped */ }
        }
        // A .torrent link the app's torrent engine adds itself.
        if (!magnet && t.downloadUrl && /^https?:\/\/[^?#]+\.torrent$/i.test(t.downloadUrl)) magnet = t.downloadUrl;
        if (!magnet) return null;
        return {
          name: t.name, magnet: magnet, seeders: Number(t.seeders) || 0,
          resolution: t.resolution || habari(t.name).video_resolution || '',
          size: t.formattedSize || '', isBatch: !!t.isBatch,
          releaseGroup: t.releaseGroup || ''
        };
      }));
      return out.filter(Boolean);
    }
  };
})(globalThis);
''';
