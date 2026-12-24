import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/pages/info/tv_info_page.dart';

void main() {
  testWidgets('TV details default to resume, with sources one arrow away', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(960, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var resumed = 0;
    var sources = 0;
    final item = BangumiItem.fromJson({
      'id': 7,
      'name': 'Original title',
      'name_cn': '这是一部标题很长的番剧' * 4,
      'summary': '剧情简介' * 120,
      'rating': {'score': 8.8},
      'images': <String, String>{},
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(960, 540),
            textScaler: TextScaler.linear(1.6),
            disableAnimations: true,
          ),
          child: TvInfoPage(
            item: item,
            loading: false,
            showRating: false,
            collection: CollectType.watching,
            onCollect: (_) {},
            onPlay: () => sources++,
            resume: (episode: 7, play: () => resumed++),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('8.8'), findsNothing);
    expect(find.text('续播 第 7 话'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(resumed, 1);
    expect(sources, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('换源'))).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(resumed, 1);
    expect(sources, 1);
    expect(tester.takeException(), isNull);
  });
}
