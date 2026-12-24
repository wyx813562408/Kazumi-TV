import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/plugin/plugin_http_module.dart';
import 'package:kazumi/pages/plugin_editor/tv_rules_page.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/utils/tv.dart';

class _Rules extends PluginsController {
  _Rules()
    : super(
        catalogLoader: (_) async => [
          for (final name in ['来源甲', '来源乙'])
            PluginHTTPItem(
              name: name,
              version: '2.0',
              author: 'test',
              useNativePlayer: true,
              lastUpdate: name == '来源甲' ? 2 : 1,
            ),
        ],
        pluginLoader: (_, name) async =>
            Plugin.fromJson({'name': name, 'version': '2.0'}),
        pluginJsonWriter: (_) async {},
      );

  @override
  String get ruleRepository => '';
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('TV remote installs and updates directly from the catalog', (
    tester,
  ) async {
    final rules = _Rules();
    rules.pluginList.add(Plugin.fromJson({'name': '来源乙', 'version': '1.0'}));
    await tester.pumpWidget(MaterialApp(home: TvRulesPage(controller: rules)));
    await tester.pumpAndSettle();
    expect(find.text('安装'), findsOneWidget);
    expect(find.text('更新'), findsOneWidget);
    expect(find.text('新建规则'), findsNothing);
    expect(find.text('批量选择'), findsNothing);
    await _press(tester, LogicalKeyboardKey.select);
    expect(rules.pluginList.map((e) => e.name), contains('来源甲'));
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.select);
    expect(rules.pluginList.first.version, '2.0');
    expect(find.text('已安装 2'), findsOneWidget);
  });

  testWidgets(
    'TV can keep or remove an installed local rule after confirmation',
    (tester) async {
      final rules = _Rules();
      rules.pluginList.add(Plugin.fromJson({'name': '本地来源', 'version': '1.0'}));
      await tester.pumpWidget(
        MaterialApp(home: TvRulesPage(controller: rules)),
      );
      await tester.pumpAndSettle();
      Focus.of(tester.element(find.text('已安装 1'))).requestFocus();
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.text('本地来源'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.text('删除这条规则？'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.select);
      expect(rules.pluginList, hasLength(1));
      await _press(tester, LogicalKeyboardKey.select);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      await _press(tester, LogicalKeyboardKey.select);
      expect(rules.pluginList, isEmpty);
      expect(find.text('还没有安装规则'), findsOneWidget);
    },
    skip: !isTv,
  );
}
