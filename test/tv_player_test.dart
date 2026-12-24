import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/download/download_module.dart';
import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/pages/player/controller/player_aspect_ratio.dart';
import 'package:kazumi/pages/player/player_keyboard_shortcuts.dart';
import 'package:kazumi/pages/player/tv_player_menu.dart';
import 'package:kazumi/pages/video/episode_selection_panel.dart';
import 'package:kazumi/pages/video/video_side_panel.dart';
import 'package:kazumi/utils/tv.dart';

void main() {
  late FocusNode player;
  late List<String> commands;

  setUp(() {
    player = FocusNode();
    commands = [];
  });
  tearDown(() => player.dispose());

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, [
    int count = 1,
  ]) async {
    for (var i = 0; i < count; i++) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
  }

  Future<void> mountPlayer(
    WidgetTester tester, {
    bool tv = true,
    Widget? child,
    Widget? panel,
    Map<String, PlayerShortcutAction> actions = const {},
    bool Function()? blocked,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              Focus(
                focusNode: player,
                autofocus: true,
                child: Column(
                  children: [
                    PlayerKeyboardShortcuts(
                      focusScopeNode: player,
                      tvMode: tv,
                      isBlocked: blocked,
                      shortcuts: const {
                        'playorpause': [' '],
                        'volumeup': ['Arrow Up'],
                        'volumedown': ['Arrow Down'],
                      },
                      actions: {
                        for (final command in [
                          'playorpause',
                          'play',
                          'pause',
                          'rewind',
                          'forward',
                          'controls',
                          'episodes',
                          'volumeup',
                          'volumedown',
                        ])
                          command: () => commands.add(command),
                        ...actions,
                      },
                    ),
                    ?child,
                  ],
                ),
              ),
              if (panel != null) Positioned.fill(child: panel),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(player.hasPrimaryFocus, isTrue);
  }

  testWidgets(
    'TV remote dispatches once per press and leaves volume to the TV',
    (tester) async {
      await mountPlayer(tester);
      for (final key in [
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.mediaPlayPause,
        LogicalKeyboardKey.mediaPlay,
        LogicalKeyboardKey.mediaPause,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
      ]) {
        await tester.sendKeyDownEvent(key);
        await tester.sendKeyRepeatEvent(key);
        await tester.sendKeyUpEvent(key);
      }
      expect(commands, [
        'playorpause',
        'playorpause',
        'playorpause',
        'play',
        'pause',
        'rewind',
        'forward',
        'controls',
        'episodes',
      ]);
    },
  );

  testWidgets('mobile and desktop keep their configured shortcuts', (
    tester,
  ) async {
    await mountPlayer(tester, tv: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(commands, ['volumeup', 'volumedown', 'playorpause']);
  });

  testWidgets('menu, input and focused controls keep their own keys', (
    tester,
  ) async {
    final field = FocusNode();
    final button = FocusNode();
    addTearDown(field.dispose);
    addTearDown(button.dispose);
    var blocked = true;
    await mountPlayer(
      tester,
      blocked: () => blocked,
      child: Column(
        children: [
          TextField(focusNode: field),
          TextButton(
            focusNode: button,
            onPressed: () => commands.add('button'),
            child: const Text('Button'),
          ),
        ],
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    blocked = false;
    field.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    button.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(commands, ['button']);
  });

  for (final size in [const Size(960, 540), const Size(1280, 720)]) {
    testWidgets('TV controls fit $size and the menu owns remote input', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await mountPlayer(
        tester,
        panel: TvPlayerOverlay(
          title: '很长的节目名称' * 20,
          playing: true,
          position: const Duration(minutes: 8),
          duration: const Duration(minutes: 24),
          buffered: const Duration(minutes: 10),
          seekSeconds: 10,
        ),
      );
      expect(find.text('08:00  /  24:00'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('08:00  /  24:00')).dy,
        greaterThan(size.height * .65),
      );
      expect(tester.takeException(), isNull);

      double speed = 1.0;
      var aspect = PlayerAspectRatio.automatic;
      Future<String?> openMenu() => showDialog<String>(
        context: player.context!,
        builder: (_) => TvPlayerMenu(
          playing: true,
          danmakuOn: true,
          speed: speed,
          aspectRatio: aspect,
          onSpeed: (value) => speed = value,
          onAspectRatio: (value) => aspect = value,
        ),
      );
      final result = openMenu();
      await tester.pumpAndSettle();
      expect(find.text('倍速 1.0×'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.byType(TvPlayerMenu), findsNothing);
      expect(await result, 'episodes');
      expect(player.hasPrimaryFocus, isTrue);
      final dismissed = openMenu();
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.arrowRight, 4);
      await press(tester, LogicalKeyboardKey.select);
      expect(find.text('播放速度'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.arrowRight);
      await press(tester, LogicalKeyboardKey.select);
      expect(speed, 1.25);
      await press(tester, LogicalKeyboardKey.arrowRight);
      await press(tester, LogicalKeyboardKey.select);
      expect(find.text('画面比例'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(aspect, PlayerAspectRatio.automatic);
      await press(tester, LogicalKeyboardKey.select);
      await press(tester, LogicalKeyboardKey.arrowRight);
      await press(tester, LogicalKeyboardKey.select);
      expect(aspect, PlayerAspectRatio.crop);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(await dismissed, isNull);
      expect(commands, isEmpty);
      expect(player.hasPrimaryFocus, isTrue);
    });
  }

  if (isTv) {
    testWidgets(
      'episode focus survives page boundaries, empty roads and back',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(960, 540));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final panel = GlobalKey<VideoSidePanelState>();
        (int, int)? selected;
        await mountPlayer(
          tester,
          actions: {'episodes': () => panel.currentState!.toggle()},
          panel: VideoSidePanel(
            key: panel,
            fullscreen: false,
            onClosed: player.requestFocus,
            child: EpisodeSelectionPanel(
              title: '测试线路和分页',
              roads: [
                for (final count in [25, 0, 2])
                  Road(
                    name: '共$count集',
                    data: List.generate(count, (i) => '$i'),
                    identifier: [],
                  ),
              ],
              selectedRoad: 0,
              selectedEpisode: 24,
              onEpisodeSelected: (episode, road) {
                selected = (episode, road);
                panel.currentState!.close();
              },
            ),
          ),
        );
        bool focused(String label) =>
            Focus.of(tester.element(find.text(label))).hasPrimaryFocus;
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(focused('第24集'), isTrue);
        await press(tester, LogicalKeyboardKey.arrowRight);
        expect(focused('第25集'), isTrue);
        await press(tester, LogicalKeyboardKey.arrowLeft);
        expect(focused('第24集'), isTrue);
        await press(tester, LogicalKeyboardKey.arrowUp, 3);
        await press(tester, LogicalKeyboardKey.arrowRight);
        expect(find.text('第25集'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.arrowUp);
        await press(tester, LogicalKeyboardKey.arrowRight);
        expect(find.text('这条线路暂无剧集'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.arrowRight);
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(focused('第2集'), isTrue);
        await press(tester, LogicalKeyboardKey.select);
        expect(selected, (2, 2));
        expect(player.hasPrimaryFocus, isTrue);
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(focused('第24集'), isTrue);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(player.hasPrimaryFocus, isTrue);
        expect(commands, isEmpty);
      },
    );

    testWidgets(
      'the current episode is focused and the next episode is selectable',
      (tester) async {
        final panel = GlobalKey<VideoSidePanelState>();
        int? selected;
        await mountPlayer(
          tester,
          actions: {'episodes': () => panel.currentState!.toggle()},
          panel: VideoSidePanel(
            key: panel,
            fullscreen: false,
            disableAnimations: true,
            onClosed: player.requestFocus,
            child: EpisodeSelectionPanel(
              title: '测试剧集',
              roads: [
                Road(
                  name: '线路 1',
                  data: List.generate(12, (index) => 'episode/$index'),
                  identifier: List.generate(12, (index) => '第${index + 1}集'),
                ),
              ],
              selectedRoad: 0,
              selectedEpisode: 1,
              onEpisodeSelected: (episode, road) {
                selected = episode;
                panel.currentState!.close();
              },
              // Even stale download state must not add actions to TV.
              downloads: {
                'episode/0': DownloadEpisode(
                  1,
                  '第1集',
                  0,
                  DownloadStatus.completed,
                  1,
                  1,
                  1,
                  '',
                  '',
                  '',
                  null,
                  '',
                  0,
                  'episode/0',
                ),
              },
              onDownload: (_) => fail('Offline downloads are disabled on TV'),
            ),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(find.byTooltip('缓存剧集'), findsNothing);
        expect(find.byIcon(Icons.download_done_rounded), findsNothing);
        expect(
          Focus.of(tester.element(find.text('第1集'))).hasPrimaryFocus,
          isTrue,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(selected, 2);
        expect(player.hasPrimaryFocus, isTrue);
      },
    );
  }

  testWidgets('episode panel owns directions and back before fullscreen', (
    tester,
  ) async {
    final panel = GlobalKey<VideoSidePanelState>();
    final first = FocusNode();
    final second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await mountPlayer(
      tester,
      actions: {'episodes': () => panel.currentState!.toggle()},
      panel: VideoSidePanel(
        key: panel,
        fullscreen: true,
        tvMode: true,
        onClosed: player.requestFocus,
        child: Column(
          children: [
            TextButton(
              focusNode: first,
              onPressed: () {},
              child: const Text('First'),
            ),
            TextButton(
              focusNode: second,
              onPressed: () => panel.currentState!.close(),
              child: const Text('Second'),
            ),
          ],
        ),
      ),
    );
    var fullscreen = true;
    ModalRoute.of(player.context!)!.addLocalHistoryEntry(
      LocalHistoryEntry(onRemove: () => fullscreen = false),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(first.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(second.hasPrimaryFocus, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('First'), findsNothing);
    expect(fullscreen, isTrue);
    expect(player.hasPrimaryFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(player.hasPrimaryFocus, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(fullscreen, isFalse);
    expect(commands, isEmpty);
  });
}
