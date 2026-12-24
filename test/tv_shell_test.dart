import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/bean/tv/tv_focus_frame.dart';
import 'package:kazumi/bean/tv/tv_shelf.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/pages/menu/tv_shell.dart';

import 'tv_focus_matcher.dart';

void main() {
  testWidgets('TV switches tabs on arrows and only opens shortcuts on OK', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(960, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const labels = ['推荐', '放送表', '追番', '我的'];
    var tab = 0;
    final routes = <String>[];
    final shell = GlobalKey<TvShellState>();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TvFocusFrame(child: child!),
        home: StatefulBuilder(
          builder: (context, change) => TvShell(
            key: shell,
            selectedIndex: tab,
            onSelect: (i) => change(() => tab = i),
            onOpen: routes.add,
            child: Center(
              child: TextButton(
                onPressed: () {},
                child: Text('${labels[tab]}内容'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    void focused(String name) {
      final node = Focus.of(tester.element(find.text(name)));
      expect(node.hasFocus, isTrue, reason: name);
      expect(
        (outline(tester).center - node.rect.center).distance,
        lessThan(.01),
        reason: name,
      );
    }

    Future<void> move(
      LogicalKeyboardKey key,
      int page, [
      String? shortcut,
    ]) async {
      await tester.sendKeyEvent(key);
      await tester.idle();
      // Consecutive key presses must work before button animations finish.
      await tester.pump(const Duration(milliseconds: 16));
      expect(tab, page);
      expect(find.text('${labels[page]}内容'), findsOneWidget);
      focused(shortcut ?? labels[page]);
    }

    const left = LogicalKeyboardKey.arrowLeft;
    const right = LogicalKeyboardKey.arrowRight;
    const ok = LogicalKeyboardKey.select;
    focused('推荐');
    await move(right, 1);
    await move(right, 2);
    await move(right, 3);
    await move(right, 3, '历史');
    expect(routes, isEmpty);
    await tester.sendKeyEvent(ok);
    await tester.pumpAndSettle();
    expect(routes, ['/settings/history/']);
    await move(left, 3);
    await move(left, 2);
    await move(left, 1);
    await move(left, 0);
    await move(left, 0, '搜索');
    expect(routes, ['/settings/history/']);
    await tester.sendKeyEvent(ok);
    await tester.pumpAndSettle();
    expect(routes, ['/settings/history/', '/search/']);
    await move(right, 0);
    await move(right, 1);
    for (final key in [LogicalKeyboardKey.arrowDown, ok]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      focused('放送表内容');
      expect(shell.currentState!.returnToTabs(), isTrue);
      await tester.pumpAndSettle();
      focused('放送表');
    }
  });

  testWidgets(
    'TV direct search, back to posters and switching to an empty day',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(960, 540));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var tab = 0;
      var day = 2;
      String? route;
      int? opened;
      final shell = GlobalKey<TvShellState>();
      final item = BangumiItem.fromJson({
        'id': 444,
        'name': '很长的片名' * 15,
        'summary': '简介' * 55,
        'rating': <String, dynamic>{'score': 9.2},
        'images': <String, String>{},
      });
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => TvFocusFrame(child: child!),
          home: StatefulBuilder(
            builder: (context, change) => TvShell(
              key: shell,
              selectedIndex: tab,
              onSelect: (i) => change(() => tab = i),
              onOpen: (path) => route = path,
              child: TvShelf(
                section: (tab, day),
                items: day == 3 ? [] : [item],
                onOpen: (item) => opened = item.id,
                filters: [
                  if (tab == 1)
                    for (int i = 0; i < 7; i++)
                      TvFilter(
                        selected: i == day,
                        label: '星期$i',
                        onPressed: () => change(() => day = i),
                      ),
                ],
                empty: const Text('当天暂无番剧'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(outline(tester).isEmpty, isFalse);
      }

      const ok = LogicalKeyboardKey.select;
      const left = LogicalKeyboardKey.arrowLeft;
      const right = LogicalKeyboardKey.arrowRight;
      const down = LogicalKeyboardKey.arrowDown;
      await press(left);
      await press(ok);
      expect(route, '/search/');
      await press(right);
      await press(down);
      await press(ok);
      expect(opened, 444);
      expect(shell.currentState!.returnToTabs(), isTrue);
      await tester.pumpAndSettle();
      await press(right);
      expect(tab, 1);
      await press(down);
      await press(right);
      expect(day, 3);
      expect(find.text('当天暂无番剧'), findsOneWidget);
      await press(left);
      expect(day, 2);
      for (var i = 0; i < 3; i++) {
        await press(left);
      }
      expect(day, 0);
      expect(Focus.of(tester.element(find.text('星期0'))).hasFocus, isTrue);
      for (var i = 0; i < 7; i++) {
        await press(right);
      }
      expect(day, 6);
      expect(Focus.of(tester.element(find.text('星期6'))).hasFocus, isTrue);
      for (var i = 0; i < 4; i++) {
        await press(left);
      }
      await press(down);
      await press(LogicalKeyboardKey.arrowUp);
      expect(day, 2);
      expect(Focus.of(tester.element(find.text('星期2'))).hasFocus, isTrue);
      await press(down);
      opened = null;
      await press(ok);
      expect(opened, 444);
      route = null;
      await press(LogicalKeyboardKey.browserSearch);
      expect(route, '/search/');
    },
  );

  for (final size in [const Size(960, 540), const Size(1280, 720)]) {
    testWidgets(
      'TV tabs and scrolling posters keep focus with a nested outlet at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final items = List.generate(
          18,
          (i) => BangumiItem.fromJson({
            'id': i + 1,
            'name': '动画 ${i + 1}',
            'summary': '剧情简介' * 30,
            'rating': <String, dynamic>{'score': 8.5},
            'images': <String, String>{},
          }),
        );
        int? opened;
        final selected = ValueNotifier(0);
        addTearDown(selected.dispose);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => TvFocusFrame(child: child!),
            home: ValueListenableBuilder(
              valueListenable: selected,
              builder: (context, tab, _) => TvShell(
                selectedIndex: tab,
                onSelect: (index) => selected.value = index,
                onOpen: (_) {},
                child: Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute(
                    builder: (_) => TvShelf(
                      section: 'test',
                      items: items,
                      filters: [
                        TextButton(onPressed: () {}, child: const Text('热门番组')),
                      ],
                      onOpen: (item) => opened = item.id,
                      empty: const Text('无'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> press(LogicalKeyboardKey key) async {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(outline(tester).isEmpty, isFalse);
        }

        const down = LogicalKeyboardKey.arrowDown;
        const up = LogicalKeyboardKey.arrowUp;
        const ok = LogicalKeyboardKey.select;
        await press(down);
        await press(down);
        await press(ok);
        expect(opened, 1);
        await press(LogicalKeyboardKey.arrowRight);
        await press(down);
        await press(ok);
        expect(opened, 10);
        await press(down);
        await press(ok);
        expect(opened, 18);
        await press(up);
        await press(up);
        await press(up);
        await press(up);
        await press(LogicalKeyboardKey.arrowRight);
        expect(selected.value, 1);
        await press(ok);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
