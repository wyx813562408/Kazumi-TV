import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview_platform_interface/flutter_inappwebview_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kazumi/webview/video/tv_legacy_script.dart';

const _script = 'https://yyds.wuzhoupai.com:8443/Play/khd_play_age_unzip.js';
const _uiKit = 'https://xzhacg.com/usr/themes/QMHY/assets/js/uikit.min.js';
const _source = '"use strict";globalThis.title = "动画";';
const _mime = 'application/javascript';

WebResourceRequest _request([String url = _script]) => WebResourceRequest(
  url: WebUri(url),
  method: 'GET',
  isForMainFrame: false,
  isRedirect: false,
  headers: {'Cookie': 'private', 'aUtHoRiZaTiOn': 'private'},
);

TvLegacyScript _adapter(MockClientHandler send) =>
    TvLegacyScript(clientFactory: () => MockClient(send));

http.Response _js() => http.Response.bytes(
  utf8.encode(_source),
  200,
  headers: {'content-type': _mime},
);

void main() {
  test('unrelated requests never reach the HTTP client', () async {
    var calls = 0;
    final adapter = _adapter((_) async {
      calls++;
      return _js();
    });
    for (final request in [
      _request()..isForMainFrame = true,
      _request()..isRedirect = true,
      _request()..method = 'POST',
      _request(_script.replaceFirst('https:', 'http:')),
      _request(_script.replaceFirst('://', '://user@')),
      _request(_script.replaceFirst(':8443', '')),
      _request(_script.replaceFirst('.com:', '.com.example.org:')),
      _request('$_script.map'),
      _request(_uiKit.replaceFirst('xzhacg.com', 'xzhacg.com:8443')),
      _request(_uiKit.replaceFirst('QMHY', 'other')),
      _request(_uiKit.replaceFirst('https:', 'http:')),
    ]) {
      expect(await adapter.intercept(request), isNull);
    }
    expect(calls, 0);
  });

  test('only the exact XZH UIkit bundle receives the flat polyfill', () async {
    final adapter = _adapter(
      (_) async => http.Response(
        'var a = [[1,2]].flat();',
        200,
        headers: {'content-type': _mime},
      ),
    );
    final result = await adapter.intercept(_request('$_uiKit?v=3'));
    final js = utf8.decode(result!.data!);
    expect(
      js,
      stringContainsInOrder(['Array.prototype.flat', '[[1,2]].flat()']),
    );
    expect(js, isNot(contains('postMessage')));
    expect(await adapter.intercept(_request(_script)), isNull);
  });

  test('AGE receives only bounded HTTPS media messages from its frame', () {
    expect(
      TvLegacyScript.isAgePage(Uri.parse('https://www.agedm.io/play')),
      isTrue,
    );
    for (final url in [
      'http://www.agedm.io',
      'https://www.agedm.io.fake.org',
      'https://www.agedm.io:9443',
      'about:blank',
    ]) {
      expect(TvLegacyScript.isAgePage(Uri.parse(url)), isFalse);
    }
    const js = TvLegacyScript.receiver;
    expect(js, contains("event.origin !== 'https://yyds.wuzhoupai.com:8443'"));
    expect(js, contains('contentWindow === event.source'));
    expect(js, contains('url.length > 8192'));
    expect(js, contains("u.protocol === 'https:'"));
  });

  for (final mime in [_mime, 'text/javascript']) {
    test('patches UTF-8 $mime without forwarding credentials', () async {
      const url = '$_script?v=1';
      late http.Request sent;
      final adapter = _adapter((request) async {
        sent = request;
        return http.Response.bytes(
          utf8.encode(_source),
          200,
          headers: {
            'content-type': '$mime; charset=UTF-8',
            'content-security-policy': "default-src 'self'",
            'content-length': '${utf8.encode(_source).length}',
            'content-encoding': 'gzip',
          },
        );
      });
      final result = await adapter.intercept(_request(url));
      expect(sent.url.toString(), url);
      expect(sent.method, 'GET');
      expect(sent.followRedirects, isFalse);
      expect(sent.headers.containsKey('cookie'), isFalse);
      expect(sent.headers.containsKey('authorization'), isFalse);
      expect(result?.statusCode, 200);
      final body = utf8.decode(result!.data!);
      expect(body, contains("['kazumi:media', url], 'https://www.agedm.io'"));
      expect(body, contains('XMLHttpRequest.prototype.open'));
      expect(body, contains('Response.prototype.text'));
      expect(body, contains('#EXTM3U'));
      expect(
        body,
        stringContainsInOrder([
          'use strict',
          'Object.defineProperty',
          'globalThis.title = "动画";',
        ]),
      );
      final headers = result.headers!.map(
        (k, v) => MapEntry(k.toLowerCase(), v),
      );
      expect(headers['content-security-policy'], "default-src 'self'");
      expect(headers.containsKey('content-length'), isFalse);
      expect(headers.containsKey('content-encoding'), isFalse);
    });
  }

  test('falls back on invalid, oversized or failed responses', () async {
    for (final (status, type, body) in [
      (302, _mime, _source),
      (503, _mime, _source),
      (200, 'text/html', '<script>$_source</script>'),
      (200, '$_mime; charset=gbk', _source),
      (200, _mime, 'console.log(1);'),
      (200, _mime, _source + ' ' * (1 << 20)),
    ]) {
      final adapter = _adapter(
        (_) async => http.Response.bytes(
          utf8.encode(body),
          status,
          headers: {'content-type': type},
        ),
      );
      expect(await adapter.intercept(_request()), isNull);
    }
    final offline = _adapter(
      (_) async => throw http.ClientException('offline'),
    );
    expect(await offline.intercept(_request()), isNull);
  });

  test(
    'rejects invalid UTF-8 and oversized streams without a length',
    () async {
      for (final chunk in [
        <int>[0xff],
        List<int>.filled(1 << 20, 32),
      ]) {
        final adapter = TvLegacyScript(
          clientFactory: () => MockClient.streaming((_, _) async {
            return http.StreamedResponse(
              Stream.fromIterable([utf8.encode(_source), chunk]),
              200,
              headers: {'content-type': _mime},
            );
          }),
        );
        expect(await adapter.intercept(_request()), isNull);
      }
    },
  );

  test('a cancelled episode cannot deliver a late script', () async {
    final started = Completer<void>();
    final response = Completer<http.Response>();
    final adapter = _adapter((_) {
      started.complete();
      return response.future;
    });
    final pending = adapter.intercept(_request());
    await started.future;
    adapter.cancel();
    response.complete(_js());
    expect(await pending, isNull);
  });
}
