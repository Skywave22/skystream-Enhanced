/// The JavaScript that turns the Nuvio plugin environment into the one Vega
/// providers are written against.
///
/// A Vega module is CommonJS. Each exported function is called with
/// `{...args, signal, providerContext}`, where `providerContext` carries
/// axios, cheerio, Crypto, kvStore, getBaseUrl, openWebView, getCookies and
/// commonHeaders (vega-app's `sandboxWorker.ts`). The Nuvio polyfill already
/// gives fetch, URL, Buffer, timers and a cheerio backed by the app's DOM, so
/// this adds only what Vega has on top, and nothing reaches the network but
/// through the engine's fetch.
library;

import 'dart:convert';

/// The headers vega-app hands providers as `commonHeaders`: an Android
/// Chrome's, which the sites they scrape expect.
const vegaCommonHeaders = <String, String>{
  'sec-ch-ua':
      '"Not_A Brand";v="8", "Chromium";v="120", "Google Chrome";v="120"',
  'sec-ch-ua-mobile': '?1',
  'sec-ch-ua-platform': '"Android"',
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
  'Accept-Language': 'en-US,en;q=0.9',
};

/// Defines `providerGlobal` and `__vega_context` for one run.
///
/// [state] is the provider's `providerGlobal` from its last run, [kv] its
/// kvStore, and [baseUrls] its source's `urls.json` (key → `{url}`), which
/// `getBaseUrl` reads.
String vegaPrelude({
  required Map<String, dynamic> state,
  required Map<String, dynamic> kv,
  required Map<String, dynamic> baseUrls,
}) =>
    '''
(function (G) {
  'use strict';
  var STATE = ${jsonEncode(state)};
  var KV = ${jsonEncode(kv)};
  var BASE_URLS = ${jsonEncode(baseUrls)};
  var COMMON_HEADERS = ${jsonEncode(vegaCommonHeaders)};
  var has = Object.prototype.hasOwnProperty;
  function copy(value) {
    return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
  }

  G.providerGlobal = STATE;
  G.__vega_state = function () {
    try { return JSON.parse(JSON.stringify(G.providerGlobal || {})); } catch (e) { return {}; }
  };
  G.__vega_kv = function () { return KV; };

  var kvStore = Object.freeze({
    get: function (key) {
      return Promise.resolve(has.call(KV, String(key)) ? copy(KV[String(key)]) : undefined);
    },
    set: function (key, value) {
      KV[String(key)] = value === undefined ? null : copy(value);
      return Promise.resolve();
    },
    'delete': function (key) {
      var had = has.call(KV, String(key));
      delete KV[String(key)];
      return Promise.resolve(had);
    },
    keys: function () { return Promise.resolve(Object.keys(KV)); },
    clear: function () {
      Object.keys(KV).forEach(function (k) { delete KV[k]; });
      return Promise.resolve();
    }
  });

  // ------------------------------------------------------------------ axios
  // The subset of axios the published providers use, over the engine's fetch:
  // params, JSON and form bodies, timeout, signal, maxRedirects: 0,
  // responseType arraybuffer/text, validateStatus, and errors that carry
  // `response` as axios's do.
  // A request's headers with only the values a header can carry: axios
  // skips undefined, null and nested objects (its `common`/per-method maps).
  function scalarHeaders(headers) {
    var out = {};
    if (!headers) return out;
    Object.keys(headers).forEach(function (k) {
      var v = headers[k];
      if (v !== undefined && v !== null && typeof v !== 'object') out[k] = String(v);
    });
    return out;
  }
  function hasHeader(headers, name) {
    name = name.toLowerCase();
    return Object.keys(headers).some(function (k) { return k.toLowerCase() === name; });
  }
  function query(params) {
    if (!params) return '';
    if (params instanceof G.URLSearchParams) return params.toString();
    var parts = [];
    Object.keys(params).forEach(function (key) {
      var value = params[key];
      if (value === undefined || value === null) return;
      var values = Array.isArray(value) ? value : [value];
      var name = Array.isArray(value) ? key + '[]' : key;
      values.forEach(function (v) {
        if (v instanceof Date) v = v.toISOString();
        else if (typeof v === 'object') v = JSON.stringify(v);
        parts.push(encodeURIComponent(name) + '=' + encodeURIComponent(String(v)));
      });
    });
    return parts.join('&');
  }
  function axiosError(message, code, config, response) {
    var error = new Error(message);
    error.name = 'AxiosError';
    error.code = code;
    error.config = config;
    error.isAxiosError = true;
    if (response) {
      error.response = response;
      error.status = response.status;
    }
    error.toJSON = function () { return { message: message, code: code, status: error.status }; };
    return error;
  }
  function merge(a, b) {
    var out = {};
    [a || {}, b || {}].forEach(function (source) {
      Object.keys(source).forEach(function (k) {
        out[k] = k === 'headers'
          ? Object.assign({}, out.headers || {}, source.headers || {})
          : source[k];
      });
    });
    return out;
  }

  function request(defaults, config) {
    config = merge(defaults, config);
    var method = String(config.method || 'get').toUpperCase();
    var url = String(config.url || '');
    if (config.baseURL && !/^https?:/i.test(url)) {
      url = String(config.baseURL).replace(/\\/+\$/, '') + '/' + url.replace(/^\\/+/, '');
    }
    var qs = query(config.params);
    if (qs) url += (url.indexOf('?') >= 0 ? '&' : '?') + qs;

    var headers = Object.assign(
      { 'Accept': 'application/json, text/plain, */*' },
      scalarHeaders(config.headers)
    );
    var body = config.data;
    if (body !== undefined && body !== null && typeof body !== 'string') {
      if (body instanceof G.URLSearchParams) {
        body = body.toString();
        if (!hasHeader(headers, 'content-type')) headers['Content-Type'] = 'application/x-www-form-urlencoded';
      } else if (body instanceof G.FormData) {
        // fetch sends it as multipart, with the boundary in its own type.
      } else if (!(body instanceof ArrayBuffer) && !(body instanceof Uint8Array)) {
        body = JSON.stringify(body);
        if (!hasHeader(headers, 'content-type')) headers['Content-Type'] = 'application/json';
      }
    }

    var controller = new G.AbortController();
    var timer = null;
    var timedOut = false;
    var outer = config.signal;
    if (outer && outer.aborted) {
      return Promise.reject(axiosError('canceled', 'ERR_CANCELED', config));
    }
    if (outer && outer.addEventListener) {
      outer.addEventListener('abort', function () { controller.abort(); });
    }
    if (config.timeout > 0) {
      timer = G.setTimeout(function () { timedOut = true; controller.abort(); }, config.timeout);
    }
    var binary = config.responseType === 'arraybuffer';

    return G.fetch(url, {
      method: method,
      headers: headers,
      body: body === undefined || body === null ? undefined : body,
      redirect: config.maxRedirects === 0 ? 'manual' : 'follow',
      signal: controller.signal,
      binary: binary
    }).then(function (res) {
      if (res._networkError) {
        throw axiosError(res._networkError, 'ERR_NETWORK', config);
      }
      var responseHeaders = {};
      res.headers.forEach(function (value, key) { responseHeaders[key] = value; });
      if (res.setCookies && res.setCookies.length) {
        responseHeaders['set-cookie'] = res.setCookies.slice();
      }
      var read = binary ? res.arrayBuffer() : res.text();
      return read.then(function (raw) {
        return { res: res, headers: responseHeaders, raw: raw };
      });
    }).then(function (read) {
      // A step of its own, not inside the read: a throw here rejects a promise
      // that already has its handler, instead of one that gets it a turn
      // later and is logged as an unhandled rejection meanwhile.
      var res = read.res, responseHeaders = read.headers, raw = read.raw;
      var data = raw;
      if (!binary && config.responseType !== 'text' && typeof raw === 'string') {
        try { data = raw ? JSON.parse(raw) : raw; } catch (e) { data = raw; }
      }
      var response = {
        data: data,
        status: res.status,
        statusText: res.statusText,
        headers: responseHeaders,
        config: config,
        request: { url: url, responseURL: res.url, res: { responseUrl: res.url } }
      };
      var validate = config.validateStatus === undefined
        ? function (s) { return s >= 200 && s < 300; }
        : config.validateStatus;
      if (validate && !validate(res.status)) {
        throw axiosError(
          'Request failed with status code ' + res.status,
          res.status >= 500 ? 'ERR_BAD_RESPONSE' : 'ERR_BAD_REQUEST',
          config,
          response
        );
      }
      return response;
    }).then(null, function (error) {
      if (error && error.isAxiosError && error.response) throw error;
      if (timedOut) {
        throw axiosError('timeout of ' + config.timeout + 'ms exceeded', 'ECONNABORTED', config);
      }
      if (error && error.name === 'AbortError') throw axiosError('canceled', 'ERR_CANCELED', config);
      throw error && error.isAxiosError ? error : axiosError(String(error && error.message || error), 'ERR_NETWORK', config);
    }).then(function (response) {
      if (timer) G.clearTimeout(timer);
      return response;
    }, function (error) {
      if (timer) G.clearTimeout(timer);
      throw error;
    });
  }

  function createAxios(defaults) {
    var instance = function (urlOrConfig, config) {
      return typeof urlOrConfig === 'string'
        ? request(defaults, Object.assign({}, config, { url: urlOrConfig }))
        : request(defaults, urlOrConfig || {});
    };
    instance.defaults = defaults;
    instance.request = function (config) { return request(defaults, config || {}); };
    ['get', 'delete', 'head', 'options'].forEach(function (method) {
      instance[method] = function (url, config) {
        return request(defaults, Object.assign({}, config, { url: url, method: method }));
      };
    });
    ['post', 'put', 'patch'].forEach(function (method) {
      instance[method] = function (url, data, config) {
        return request(defaults, Object.assign({}, config, { url: url, method: method, data: data }));
      };
    });
    instance.create = function (more) { return createAxios(merge(defaults, more)); };
    var noInterceptors = { use: function () { return 0; }, eject: function () {}, clear: function () {} };
    instance.interceptors = { request: noInterceptors, response: noInterceptors };
    instance.isAxiosError = function (e) { return !!(e && e.isAxiosError); };
    instance.isCancel = function (e) { return !!(e && e.code === 'ERR_CANCELED'); };
    instance['default'] = instance;
    return instance;
  }
  var axios = createAxios({ headers: {} });

  // ------------------------------------------------------- browser and keys
  function cookieMap(header) {
    var map = {};
    String(header || '').split(';').forEach(function (pair) {
      var at = pair.indexOf('=');
      if (at > 0) map[pair.slice(0, at).trim()] = pair.slice(at + 1).trim();
    });
    return map;
  }

  // vega-app shows the page in a WebView until its check clears. Here the
  // app's own browser clears it (Cloudflare.solve, for a site that refused
  // this run), then the page is fetched with the clearance.
  function openWebView(url, options) {
    options = options || {};
    return G.Cloudflare.solve(String(url)).then(function (grant) {
      if (!grant) throw new Error('The site check was not cleared');
      var headers = Object.assign({}, scalarHeaders(options.headers), grant);
      return G.fetch(String(url), { headers: headers }).then(function (res) {
        return res.text().then(function (data) {
          var cookie = grant.Cookie || '';
          return {
            data: data,
            cookies: cookie,
            cookie: cookie,
            cookieMap: cookieMap(cookie),
            userAgent: grant['User-Agent'] || '',
            url: res.url || String(url)
          };
        });
      });
    });
  }

  function getCookies(url) {
    return Promise.resolve(cookieMap(G.__nuvio_bridge('nuvio_cookies', { url: String(url) })));
  }

  function digest(algorithm, data, options) {
    var C = G.CryptoJS;
    var name = String(algorithm || 'SHA-256').toUpperCase().replace('-', '');
    var fn = { MD5: C.MD5, SHA1: C.SHA1, SHA256: C.SHA256, SHA384: C.SHA384, SHA512: C.SHA512 }[name];
    if (!fn) return Promise.reject(new Error('Unsupported digest algorithm: ' + algorithm));
    var hash = fn(String(data));
    var base64 = options && String(options.encoding).toLowerCase() === 'base64';
    return Promise.resolve(hash.toString(base64 ? C.enc.Base64 : C.enc.Hex));
  }

  var Crypto = Object.freeze({
    CryptoDigestAlgorithm: Object.freeze({
      SHA1: 'SHA-1', SHA256: 'SHA-256', SHA384: 'SHA-384', SHA512: 'SHA-512', MD5: 'MD5'
    }),
    CryptoEncoding: Object.freeze({ HEX: 'hex', BASE64: 'base64' }),
    digestStringAsync: digest,
    getRandomBytesAsync: function (count) {
      return Promise.resolve(G.crypto.getRandomValues(new Uint8Array(Math.max(0, Math.min(1024, count | 0)))));
    },
    randomUUID: function () { return G.crypto.randomUUID(); }
  });

  G.__vega_context = Object.freeze({
    axios: axios,
    cheerio: G.cheerio,
    Crypto: Crypto,
    commonHeaders: COMMON_HEADERS,
    getBaseUrl: function (value) {
      var entry = BASE_URLS[String(value)];
      return Promise.resolve(entry && entry.url ? String(entry.url) : '');
    },
    openWebView: openWebView,
    getCookies: getCookies,
    kvStore: kvStore
  });
})(globalThis);
''';

/// Calls the loaded module and reports `{result, state, kv}` (or `error`).
///
/// With [exportName], that function is called with [args]. Without one, the
/// [resolve] exports are read, a function among them called with [args] — a
/// catalog module's `catalog` and `genres` may be either.
String vegaInvoke({
  String? exportName,
  List<String> resolve = const [],
  Map<String, dynamic> args = const {},
}) =>
    '''
(async function () {
  function finish(doc) {
    doc.state = globalThis.__vega_state();
    doc.kv = globalThis.__vega_kv();
    var text;
    try { text = JSON.stringify(doc); } catch (e) {
      text = JSON.stringify({ error: 'The provider returned something that is not JSON', state: doc.state, kv: doc.kv });
    }
    __nuvio_result(text);
  }
  try {
    var exported = (module && module.exports) || {};
    var args = ${jsonEncode(args)};
    args.signal = new AbortController().signal;
    args.providerContext = globalThis.__vega_context;
    var name = ${jsonEncode(exportName)};
    var result;
    if (name) {
      if (typeof exported[name] !== 'function') {
        throw new Error('The provider module does not export ' + name);
      }
      result = await exported[name](args);
    } else {
      result = {};
      var names = ${jsonEncode(resolve)};
      for (var i = 0; i < names.length; i++) {
        var value = exported[names[i]];
        result[names[i]] = typeof value === 'function' ? await value(args) : value;
      }
    }
    finish({ result: result === undefined ? null : result });
  } catch (e) {
    finish({ error: (e && e.message) ? String(e.message) : String(e) });
  }
})();
''';
