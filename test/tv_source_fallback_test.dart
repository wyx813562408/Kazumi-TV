import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/services/player/tv_source_fallback.dart';
import 'package:kazumi/services/plugin/rule_engine_models.dart';
import 'package:kazumi/utils/episode_url.dart';

class _Plugin extends Fake implements Plugin {
  _Plugin(this.name, this.load) : baseUrl = 'https://$name.invalid';

  @override
  String name;
  @override
  String baseUrl;
  final Future<List<Road>> Function(RuleCancelToken?) load;

  @override
  Future<List<Road>> queryChapterRoads(
    String source, {
    RuleCancelToken? cancelToken,
  }) => load(cancelToken);

  @override
  String buildFullUrl(String urlItem) => normalizeEpisodeUrl(baseUrl, urlItem);
}

void main() {
  const title = '葬送的芙莉莲 第二季';
  final current = TvSourceOption(
    _Plugin('original', (_) async => fail('already has roads')),
    title,
    '/show/original',
  );
  Road road(Map<String, String> entries) => Road(
    name: '线路',
    identifier: entries.keys.toList(),
    data: entries.values.toList(),
  );
  final original = road({'第01集': '/watch/1', '第02集': '/watch/2'});

  test('pause, seek and rising buffer reset the TV stall clock', () {
    final watch = TvStallWatch();
    bool tick({bool wait = true, int buffered = 5, int at = 0}) => watch.tick(
      position: Duration(seconds: at),
      buffer: Duration(seconds: buffered),
      waiting: wait,
    );
    for (var i = 0; i < 17; i++) {
      expect(tick(), isFalse);
    }
    expect(tick(wait: false), isFalse);
    expect(tick(buffered: 6), isFalse);
    for (var i = 0; i < 17; i++) {
      expect(tick(buffered: 6), isFalse);
    }
    expect(tick(buffered: 6, at: 1), isFalse);
    for (var i = 0; i < 17; i++) {
      expect(tick(buffered: 6, at: 1), isFalse);
    }
    expect(tick(buffered: 6, at: 1), isTrue);
  });

  test(
    'history rechecks the selected source before matching a season',
    () async {
      final plugin = _Plugin('other', (_) async => [original]);
      final queue = TvSourceFallback(
        current: TvSourceOption(current.plugin, '葬送的芙莉莲', current.src),
        roads: [original],
        road: 0,
        episode: 1,
        confirmHistoryTitle: true,
        alternatives: (_) async => [
          current,
          TvSourceOption(plugin, '葬送的芙莉莲', '/s1'),
          TvSourceOption(plugin, title, '/s2'),
        ],
      );
      expect((await queue.next())?.source.src, '/s2');
    },
  );

  test('the same episode does not retry indefinitely', () async {
    final queue = TvSourceFallback(
      current: current,
      roads: [
        original,
        for (var i = 0; i < 9; i++) road({'01': '/alt/$i'}),
      ],
      road: 0,
      episode: 1,
      alternatives: (_) async => [],
    );
    for (var i = 0; i < 5; i++) {
      expect((await queue.next())?.road, i + 1);
    }
    expect(await queue.next(), isNull);
  });

  test(
    'try a different local road first and never retry a failed page',
    () async {
      var searches = 0;
      final fallback = TvSourceFallback(
        current: current,
        roads: [
          original,
          road({'EP02': 'https://original.invalid/watch/2'}),
          road({'2': '/backup/2', '1': '/backup/1'}),
          road({'第2话': '/backup/2'}),
        ],
        road: 0,
        episode: 2,
        alternatives: (_) async {
          searches++;
          return [];
        },
      );
      final result = (await fallback.next())!;
      expect(result.source.plugin, same(current.plugin));
      expect((result.road, result.episode), (2, 1));
      expect(searches, 0);
      expect(await fallback.next(), isNull);
      expect(await fallback.next(), isNull);
      expect(searches, 1);
    },
  );

  test('filter by season and episode, then respect provider order', () async {
    final queries = <String>[];
    TvSourceOption option(
      String name,
      List<Road> roads, {
      String show = title,
    }) {
      final plugin = _Plugin(name, (_) async {
        queries.add(name);
        if (name == 'failed') throw StateError('unavailable');
        return roads;
      });
      return TvSourceOption(plugin, show, '/show/$name');
    }

    final fallback = TvSourceFallback(
      current: current,
      roads: [original],
      road: 0,
      episode: 2,
      alternatives: (_) async => [
        option('wrong', [original], show: '葬送的芙莉莲 第一季'),
        option('missing', [
          road({'第1集': '/1', 'SP02': '/sp'}),
        ]),
        option('failed', []),
        option('first', [
          road({'1': '/1'}),
          road({'EP02': '/2', 'EP01': '/1'}),
        ], show: '葬送的芙莉莲 Season 2'),
        option('second', [original]),
      ],
    );
    final first = (await fallback.next())!;
    expect(first.source.plugin.name, 'first');
    expect((first.road, first.episode), (1, 1));
    expect(first.roads[first.road].identifier[first.episode - 1], 'EP02');
    final second = (await fallback.next())!;
    expect(second.source.plugin.name, 'second');
    expect((second.road, second.episode), (0, 2));
    expect(await fallback.next(), isNull);
    expect(queries, ['missing', 'failed', 'first', 'second']);
  });

  for (final duringSearch in [true, false]) {
    final stage = duringSearch ? 'search' : 'chapter request';
    test('cancel ignores a late $stage result', () async {
      final started = Completer<RuleCancelToken?>();
      final release = Completer<void>();
      final delayed = _Plugin('delayed', (token) async {
        if (!duringSearch) {
          started.complete(token);
          await release.future;
        }
        return [original];
      });
      final fallback = TvSourceFallback(
        current: current,
        roads: [original],
        road: 0,
        episode: 2,
        alternatives: (token) async {
          if (duringSearch) {
            started.complete(token);
            await release.future;
          }
          return [TvSourceOption(delayed, title, '/show/other')];
        },
      );
      final pending = fallback.next();
      final token = await started.future;
      fallback.cancel();
      release.complete();
      expect(await pending, isNull);
      expect(token?.isCancelled, isTrue);
      expect(await fallback.next(), isNull);
    });
  }
}
