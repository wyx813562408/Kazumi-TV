import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/tv/tv_focus_frame.dart';
import 'package:kazumi/bean/tv/tv_shelf.dart';
import 'package:kazumi/bean/tv/tv_spotlight.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/pages/menu/tv_shell.dart';

import 'tv_focus_matcher.dart';

List<BangumiItem> _shows(int length) => List.generate(
  length,
  (i) => BangumiItem.fromJson({
    'id': i + 1,
    'name': '动画 ${i + 1}',
    'rating': <String, dynamic>{'score': 7.1},
    'images': <String, String>{},
  }),
);

void main() {
  test('TV covers use usable URLs and fall back to smaller sizes', () {
    final item = _shows(1).single;
    item.images = {
      'large': ' https://example.org/large.jpg ',
      'common': ' //example.org/common.jpg ',
      'medium': '  ',
      'small': 'https://example.org/small.jpg',
      'grid': 'https://example.org/grid.jpg',
    };
    expect(tvCover(item), 'https://example.org/common.jpg');
    expect(tvCover(item, large: true), 'https://example.org/large.jpg');
    item.images['common'] = '';
    item.images['large'] = 'not a URL';
    expect(tvCover(item), 'https://example.org/small.jpg');
    item.images.remove('small');
    expect(tvCover(item, large: true), 'https://example.org/grid.jpg');
    item.images.remove('grid');
    expect(tvCover(item), isEmpty);
  });

  testWidgets('TV empty shelf action returns to the active filter', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(960, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var visit = false;
    await tester.pumpWidget(
      MaterialApp(
        home: TvShell(
          selectedIndex: 2,
          onSelect: (_) {},
          onOpen: (_) {},
          child: TvShelf(
            items: const [],
            section: 'collect',
            emptyTitle: '我的追番',
            onOpen: (_) {},
            filters: [
              for (final name in ['全部', '在看', '想看', '看过'])
                TvFilter(selected: name == '在看', label: name, onPressed: () {}),
            ],
            empty: FilledButton(
              onPressed: () => visit = true,
              child: const Text('去找番'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> move(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    bool focused(String label) =>
        Focus.of(tester.element(find.text(label))).hasFocus;
    await move(LogicalKeyboardKey.arrowDown);
    expect(focused('在看'), isTrue);
    await move(LogicalKeyboardKey.arrowDown);
    expect(focused('去找番'), isTrue);
    await move(LogicalKeyboardKey.select);
    expect(visit, isTrue);
    await move(LogicalKeyboardKey.arrowUp);
    expect(focused('在看'), isTrue);
  });

  testWidgets(
    'TV shelf remembers each tab, honours hidden ratings and page keys',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(960, 540));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final shell = GlobalKey<TvShellState>();
      final shows = _shows(41);
      var tab = 0;
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.6),
              disableAnimations: true,
            ),
            child: TvFocusFrame(child: child!),
          ),
          home: StatefulBuilder(
            builder: (_, change) => TvShell(
              key: shell,
              selectedIndex: tab,
              onSelect: (i) => change(() => tab = i),
              onOpen: (_) {},
              child: TvShelf(
                key: ValueKey(tab),
                section: 'same',
                items: shows,
                showRating: false,
                empty: const SizedBox.shrink(),
                onOpen: (item) => opened = item.id,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      int selected() =>
          tester.widget<TvSpotlight>(find.byType(TvSpotlight)).item.id;

      // Keep extra rows mounted for focus without starting their image loads.
      void checkPosters() {
        final images = find.byType(NetworkImgLayer, skipOffstage: false);
        expect(images, findsNWidgets(16));
        expect(images.hitTestable(), findsNWidgets(16));
      }

      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.star_rounded), findsNothing);
        expect(outline(tester).isEmpty, isFalse);
      }

      const down = LogicalKeyboardKey.arrowDown;
      const right = LogicalKeyboardKey.arrowRight;
      const left = LogicalKeyboardKey.arrowLeft;
      checkPosters();
      await press(down);
      await press(right);
      await press(LogicalKeyboardKey.pageDown);
      expect(selected(), 18);
      checkPosters();
      await press(LogicalKeyboardKey.channelUp);
      expect(selected(), 2);
      checkPosters();
      await press(down);
      await press(left);
      await press(left);
      expect(selected(), 9);
      expect(shell.currentState!.returnToTabs(), isTrue);
      await tester.pumpAndSettle();
      await press(right);
      expect(selected(), 1);
      await press(left);
      expect(selected(), 9);
      await press(down);
      await press(LogicalKeyboardKey.select);
      expect(opened, 9);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final size in [const Size(960, 540), const Size(1280, 720)]) {
    testWidgets('TV week groups dates and exposes selected metadata at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final entries = _shows(114);
      entries.first.nameCn = '包含多行标题的番剧' * 6;
      await tester.pumpWidget(
        MaterialApp(
          home: TvShell(
            selectedIndex: 1,
            onSelect: (_) {},
            onOpen: (_) {},
            child: TvShelf(
              section: 'schedule',
              items: entries,
              dayLabels: {
                for (final item in entries)
                  item.id: item.id <= 12 ? '今天' : '周五',
              },
              filters: [
                for (final day in [
                  '全周',
                  '周一',
                  '周二',
                  '周三',
                  '今天',
                  '周五',
                  '周六',
                  '周日',
                ])
                  TvFilter(selected: day == '全周', label: day, onPressed: () {}),
              ],
              onOpen: (_) {},
              empty: const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final dates = find.descendant(
        of: find.byType(InkWell),
        matching: find.text('今天'),
      );
      // One filter and a single marker for twelve posters airing today.
      expect(dates, findsNWidgets(2));
      // The hero now previews the first show before entering the grid.
      expect(
        tester.widget<TvSpotlight>(find.byType(TvSpotlight)).item,
        entries.first,
      );
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(tester.widget<TvSpotlight>(find.byType(TvSpotlight)).day, '今天');
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(tester.widget<TvSpotlight>(find.byType(TvSpotlight)).day, '周五');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'TV wall scrolls one row, preserves focus and appends at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final shows = ValueNotifier(_shows(32));
        addTearDown(shows.dispose);
        final shell = GlobalKey<TvShellState>();
        int requests = 0;
        int? opened;
        await tester.pumpWidget(
          MaterialApp(
            builder: (_, child) => TvFocusFrame(child: child!),
            home: TvShell(
              key: shell,
              selectedIndex: 0,
              onSelect: (_) {},
              onOpen: (_) {},
              child: ValueListenableBuilder(
                valueListenable: shows,
                builder: (context, items, _) => TvShelf(
                  items: items,
                  section: 'popular',
                  onLoadMore: () => requests++,
                  onOpen: (item) {
                    opened = item.id;
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const Scaffold(body: Text('详情')),
                      ),
                    );
                  },
                  empty: const Text('无'),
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
        }

        int selected() =>
            tester.widget<TvSpotlight>(find.byType(TvSpotlight)).item.id;
        Offset focusCenter() => outline(tester).center;
        final posters = find
            .descendant(
              of: find.byType(TvShelf),
              matching: find.byType(InkWell),
            )
            .hitTestable();
        expect(posters, findsNWidgets(16));
        const down = LogicalKeyboardKey.arrowDown;
        const up = LogicalKeyboardKey.arrowUp;
        const right = LogicalKeyboardKey.arrowRight;
        await press(down);
        final first = focusCenter();
        await press(right);
        await press(down);
        expect(selected(), 10);
        expect(requests, 0);
        final previous = focusCenter();
        await press(down);
        expect(selected(), 18);
        expect(focusCenter(), previous);
        expect(requests, 1);
        await press(down);
        expect(selected(), 26);
        expect(focusCenter(), previous);
        expect(requests, 1);
        shows.value = _shows(49);
        await tester.pumpAndSettle();
        expect(selected(), 26);
        expect(focusCenter(), previous);
        expect(requests, 1);
        await press(down);
        expect(selected(), 34);
        expect(requests, 2);
        await press(down);
        expect(selected(), 42);
        // The last row only has one show. Clamp from column two to one.
        await press(down);
        expect(selected(), 49);
        expect(focusCenter(), Offset(first.dx, previous.dy));
        expect(requests, 2);
        await press(LogicalKeyboardKey.select);
        expect(opened, 49);
        Navigator.of(tester.element(find.text('详情'))).pop();
        await tester.pumpAndSettle();
        expect(selected(), 49);
        expect(focusCenter(), Offset(first.dx, previous.dy));
        await press(up);
        expect(selected(), 41);
        expect(focusCenter(), first);
        expect(shell.currentState!.returnToTabs(), isTrue);
        await tester.pumpAndSettle();
        await press(down);
        expect(focusCenter(), first);
        await press(LogicalKeyboardKey.select);
        expect(opened, 41);
      },
    );
  }
}
