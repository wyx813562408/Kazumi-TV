import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kazumi/bean/tv/tv_poster_scope.dart';
import 'package:kazumi/services/network/image_acceleration.dart';
import 'package:kazumi/services/network/tv_poster_loader.dart';
import 'package:kazumi/utils/tv.dart';

final _cover = Uri.parse('https://lain.bgm.tv/r/400/pic/cover/l/ab/cd/1.jpg');
final _png = File('assets/images/loading.png').readAsBytesSync();

http.StreamedResponse _ok() => http.StreamedResponse(
  Stream.value(_png),
  200,
  headers: {'content-type': 'image/png'},
);

class _Connections {
  _Connections(this.respond);
  final FutureOr<http.StreamedResponse> Function(http.BaseRequest, bool)
  respond;
  final attempts = <String>[];
  int released = 0;
  ImageConnection open(Uri uri, bool ech) {
    attempts.add(ech ? 'ech' : uri.host);
    return (
      send: (req) async => respond(req, ech),
      release: () {
        released++;
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const auto = ImageAcceleration.automatic;
  test(
    'automatic routing is offered only on TV and only for public images',
    () {
      expect(ImageAcceleration.options.contains(auto), isTv);
      expect(TvPosterLoader.supports(_cover), isTrue);
      expect(
        TvPosterLoader.supports(
          Uri.parse('https://api.bgm.tv/v0/subjects/1/image?type=large'),
        ),
        isTrue,
      );
      for (final url in [
        'https://example.org/pic/a.jpg',
        'https://api.bgm.tv/v0/subjects/1',
        'https://lain.bgm.tv/private',
        'https://user@lain.bgm.tv/pic/a.jpg',
      ]) {
        expect(TvPosterLoader.supports(Uri.parse(url)), isFalse);
      }
    },
  );

  test(
    'TV retries refused direct requests and remembers a working mirror',
    () async {
      final loader = TvPosterLoader();
      final requests = <http.BaseRequest>[];
      final calls = _Connections((req, _) {
        requests.add(req);
        if (req.url.host == 'lain.bgm.tv') {
          throw const SocketException('unreachable');
        }
        return _ok();
      });
      final result = await loader.load(_cover, auto, {
        'authorization': 'private',
        'cookie': 'private',
      }, calls.open);
      expect(await result.content.expand((chunk) => chunk).toList(), _png);
      expect(result.contentLength, _png.length);
      expect(requests.last.headers.containsKey('authorization'), isFalse);
      expect(requests.last.headers.containsKey('cookie'), isFalse);
      expect(
        requests.last.url.queryParameters['url'],
        'lain.bgm.tv${_cover.path}',
      );
      await loader.load(
        _cover.replace(path: '/pic/cover/l/other.jpg'),
        auto,
        null,
        calls.open,
      );
      expect(calls.attempts, ['lain.bgm.tv', 'wsrv.nl', 'wsrv.nl']);
      expect(calls.released, 3);
    },
  );

  test(
    'a hanging connection and a stalled body are both cancelled, then ECH succeeds',
    () async {
      final loader = TvPosterLoader(
        headerTimeout: const Duration(milliseconds: 40),
        idleTimeout: const Duration(milliseconds: 40),
      );
      final stalled = StreamController<List<int>>();
      addTearDown(stalled.close);
      var aborted = false;
      final calls = _Connections((req, ech) {
        if (ech) return _ok();
        if (req.url.host == 'wsrv.nl') {
          return http.StreamedResponse(stalled.stream, 200);
        }
        (req as http.AbortableRequest).abortTrigger!.then((_) {
          aborted = true;
        });
        return Completer<http.StreamedResponse>().future;
      });
      final result = await loader.load(_cover, auto, null, calls.open);
      expect(result.contentLength, _png.length);
      expect(aborted, isTrue);
      expect(stalled.hasListener, isFalse);
      expect(calls.attempts, ['lain.bgm.tv', 'wsrv.nl', 'ech']);
      expect(calls.released, 3);
    },
  );

  test(
    'rejects HTML masquerading as a JPEG, an empty body, and an interrupted download',
    () async {
      for (final invalid in [
        Stream.value('<html>not a cover</html>'.codeUnits),
        const Stream<List<int>>.empty(),
        Stream<List<int>>.error(const HttpException('disconnected')),
      ]) {
        final calls = _Connections(
          (req, _) => req.url.host == 'wsrv.nl'
              ? _ok()
              : http.StreamedResponse(
                  invalid,
                  200,
                  headers: {'content-type': 'image/jpeg'},
                ),
        );
        final result = await TvPosterLoader().load(
          _cover,
          auto,
          null,
          calls.open,
        );
        expect(result.contentLength, _png.length);
        expect(calls.released, 2);
      }
    },
  );

  test('304 reuses a cached file, without a retry', () async {
    final calls = _Connections(
      (req, _) => http.StreamedResponse(const Stream.empty(), 304),
    );
    final result = await TvPosterLoader().load(_cover, auto, {
      'if-none-match': 'test',
    }, calls.open);
    expect(result.statusCode, 304);
    expect(calls.released, 1);
  });

  test(
    'failed auto stops after three attempts and manual routes stay pinned',
    () async {
      for (final mode in ImageAcceleration.values) {
        final calls = _Connections(
          (req, _) => http.StreamedResponse(const Stream.empty(), 503),
        );
        await expectLater(
          TvPosterLoader().load(_cover, mode, null, calls.open),
          throwsA(isA<HttpException>()),
        );
        expect(calls.attempts, switch (mode) {
          ImageAcceleration.automatic => ['lain.bgm.tv', 'wsrv.nl', 'ech'],
          ImageAcceleration.direct => ['lain.bgm.tv'],
          ImageAcceleration.mirror => ['wsrv.nl'],
          ImageAcceleration.ech => ['ech'],
        });
        expect(calls.released, calls.attempts.length);
      }
    },
  );

  testWidgets(
    'changing routes refreshes mounted posters and bypasses the old URL key',
    (tester) async {
      final keys = <String?>[];
      final child = Builder(
        builder: (context) {
          keys.add(TvPosterScope.cacheKey(context, _cover.toString()));
          expect(
            TvPosterScope.cacheKey(context, 'https://example.org/a.png'),
            isNull,
          );
          return const SizedBox.shrink();
        },
      );
      for (final mode in [auto, ImageAcceleration.mirror]) {
        await tester.pumpWidget(TvPosterScope(mode: mode, child: child));
      }
      expect(keys.length, 2);
      expect(keys.first, isNot(_cover.toString()));
      expect(keys.first, isNot(keys.last));
    },
  );
}
