import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/my/watch_stats.dart';
import 'package:kazumi/pages/my/tv_my_space_view.dart';

History _recent(int id) => History(
  BangumiItem.fromJson({
    'id': id,
    'name': '第$id部番剧的长标题' * 4,
    'rating': <String, dynamic>{},
    'images': <String, String>{},
  }),
  3,
  '来源',
  DateTime(2026, 1, id),
  'https://example.org/$id',
  '第 3 话',
)..progresses[3] = Progress(3, 0, 3945000);

void main() {
  testWidgets(
    'TV offers latest resume first and preserves focus after reorder',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(960, 540));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final entries = [_recent(3), _recent(2), _recent(1)];
      History? resumed;
      Future<void> render(List<History> items) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(960, 540),
                textScaler: TextScaler.linear(1.6),
                disableAnimations: true,
              ),
              child: TvMySpaceView(
                stats: const WatchStats(
                  watchedBangumiCount: 3,
                  watchedEpisodeCount: 3,
                ),
                recent: items,
                onResume: (entry) => resumed = entry,
                onOpen: (_) => fail('Expected a resume target'),
                onSettings: () => fail('Expected a resume target'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await render(entries);
      final latest = TvEntry.activeIn(
        FocusManager.instance.rootScope.traversalDescendants,
      );
      expect(latest, isNotNull);
      latest!.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(resumed, same(entries.first));
      await render(entries.reversed.toList());
      expect(latest.hasFocus, isTrue);
      expect(find.text('看到 1:05:45'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    },
  );
}
