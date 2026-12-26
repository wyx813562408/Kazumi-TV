import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/app_module.dart';
import 'package:kazumi/pages/download/download_controller.dart';
import 'package:kazumi/pages/settings/tv_settings_page.dart';
import 'package:kazumi/services/player/history_playback_service.dart';
import 'package:hive_ce/hive.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/modules/plugin/plugin_http_module.dart';
import 'package:kazumi/modules/search/plugin_search_module.dart';
import 'package:kazumi/navigation.dart';
import 'package:kazumi/pages/info/source_sheet.dart';
import 'package:kazumi/pages/info/tv_info_page.dart';
import 'package:kazumi/pages/my/my_controller.dart';
import 'package:kazumi/pages/onboarding/onboarding_page.dart';
import 'package:kazumi/pages/search/search_controller.dart';
import 'package:kazumi/pages/search/search_page.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/repositories/collect_repository.dart';
import 'package:kazumi/repositories/search_history_repository.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/services/network/image_acceleration.dart';
import 'package:kazumi/services/network/rules_mirror.dart';
import 'package:kazumi/services/player/playback_cache_policy.dart';
import 'package:kazumi/utils/tv.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _MyController extends Fake implements MyController {}

class _SearchController extends SearchPageController {
  _SearchController() : super(CollectRepository(), SearchHistoryRepository());

  final queries = <String>[];

  @override
  Future<void> searchBangumi(String input, {String type = 'add'}) async {
    if (type != 'init') return;
    queries.add(input);
    hasMoreSearchResults = false;
    bangumiList.clear();
    bangumiList.add(
      BangumiItem.fromJson({
        'id': queries.length,
        'name': '$input（动画）',
        'rating': <String, dynamic>{},
        'images': <String, String>{},
      }),
    );
  }
}

class _EmptySearchController extends SearchPageController {
  _EmptySearchController({required this.failed})
    : super(CollectRepository(), SearchHistoryRepository());

  final bool failed;
  final queries = <String>[];

  @override
  Future<void> searchBangumi(String input, {String type = 'add'}) async {
    queries.add(input);
    bangumiList.clear();
    hasMoreSearchResults = failed;
    isTimeOut = true;
    isLoading = false;
  }
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late PathProviderPlatform originalPaths;

  setUpAll(() async {
    originalPaths = PathProviderPlatform.instance;
    directory = await Directory.systemTemp.createTemp('kazumi-tv-');
    PathProviderPlatform.instance = _TestPaths(directory.path);
    Hive.init(directory.path);
    await GStorage.init();
  });

  tearDownAll(() async {
    await Hive.close();
    PathProviderPlatform.instance = originalPaths;
    await directory.delete(recursive: true);
  });

  test('only ordinary builds open downloads and register offline routes', () {
    final graph = bootstrapModule(appModule);
    bool has(String path) => graph.routes.match(Uri.parse(path)) != null;
    expect(has('/settings/plugin/'), isTrue);
    expect(has('/settings/plugin/shop'), isTrue);
    expect(has('/settings/history/'), isTrue);
    expect(has('/video/'), isTrue);
    expect(has('/settings/download/'), !isTv);
    expect(has('/settings/download-settings'), !isTv);
    expect(has('/settings/keyboard'), !isTv);
    expect(has('/settings/plugin/editor'), !isTv);
    expect(Hive.isBoxOpen('downloads'), !isTv);
    expect(inject<HistoryPlaybackService>(), isA<HistoryPlaybackService>());
    final my = inject<MyController>();
    my.attach();
    my.detach();
    if (isTv) {
      expect(() => inject<DownloadController>(), throwsA(anything));
    } else {
      expect(inject<DownloadController>(), isA<DownloadController>());
    }
  });

  testWidgets(
    'TV settings cross columns and restore the focused row after a choice',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(960, 540));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: TvSettingsPage()));
      await tester.pumpAndSettle();
      expect(find.text('下载设置'), findsNothing);
      void focused(String label) => expect(
        Focus.of(tester.element(find.text(label))).hasFocus,
        isTrue,
        reason: label,
      );
      focused('自动播放下一集');
      await _press(tester, LogicalKeyboardKey.arrowRight);
      focused('番剧信息');
      await _press(tester, LogicalKeyboardKey.arrowDown);
      focused('海报线路');
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.byType(SimpleDialog), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      focused('海报线路');
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      focused('记住播放进度');
    },
    skip: !isTv,
  );

  test('a fresh TV install uses TV network, update and memory defaults', () {
    expect(RulesMirror.current, RulesMirror.gitcode);
    expect(ImageAcceleration.current, ImageAcceleration.automatic);
    expect(GStorage.getSetting(SettingsKeys.autoUpdate), isFalse);
    final cache = PlaybackCachePolicy(
      isLocalPlayback: () => true,
      currentPlayer: () => null,
    );
    expect(cache.bufferSize, 32 * 1024 * 1024);
  }, skip: !isTv);

  testWidgets('TV remote can read the terms, cancel skipping and add a rule', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(960, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final plugins = PluginsController(
      catalogLoader: (_) async => [
        PluginHTTPItem(
          name: '测试规则',
          version: '1.0',
          useNativePlayer: true,
          author: 'test',
          lastUpdate: 0,
        ),
      ],
      pluginLoader: (_, name) async =>
          Plugin.fromJson({'name': name, 'version': '1.0'}),
      pluginJsonWriter: (_) async {},
    );
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: rootScaffoldMessengerKey,
        home: OnboardingPage(
          pluginsController: plugins,
          myController: _MyController(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final terms = tester.widget<CustomScrollView>(
      find.byType(CustomScrollView),
    );
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(terms.controller!.offset, greaterThan(0));
    await _press(tester, LogicalKeyboardKey.select);
    expect(find.text('访问加速'), findsWidgets);
    await _press(tester, LogicalKeyboardKey.select);
    expect(plugins.pluginList, isEmpty);
    await _press(tester, LogicalKeyboardKey.select);
    expect(find.text('暂不添加规则？'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.select);
    expect(find.text('暂不添加规则？'), findsNothing);
    expect(plugins.pluginList, isEmpty);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.select);
    expect(plugins.pluginList.single.name, '测试规则');
    expect(Focus.of(tester.element(find.text('开始使用'))).hasFocus, isTrue);
  }, skip: !isTv);

  for (final size in const [Size(960, 540), Size(1280, 720)]) {
    testWidgets('TV details remote navigation at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var playing = false;
      CollectType? choice;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: TvInfoPage(
            item: BangumiItem.fromJson({
              'id': 1,
              'name': 'Original title',
              'name_cn': '一部有着很长名字的番剧' * 4,
              'summary': '简介内容' * 80,
              'rating': {'score': 8.5},
              'images': <String, String>{},
            }),
            showRating: true,
            loading: false,
            collection: CollectType.none,
            onCollect: (type) => choice = type,
            onPlay: () => playing = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('8.5'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.select);
      expect(playing, isTrue);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.text('追番状态'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.select);
      expect(choice, CollectType.watching);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.text('剧情简介'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.text('剧情简介'), findsNothing);
      expect(Focus.of(tester.element(find.text('完整简介'))).hasFocus, isTrue);
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      expect(Focus.of(tester.element(find.text('开始观看'))).hasFocus, isTrue);
    });
  }

  testWidgets('TV sources keep each column and remember the last result', (
    tester,
  ) async {
    String? played;
    final sources = [
      for (final name in ['来源一', '来源二'])
        SourceSearchGroup(
          name: name,
          keyword: '测试',
          status: PluginSearchStatus.success,
          results: [
            SearchItem(name: '结果一', src: 'a'),
            SearchItem(name: '结果二', src: 'b'),
          ],
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: TvSourcePicker(
          keyword: '测试',
          groups: sources,
          firstResultSource: sources.first.name,
          onPlay: (name, result) => played = '$name${result.src}',
          onSourceSearch: (_) {},
          onRetry: (_) {},
          onVerify: (_) {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    bool focused(String text) =>
        Focus.of(tester.element(find.text(text))).hasFocus;
    expect(focused('来源一'), isTrue);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused('来源二'), isTrue);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused('结果一'), isTrue);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused('结果二'), isTrue);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused('来源二'), isTrue);
    await _press(tester, LogicalKeyboardKey.select);
    expect(focused('结果二'), isTrue);
    await _press(tester, LogicalKeyboardKey.select);
    expect(played, '来源二b');
  });

  testWidgets('TV search retries the original query with the remote', (
    tester,
  ) async {
    final controller = _EmptySearchController(failed: true);
    await tester.pumpWidget(
      MaterialApp(home: SearchPage(controller: controller, initialQuery: '测试')),
    );
    await tester.pumpAndSettle();
    expect(controller.queries, ['测试']);
    final retry = find.text('搜索失败，按确定重试');
    expect(retry, findsOneWidget);
    expect(find.text('没有找到番剧，换个关键词'), findsNothing);
    expect(Focus.of(tester.element(retry)).hasFocus, isTrue);
    await _press(tester, LogicalKeyboardKey.select);
    expect(controller.queries, ['测试', '测试']);
  }, skip: !isTv);

  testWidgets('TV search distinguishes no matches from a failed request', (
    tester,
  ) async {
    final controller = _EmptySearchController(failed: false);
    await tester.pumpWidget(
      MaterialApp(home: SearchPage(controller: controller, initialQuery: '测试')),
    );
    await tester.pumpAndSettle();
    expect(find.text('没有找到番剧，换个关键词'), findsOneWidget);
    expect(find.text('搜索失败，按确定重试'), findsNothing);
    await _press(tester, LogicalKeyboardKey.select);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(controller.queries, ['测试']);
  }, skip: !isTv);

  testWidgets('TV submits Chinese titles from the IME and search button', (
    tester,
  ) async {
    final controller = _SearchController();
    await tester.pumpWidget(
      MaterialApp(home: SearchPage(controller: controller)),
    );
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowUp);
    tester.testTextInput.enterText('  葬送的芙莉莲  ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(controller.queries, ['葬送的芙莉莲']);
    expect(find.text('葬送的芙莉莲（动画）'), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.arrowUp);
    tester.testTextInput.enterText('孤独摇滚');
    await tester.pump();
    Focus.of(tester.element(find.text('搜索'))).requestFocus();
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.select);
    expect(controller.queries, ['葬送的芙莉莲', '孤独摇滚']);
    expect(find.text('葬送的芙莉莲（动画）'), findsNothing);
    expect(find.text('孤独摇滚（动画）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, skip: !isTv);

  testWidgets('TV search moves focus from the keyboard to the first result', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SearchPage(controller: _SearchController())),
    );
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(Focus.of(tester.element(find.text('本季新番'))).hasFocus, isTrue);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('测试');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('测试（动画）'))).hasFocus, isTrue);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(tester.testTextInput.isVisible, isTrue);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(Focus.of(tester.element(find.text('测试（动画）'))).hasFocus, isTrue);
  }, skip: !isTv);
}
