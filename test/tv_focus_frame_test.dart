import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/bean/tv/tv_focus_frame.dart';
import 'package:kazumi/bean/tv/tv_shelf.dart';
import 'package:kazumi/bean/tv/tv_spotlight.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/pages/menu/tv_shell.dart';

import 'tv_focus_matcher.dart';

void main() {
  testWidgets(
    'Week: reverse through four rows after restoring the poster from the tabs',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final shell = GlobalKey<TvShellState>();
      var tab = 1;
      var day = 0;
      final items = List.generate(
        114,
        (i) => BangumiItem.fromJson({
          'id': i + 1,
          'name': '番剧 ${i + 1}',
          'rating': <String, dynamic>{'score': 7.8},
          'images': <String, String>{},
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => TvFocusFrame(child: child!),
          home: StatefulBuilder(
            builder: (_, change) => TvShell(
              key: shell,
              selectedIndex: tab,
              onSelect: (index) => change(() => tab = index),
              onOpen: (_) {},
              child: TvShelf(
                items: day == 0 ? items : items.take(12).toList(),
                section: day,
                onOpen: (_) {},
                empty: const SizedBox(),
                filters: [
                  for (var i = 0; i < 8; i++)
                    TvFilter(
                      label: i == 0 ? '全周' : '星期$i',
                      selected: day == i,
                      onPressed: () => change(() => day = i),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.idle();
        await tester.pump(const Duration(milliseconds: 16));
        final primary = FocusManager.instance.primaryFocus!;
        expect(
          (outline(tester).center - primary.rect.center).distance,
          lessThan(.01),
          reason: 'after $key',
        );
        expect(tester.takeException(), isNull);
      }

      int current() =>
          tester.widget<TvSpotlight>(find.byType(TvSpotlight)).item.id;
      await press(LogicalKeyboardKey.arrowDown);
      await press(LogicalKeyboardKey.arrowDown);
      for (var i = 0; i < 3; i++) {
        await press(LogicalKeyboardKey.arrowRight);
      }
      expect(current(), 4);
      for (var i = 0; i < 4; i++) {
        await press(LogicalKeyboardKey.arrowDown);
      }
      expect(current(), 36);
      expect(shell.currentState!.returnToTabs(), isTrue);
      await tester.pumpAndSettle();
      await press(LogicalKeyboardKey.arrowDown);
      expect(current(), 36);
      for (final next in [28, 20, 12, 4]) {
        await press(LogicalKeyboardKey.arrowUp);
        expect(current(), next);
      }
      await press(LogicalKeyboardKey.arrowUp);
      expect(Focus.of(tester.element(find.text('全周'))).hasFocus, isTrue);
      await press(LogicalKeyboardKey.arrowRight);
      expect(day, 1);
      expect(tab, 1);
      expect(Focus.of(tester.element(find.text('星期1'))).hasFocus, isTrue);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'The input outline includes its decoration and follows the clear button',
    (tester) async {
      final clear = FocusNode();
      addTearDown(clear.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => TvFocusFrame(child: child!),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 520,
                child: TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      focusNode: clear,
                      onPressed: () {},
                      icon: const Icon(Icons.clear),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final field = tester.getRect(find.byType(InputDecorator));
      expect(outline(tester), field.inflate(3));
      clear.requestFocus();
      await tester.idle();
      await tester.pump();
      expect(outline(tester).center, clear.rect.center);
      expect(outline(tester).width, lessThan(field.width / 2));
    },
  );

  testWidgets('Scroll repaints the outline without running an idle ticker', (
    tester,
  ) async {
    final node = FocusNode();
    final scroll = ScrollController();
    addTearDown(node.dispose);
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TvFocusFrame(child: child!),
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: [
              const SizedBox(height: 250),
              RepaintBoundary(
                child: TextButton(
                  focusNode: node,
                  autofocus: true,
                  onPressed: () {},
                  child: const Text('选集'),
                ),
              ),
              const SizedBox(height: 800),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    scroll.animateTo(
      150,
      duration: const Duration(milliseconds: 140),
      curve: Curves.linear,
    );
    await tester.pump();
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(outline(tester).center.dy, closeTo(node.rect.center.dy, .01));
    }
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final size in [const Size(960, 540), const Size(1280, 720)]) {
    testWidgets(
      'First frame follows remote moves including row changes at $size',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final entries = List.generate(
          56,
          (i) => BangumiItem.fromJson({
            'id': i + 1,
            'name': '番剧 ${i + 1}',
            'rating': <String, dynamic>{'score': 7.8},
            'images': <String, String>{},
          }),
        );
        int? opened;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => TvFocusFrame(child: child!),
            home: TvShell(
              selectedIndex: 0,
              onSelect: (_) {},
              onOpen: (_) {},
              child: TvShelf(
                section: 'popular',
                items: entries,
                empty: const SizedBox(),
                onOpen: (item) => opened = item.id,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        void check(int index) {
          final item = tester
              .widget<TvSpotlight>(find.byType(TvSpotlight))
              .item;
          expect(item.id, index);
          final focused = FocusManager.instance.primaryFocus!;
          final target = focused.context!.findRenderObject()! as RenderBox;
          final rect = MatrixUtils.transformRect(
            target.getTransformTo(null),
            Offset.zero & target.size,
          );
          expect(
            outline(tester).center.dx,
            closeTo(rect.center.dx, .01),
            reason: 'X at $index',
          );
          expect(
            outline(tester).center.dy,
            closeTo(rect.center.dy, .01),
            reason: 'Y at $index',
          );
          expect(outline(tester).width, closeTo(rect.width + 6, .01));
          expect(outline(tester).bottom, lessThan(size.height));
          expect(outline(tester).top, greaterThan(size.height * .33));
          expect(tester.takeException(), isNull);
        }

        Future<void> move(LogicalKeyboardKey key, int expected) async {
          await tester.sendKeyEvent(key);
          await tester.idle();
          for (var f = 0; f < 3; f++) {
            await tester.pump(const Duration(milliseconds: 16));
            check(expected);
          }
        }

        await move(LogicalKeyboardKey.arrowDown, 1);
        await move(LogicalKeyboardKey.arrowRight, 2);
        await move(LogicalKeyboardKey.arrowDown, 10);
        final secondRow = outline(tester).center;
        await move(LogicalKeyboardKey.arrowDown, 18);
        expect(outline(tester).center, secondRow);
        await move(LogicalKeyboardKey.arrowDown, 26);
        await move(LogicalKeyboardKey.arrowUp, 18);
        await move(LogicalKeyboardKey.arrowUp, 10);
        await move(LogicalKeyboardKey.pageDown, 26);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
        for (var id = 27; id <= 31; id++) {
          if (id > 27) {
            await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
          }
          await tester.idle();
          await tester.pump(const Duration(milliseconds: 16));
          check(id);
        }
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
        await move(LogicalKeyboardKey.arrowLeft, 30);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        expect(opened, 30);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );
  }
}
