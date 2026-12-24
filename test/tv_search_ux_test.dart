import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/pages/search/search_controller.dart';
import 'package:kazumi/pages/search/search_page.dart';
import 'package:kazumi/repositories/collect_repository.dart';
import 'package:kazumi/repositories/search_history_repository.dart';
import 'package:kazumi/utils/tv.dart';

class _Collect extends Fake implements ICollectRepository {}

class _History extends Fake implements ISearchHistoryRepository {}

class _RemoteSearchController extends SearchPageController {
  _RemoteSearchController() : super(_Collect(), _History());

  final List<String> queries = [];

  @override
  void loadSearchHistories() {}

  @override
  Future<void> searchBangumi(String input, {String type = 'add'}) async {
    queries.add(input);
    hasMoreSearchResults = true;
    isTimeOut = true;
  }
}

void main() {
  testWidgets(
    'TV shortcuts retry the canonical filter and restore focus on back',
    (tester) async {
      final controller = _RemoteSearchController();
      await tester.binding.setSurfaceSize(const Size(960, 540));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(home: SearchPage(controller: controller)),
      );
      await tester.pumpAndSettle();

      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      expect(tester.testTextInput.isVisible, isFalse);
      expect(Focus.of(tester.element(find.text('本季新番'))).hasFocus, isTrue);
      await key(LogicalKeyboardKey.arrowRight);
      await key(LogicalKeyboardKey.select);
      expect(controller.queries, ['score:8..']);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '8 分以上',
      );
      await key(LogicalKeyboardKey.select);
      expect(controller.queries, ['score:8..', 'score:8..']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('8 分以上'))).hasFocus, isTrue);
      expect(find.text('热门题材'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.takeException(), isNull);
    },
    skip: !isTv,
  );
}
