import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_inappwebview_platform_interface/flutter_inappwebview_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:kazumi/request/core/network_config.dart';

/// Old Android WebViews only evaluate user scripts in the top frame. A
/// cross-origin player needs the missing global in its own JavaScript realm.
class TvLegacyScript {
  TvLegacyScript({http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? _newClient;

  static const _maxBytes = 1024 * 1024;
  static const _playerOrigin = 'https://yyds.wuzhoupai.com:8443';
  static const _ageOrigin = 'https://www.agedm.io';
  static const _flat = '''
if (typeof Array.prototype.flat !== 'function') {
  Object.defineProperty(Array.prototype, 'flat', {
    configurable: true, writable: true, value: function (depth) {
      var out = [];
      function append(list, n) {
        Array.prototype.forEach.call(list, function (v) {
          if (n > 0 && Array.isArray(v)) append(v, n - 1);
          else out.push(v);
        });
      }
      append(this, depth === undefined ? 1 : Math.floor(Number(depth)));
      return out;
    }
  });
}
''';

  // Only URL strings travel between the known player and its embedding page.
  // No request data, headers or response bodies are forwarded.
  static const _checkUrl = r'''
  function valid(url) {
    if (typeof url !== 'string' || url.length > 8192) return false;
    try {
      var u = new URL(url);
      return u.protocol === 'https:' && !u.username && !u.password &&
        !u.hash && /^[a-z0-9.-]+\.[a-z]{2,}$/i.test(u.hostname) &&
        !/\.(local|internal|localhost)$/i.test(u.hostname);
    } catch (e) { return false; }
  }
''';

  static bool isAgePage(Uri? uri) =>
      uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      uri.origin == _ageOrigin;

  static const receiver =
      '''
(function () {
  if (location.origin !== '$_ageOrigin' || window !== window.top ||
      window.__kazumiAgeListener) return;
  window.__kazumiAgeListener = true;
  $_checkUrl
  window.addEventListener('message', function (event) {
    if (!event.isTrusted || event.origin !== '$_playerOrigin' ||
        !Array.isArray(event.data) || event.data.length !== 2 ||
        event.data[0] !== 'kazumi:media' || !valid(event.data[1])) return;
    var frames = document.querySelectorAll('iframe');
    for (var i = 0; i < frames.length; i++) {
      if (frames[i].contentWindow === event.source &&
          window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        window.flutter_inappwebview.callHandler('VideoBridgeDebug', event.data[1]);
        return;
      }
    }
  });
})();
''';

  static const _shim =
      '''
if (typeof window.globalThis === 'undefined') {
  Object.defineProperty(window, 'globalThis', {
    value: window, configurable: true, writable: true
  });
}
(function () {
  if (location.origin !== '$_playerOrigin' || window === window.parent ||
      window.__kazumiAgePlayer) return;
  window.__kazumiAgePlayer = true;
  $_checkUrl
  var last;
  function media(url) {
    if (!valid(url) || url === last) return;
    last = url;
    function send() { window.parent.postMessage(['kazumi:media', url], '$_ageOrigin'); }
    send();
    // On old WebViews the main-frame JS bridge may arrive after the iframe.
    setTimeout(send, 500);
    setTimeout(send, 2000);
  }
  function playlist(url, text) {
    if (typeof text === 'string' && text.trim().indexOf('#EXTM3U') === 0) media(url);
  }
  var open = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method) {
    if (String(method).toUpperCase() === 'GET') {
      this.addEventListener('load', function () {
        if (this.status === 200 && (!this.responseType || this.responseType === 'text')) {
          playlist(this.responseURL, this.responseText);
        }
      }, {once:true});
    }
    return open.apply(this, arguments);
  };
  if (window.fetch && window.Response) {
    var fetch = window.fetch, text = Response.prototype.text, gets = new WeakSet();
    window.fetch = function (input, init) {
      var method = (init && init.method) || (input && input.method) || 'GET';
      var promise = fetch.apply(this, arguments);
      if (String(method).toUpperCase() !== 'GET') return promise;
      return promise.then(function (response) {
        if (response.ok) gets.add(response);
        return response;
      });
    };
    Response.prototype.text = function () {
      var result = text.apply(this, arguments), url = this.url;
      if (!gets.has(this)) return result;
      return result.then(function (value) { playlist(url, value); return value; });
    };
  }
  function scan() {
    var tags = document.querySelectorAll('video[src],video source[src]');
    for (var i = 0; i < tags.length; i++) {
      if (valid(tags[i].src)) { media(tags[i].src); return; }
    }
  }
  new MutationObserver(scan).observe(document.documentElement, {
    subtree:true, childList:true, attributes:true, attributeFilter:['src']
  });
  scan();
})();
''';
  static http.Client _newClient() => IOClient(
    NetworkConfig.fromSettings()
        .copyWith(allowBadCertificates: false)
        .createHttpClient(),
  );

  final http.Client Function() _clientFactory;
  http.Client? _client;

  void cancel() {
    _client?.close();
    _client = null;
  }

  Future<WebResourceResponse?> intercept(WebResourceRequest request) async {
    final uri = request.url;
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return null;
    }
    final age =
        uri.origin == _playerOrigin &&
        uri.path == '/Play/khd_play_age_unzip.js';
    final xzh =
        uri.origin == 'https://xzhacg.com' &&
        uri.path == '/usr/themes/QMHY/assets/js/uikit.min.js';
    if (request.isForMainFrame != false ||
        request.isRedirect == true ||
        request.method != 'GET' ||
        !(age || xzh) ||
        _client != null) {
      return null;
    }

    final client = _client = _clientFactory();
    try {
      final response = await _load(
        client,
        request,
        age,
      ).timeout(const Duration(seconds: 6));
      return identical(_client, client) ? response : null;
    } on Exception {
      // Fall back to WebView's ordinary request, including its TLS checks.
      return null;
    } finally {
      if (identical(_client, client)) {
        cancel();
      }
    }
  }

  Future<WebResourceResponse?> _load(
    http.Client client,
    WebResourceRequest request,
    bool age,
  ) async {
    final get = http.Request('GET', Uri.parse(request.url.toString()))
      ..followRedirects = false;
    request.headers?.forEach((key, value) {
      if (const {
        'user-agent',
        'accept',
        'accept-language',
      }.contains(key.toLowerCase())) {
        get.headers[key] = value;
      }
    });
    final response = await client.send(get);
    final type = response.headers['content-type']?.toLowerCase() ?? '';
    final mime = type.split(';').first.trim();
    if (response.statusCode != 200 ||
        !const {'application/javascript', 'text/javascript'}.contains(mime) ||
        (type.contains('charset') && !type.contains('utf-8')) ||
        (response.contentLength ?? 0) > _maxBytes) {
      return null;
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > _maxBytes) {
        return null;
      }
      bytes.add(chunk);
    }
    final script = utf8.decode(bytes.takeBytes());
    if (!script.contains(age ? 'globalThis' : '.flat(')) {
      return null;
    }
    final prefix = age ? _shim : _flat;
    // Keep a leading strict-mode directive effective.
    final strict = RegExp(r'''^\s*["']use strict["']''').hasMatch(script);
    final headers = Map.of(response.headers)
      ..removeWhere(
        (key, _) => const {
          'content-length',
          'content-encoding',
          'transfer-encoding',
          'connection',
          'etag',
          'content-md5',
          'digest',
          'set-cookie',
          'last-modified',
        }.contains(key.toLowerCase()),
      )
      ..['cache-control'] = 'no-store';
    return WebResourceResponse(
      statusCode: 200,
      reasonPhrase: 'OK',
      contentType: mime,
      headers: headers,
      data: utf8.encode('${strict ? '"use strict";' : ''}$prefix$script'),
    );
  }
}
