import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/my/watch_stats.dart';
import 'package:kazumi/pages/history/tv_history_view.dart';
import 'package:kazumi/pages/my/my_controller.dart';
import 'package:kazumi/pages/my/my_space_view.dart';
import 'package:kazumi/pages/my/tv_my_space_view.dart';
import 'package:kazumi/repositories/danmaku_shield_repository.dart';
import 'package:kazumi/repositories/history_repository.dart';

History _entry(int id, String name, {bool offline = false}) {
  final item = BangumiItem.fromJson({
    'id': id,
    'name': name,
    'rating': <String, dynamic>{},
    'images': <String, String>{},
  });
  return History(
    item,
    1,
    '测试来源',
    DateTime(2026, 1, id),
    'https://example.org/$id',
    '',
    entryKind: offline ? HistoryEntryKind.offline : HistoryEntryKind.online,
  )..progresses[1] = Progress(1, 0, 12000);
}

class _Histories extends Fake implements IHistoryRepository {
  _Histories(this.entries);
  final List<History> entries;

  @override
  Stream<void> get changes => const Stream.empty();

  @override
  List<History> getAllHistories() => entries;
}

class _Shield extends Fake implements IDanmakuShieldRepository {}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  test('TV watch stats work without a download repository', () {
    final controller = MyController.online(
      _Histories([_entry(1, '第一部')]),
      _Shield(),
    );
    controller.attach();
    addTearDown(controller.detach);
    expect(controller.watchStats.watchedBangumiCount, 1);
    expect(controller.watchStats.watchedEpisodeCount, 1);
    expect(controller.watchStats.downloadTaskCount, 0);
  });

  test('TV resume row keeps only the newest three playable series', () {
    final source = _Histories([
      _entry(6, '旧的本地记录', offline: true),
      _entry(5, '无播放地址')..lastSrc = '',
      _entry(4, '最新'),
      _entry(4, '同一部的其他来源')..adapterName = '其他来源',
      _entry(3, '第三部'),
      _entry(2, '第二部'),
      _entry(1, '第一部'),
    ]);
    final controller = MyController.online(source, _Shield());
    controller.attach();
    addTearDown(controller.detach);
    expect(controller.recentHistory.map((e) => e.bangumiItem.name), [
      '最新',
      '第三部',
      '第二部',
    ]);
  });

  for (final size in const [Size(960, 540), Size(1280, 720)]) {
    testWidgets('TV remote opens the three shortcuts at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final opened = <MyDestination>[];
      var settingsOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Padding(
            padding: const EdgeInsets.only(top: 76),
            child: TvMySpaceView(
              stats: const WatchStats(),
              recent: const [],
              onResume: (_) => fail('No recent entries'),
              onOpen: opened.add,
              onSettings: () => settingsOpened = true,
            ),
          ),
        ),
      );
      expect(find.textContaining('下载'), findsNothing);
      expect(find.text('继续观看'), findsNothing);
      expect(find.byType(InkWell), findsNWidgets(3));
      Focus.of(tester.element(find.text('历史记录'))).requestFocus();
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.select);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(Focus.of(tester.element(find.text('规则管理'))).hasFocus, isTrue);
      await _press(tester, LogicalKeyboardKey.select);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(Focus.of(tester.element(find.text('电视设置'))).hasFocus, isTrue);
      await _press(tester, LogicalKeyboardKey.select);
      expect(opened, [MyDestination.history, MyDestination.rules]);
      expect(settingsOpened, isTrue);
    });
  }

  testWidgets('TV remote resumes the selected recent episode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(960, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final entries = [_entry(3, '第三部'), _entry(2, '第二部'), _entry(1, '第一部')];
    History? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Padding(
          padding: const EdgeInsets.only(top: 76),
          child: TvMySpaceView(
            stats: const WatchStats(
              watchedBangumiCount: 3,
              watchedEpisodeCount: 7,
            ),
            recent: entries,
            onResume: (entry) => selected = entry,
            onOpen: (_) =>
                fail('A shortcut was activated instead of the episode'),
            onSettings: () => fail('Settings were activated'),
          ),
        ),
      ),
    );
    expect(find.text('已看 3 部 · 7 集'), findsOneWidget);
    expect(find.text('看到 0:12'), findsNWidgets(3));
    Focus.of(tester.element(find.text('历史记录'))).requestFocus();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(Focus.of(tester.element(find.text('第三部'))).hasFocus, isTrue);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.select);
    expect(selected, same(entries[1]));
  });

  testWidgets('TV search opens from the remote and narrows the history list', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TvHistoryView(
          entries: [_entry(1, '第一部'), _entry(2, '第二部')],
          editing: false,
          onToggleEditing: () {},
          onClear: () {},
          itemBuilder: (entry, _) => Text(entry.bangumiItem.name),
        ),
      ),
    );
    expect(find.text('在线'), findsNothing);
    Focus.of(tester.element(find.text('搜索'))).requestFocus();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.select);
    expect(find.text('搜索历史记录'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '第二');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('第二部'), findsOneWidget);
    expect(find.text('第一部'), findsNothing);
    Focus.of(tester.element(find.text('清除搜索'))).requestFocus();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.select);
    expect(find.text('第一部'), findsOneWidget);
  });

  testWidgets(
    'TV keeps old history and the online filter without a cache tab',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TvHistoryView(
            entries: [_entry(1, '旧记录', offline: true), _entry(2, '新记录')],
            editing: false,
            onToggleEditing: () {},
            onClear: () {},
            itemBuilder: (entry, _) => Text(entry.bangumiItem.name),
          ),
        ),
      );
      expect(find.text('缓存'), findsNothing);
      expect(find.text('旧记录'), findsOneWidget);
      Focus.of(tester.element(find.text('在线'))).requestFocus();
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.text('旧记录'), findsNothing);
      expect(find.text('新记录'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.text('旧记录'), findsOneWidget);
    },
  );
}
