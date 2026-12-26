import 'dart:async';

import 'package:canvas_danmaku/models/danmaku_content_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mobx/mobx.dart' as mobx;
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

import 'package:kazumi/bean/appbar/drag_to_move_bar.dart' as dtb;
import 'package:kazumi/bean/dialog/adaptive_bottom_sheet.dart';
import 'package:kazumi/bean/widget/embedded_native_control_area.dart';
import 'package:kazumi/bean/widget/loading_indicator.dart';
import 'package:kazumi/bean/widget/media_error_widget.dart';
import 'package:kazumi/modules/download/download_module.dart';
import 'package:kazumi/navigation.dart';
import 'package:kazumi/pages/download/download_controller.dart';
import 'package:kazumi/pages/download/download_episode_sheet.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/player/episode_comments_sheet.dart';
import 'package:kazumi/pages/player/player_controller.dart';
import 'package:kazumi/pages/player/player_item.dart';
import 'package:kazumi/pages/player/player_keyboard_shortcuts.dart';
import 'package:kazumi/pages/player/tv_playback_style.dart';
import 'package:kazumi/pages/video/episode_selection_panel.dart';
import 'package:kazumi/pages/video/player_content_tabs.dart';
import 'package:kazumi/pages/video/tv_playback_status.dart';
import 'package:kazumi/pages/video/video_controller.dart';
import 'package:kazumi/pages/video/video_playback_args.dart';
import 'package:kazumi/pages/video/video_page_layout.dart';
import 'package:kazumi/pages/video/video_side_panel.dart';
import 'package:kazumi/pages/video/video_system_bars.dart';
import 'package:kazumi/services/player/pip_utils.dart';
import 'package:kazumi/services/player/timed_shutdown_service.dart';
import 'package:kazumi/services/player/tv_source_fallback.dart';
import 'package:kazumi/services/logging/logger.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/utils/device.dart';
import 'package:kazumi/utils/episode_url.dart';
import 'package:kazumi/utils/tv.dart';

class VideoPage extends StatefulWidget {
  const VideoPage({
    super.key,
    required this.args,
    required this.playerController,
    required this.videoPageController,
    required this.historyController,
    required this.downloadController,
  });

  final VideoPlaybackArgs args;
  final PlayerController playerController;
  final VideoPageController videoPageController;
  final HistoryController historyController;
  final DownloadController? downloadController;

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage>
    with SingleTickerProviderStateMixin, WindowListener {
  PlayerController get playerController => widget.playerController;
  VideoPageController get videoPageController => widget.videoPageController;
  bool _didInitializePlayback = false;
  bool _isExiting = false;
  HistoryController get historyController => widget.historyController;
  late bool playResume;
  int _tvStartOffset = 0;
  TvSourceFallback? _tvFallback;
  Timer? _tvMonitor;
  bool _tvSwitching = false;
  bool _tvExhausted = false;
  bool _tvPanelOpen = false;
  int _tvAttempt = 0;
  bool showDebugLog = false;
  List<String> webviewLogLines = [];
  StreamSubscription<String>? _logSubscription;
  final FocusNode keyboardFocus =
      FocusNode(debugLabel: 'Video player shortcut scope');

  final _episodePanelKey = GlobalKey<EpisodeSelectionPanelState>();
  final _sidePanelKey = GlobalKey<VideoSidePanelState>();
  late TabController tabController;

  late final bool disableAnimations;

  StreamSubscription<SyncPlayChatMessage>? _syncChatSubscription;
  late final mobx.ReactionDisposer _pipModeListener;
  LocalHistoryEntry? _desktopPipEntry;
  late ModalRoute<Object?> _route;

  static const Duration _offlinePlayerInitDelay = Duration(milliseconds: 400);

  @override
  void initState() {
    super.initState();
    videoPageController.applyPlaybackArgs(widget.args);
    windowManager.addListener(this);

    tabController = TabController(length: 2, vsync: this);

    playResume = GStorage.getSetting(SettingsKeys.playResume);
    disableAnimations =
        GStorage.getSetting(SettingsKeys.playerDisableAnimations);
    _pipModeListener = mobx.reaction<bool>(
      (_) => videoPageController.isPip,
      _syncDesktopPipHistory,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitializePlayback) {
      return;
    }
    _didInitializePlayback = true;
    _route = ModalRoute.of(context)!;
    closeOnExternalNavigation(_route);
    videoPageController.fullscreen.attach(_route);
    if (isDesktop()) {
      unawaited(videoPageController.fullscreen
          .initializeDesktop(windowManager.isFullScreen));
    }
    _initializePlayback();
  }

  void _initializePlayback() {
    if (videoPageController.isOfflineMode) {
      _initOfflineMode();
    } else {
      _initOnlineMode();
    }

    _syncChatSubscription =
        playerController.syncplay.chatStream.listen((event) {
      final localUsername =
          playerController.syncplay.syncplayController?.username ?? '';
      final String displayText = '${event.username}：${event.message}';

      if (playerController.danmaku.danmakuOn &&
          event.username != localUsername &&
          event.fromRemote) {
        playerController.danmaku.canvasController.addDanmaku(
          DanmakuContentItem(
            displayText,
            color: Colors.orange,
            isColorful: true,
            type: DanmakuItemType.bottom,
            extra: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }
    });
  }

  void _initOfflineMode() {
    final identity = videoPageController.currentHistoryIdentity;
    videoPageController.historyOffset = identity == null
        ? 0
        : videoPageController.getHistoryOffsetFor(identity);
    _revealCurrentEpisode();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(_offlinePlayerInitDelay);
      if (!mounted) {
        return;
      }

      await changeEpisode(
        videoPageController.selectedEpisode.episode,
        currentRoad: videoPageController.selectedEpisode.road,
        offset: videoPageController.historyOffset,
      );
    });
  }

  void _initOnlineMode() {
    videoPageController.historyOffset = 0;

    var progress = historyController.lastWatching(
        videoPageController.bangumiItem,
        videoPageController.currentPlugin.name);
    if (progress != null) {
      if (videoPageController.roadList.length > progress.road) {
        if (videoPageController.roadList[progress.road].data.length >=
            progress.episode) {
          videoPageController.resetEpisodeState(
            episode: progress.episode,
            road: progress.road,
          );
          if (playResume) {
            videoPageController.historyOffset = progress.progress.inSeconds;
          }
        }
      }
    }
    _revealCurrentEpisode();

    if (!isTv) {
      _logSubscription = videoPageController.logStream.listen((log) {
        if (mounted) {
          setState(() {
            webviewLogLines.add(log);
            if (webviewLogLines.length > 100) {
              webviewLogLines.removeAt(0);
            }
          });
        }
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      changeEpisode(videoPageController.selectedEpisode.episode,
          currentRoad: videoPageController.selectedEpisode.road,
          offset: videoPageController.historyOffset);
    });
  }

  @override
  void dispose() {
    _stopTvFallback();
    clearExternalNavigationMark(_route);
    try {
      windowManager.removeListener(this);
    } catch (_) {}
    try {
      _syncChatSubscription?.cancel();
    } catch (_) {}
    try {
      _logSubscription?.cancel();
    } catch (_) {}
    _pipModeListener();
    _desktopPipEntry?.remove();
    _desktopPipEntry = null;
    if (!isTv && !isDesktop()) {
      try {
        ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      } catch (_) {}
    }
    unawaited(videoPageController.fullscreen.close());
    keyboardFocus.dispose();
    tabController.dispose();
    TimedShutdownService().cancel();
    super.dispose();
  }

  @override
  void onWindowEnterFullScreen() {
    videoPageController.fullscreen.onDesktopFullscreenChanged(true);
  }

  @override
  void onWindowLeaveFullScreen() {
    videoPageController.fullscreen.onDesktopFullscreenChanged(false);
  }

  void _toggleDebugConsole() {
    setState(() {
      showDebugLog = !showDebugLog;
    });
  }

  Future<void> changeEpisode(int episode,
      {int currentRoad = 0, int offset = 0}) async {
    if (!mounted || _isExiting) {
      return;
    }
    if (isTv && widget.args is OnlineVideoPlaybackArgs) {
      _stopTvFallback();
      _tvStartOffset = offset;
      _tvAttempt = 0;
      _tvSwitching = _tvExhausted = false;
      final args = widget.args as OnlineVideoPlaybackArgs;
      final c = videoPageController;
      _tvFallback = TvSourceFallback(
        current: TvSourceOption(c.currentPlugin, c.title, c.src),
        roads: c.roadList,
        road: currentRoad,
        episode: episode,
        alternatives: args.tvAlternatives ?? (_) async => [],
        confirmHistoryTitle: args.fromHistory,
      );
    }
    final queue = _tvFallback;
    setState(() {
      webviewLogLines.clear();
      showDebugLog = false;
    });
    await videoPageController.changeEpisode(episode,
        currentRoad: currentRoad,
        offset: offset,
        playerController: playerController);
    if (queue != null) _checkTvAttempt(queue);
  }

  void _stopTvFallback() {
    _tvMonitor?.cancel();
    _tvFallback?.cancel();
    _tvFallback = null;
  }

  bool _current(TvSourceFallback queue) =>
      mounted && !_isExiting && identical(queue, _tvFallback);

  void _checkTvAttempt(TvSourceFallback queue) {
    if (!_current(queue)) return;
    final playback = playerController.playback;
    if (videoPageController.errorMessage != null ||
        playback.mediaPlayer == null || playback.tvOpenFailed) {
      unawaited(_nextTvSource(queue));
      return;
    }
    final player = playback.mediaPlayer;
    final watch = TvStallWatch();
    _tvMonitor?.cancel();
    _tvMonitor = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_current(queue) || !identical(player, playback.mediaPlayer)) {
        timer.cancel();
        return;
      }
      final foreground = WidgetsBinding.instance.lifecycleState ==
          AppLifecycleState.resumed;
      final stalled = watch.tick(
        position: playback.playerPosition,
        buffer: playback.playerBuffer,
        waiting: foreground && !_tvPanelOpen && playback.playerPlaying &&
            playback.playerBuffering && !playback.playerCompleted &&
            !playerController.seeking.hasActiveInteractiveSeek,
      );
      if (!foreground || _tvPanelOpen || playback.playerCompleted) return;
      if (stalled || playback.tvOpenFailed) {
        timer.cancel();
        final position = playback.playerPosition.inSeconds;
        if (position > 0) _tvStartOffset = position;
        unawaited(_nextTvSource(queue));
      }
    });
  }

  Future<void> _nextTvSource(TvSourceFallback queue) async {
    if (!_current(queue) || _tvSwitching) return;
    setState(() => _tvSwitching = true);
    final next = await queue.next();
    if (!_current(queue)) return;
    // Keep the user's current list and focus stable during manual selection.
    while (_tvPanelOpen ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!_current(queue)) return;
    }
    setState(() {
      _tvSwitching = false;
      _tvExhausted = next == null;
      if (next != null) _tvAttempt++;
    });
    if (next == null) {
      _stopTvFallback();
      await playerController.stop();
      return;
    }
    KazumiLogger().i('TV fallback: attempt $_tvAttempt, '
        'source=${next.source.plugin.name}, road=${next.road + 1}, '
        'episode=${next.episode}, offset=$_tvStartOffset');
    await videoPageController.changeEpisode(next.episode,
        currentRoad: next.road,
        offset: _tvStartOffset,
        fallback: next,
        playerController: playerController);
    _checkTvAttempt(queue);
  }

  void _revealCurrentEpisode() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _episodePanelKey.currentState?.revealCurrentEpisode();
    });
  }

  void _toggleSidePanel() => _sidePanelKey.currentState?.toggle();

  void _closeSidePanel() => _sidePanelKey.currentState?.close();

  // Only desktop PiP participates in local navigation.
  void _syncDesktopPipHistory(bool isPip) {
    if (!isDesktop()) return;
    if (isPip && _desktopPipEntry == null) {
      _desktopPipEntry = LocalHistoryEntry(
        impliesAppBarDismissal: false,
        onRemove: () {
          _desktopPipEntry = null;
          if (videoPageController.isPip) {
            videoPageController.isPip = false;
            unawaited(PipUtils.exitDesktopPIPWindow());
          }
        },
      );
      ModalRoute.of(context)!.addLocalHistoryEntry(_desktopPipEntry!);
    } else if (!isPip) {
      _desktopPipEntry?.remove();
      _desktopPipEntry = null;
    }
  }

  void _onBackPressed() {
    unawaited(Navigator.of(context).maybePop());
  }

  void pauseForTimedShutdown() {
    if (playerController.playback.playing) {
      playerController.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          _stopTvFallback();
          setState(() => _isExiting = true);
          playerController.beginShutdown();
        }
      },
      child: Observer(builder: (context) {
        final bool isPip = videoPageController.isPip;
        return VideoSystemBars(
          fullscreen: videoPageController.isFullscreen,
          isPip: isPip,
          child: Scaffold(
            body: VideoPageLayout(
              fullscreen: videoPageController.isFullscreen,
              isPip: isPip,
              playerBuilder: (context, layout) => ColoredBox(
                color: Colors.black,
                child: Focus(
                  focusNode: keyboardFocus,
                  autofocus: true,
                  // Cleanup resets loading while the route is still visible.
                  child: _isExiting
                      ? const SizedBox.expand()
                      : Observer(builder: (_) => _buildPlayerBody(layout)),
                ),
              ),
              tabs: _buildTabBody(),
              sidePanel: VideoSidePanel(
                key: _sidePanelKey,
                fullscreen: videoPageController.isFullscreen,
                disableAnimations: disableAnimations,
                onOpened: () {
                  _tvPanelOpen = true;
                  _revealCurrentEpisode();
                },
                onClosed: () {
                  _tvPanelOpen = false;
                  keyboardFocus.requestFocus();
                },
                child: _buildTabBody(onClose: _closeSidePanel),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPlayerBody(VideoPlayerLayout layout) {
    final bool playerLoading = playerController.playback.loading;
    if (isTv) {
      final status = _tvStatus;
      if (status != TvPlaybackStatus.playing) {
        return _tvPlaybackStatus(status);
      }
    }
    return Stack(
      children: [
        if (!isTv) Positioned.fill(
          child: Stack(
            children: [
              if (videoPageController.loading ||
                  playerLoading ||
                  videoPageController.errorMessage != null)
                Container(
                  color: Colors.black,
                  child: Observer(builder: (context) {
                    final errorMessage = videoPageController.errorMessage;
                    if (errorMessage != null) {
                      return MediaErrorWidget(
                        title: '暂时无法播放',
                        errMsg: errorMessage,
                        icon: Icons.videocam_off_outlined,
                      );
                    }
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          LoadingIndicator(
                              color: Theme.of(context)
                                  .colorScheme
                                  .tertiaryContainer),
                          const SizedBox(height: 10),
                          Text(
                            videoPageController.loading
                                ? '视频资源解析中'
                                : '视频资源解析成功, 播放器加载中',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              Visibility(
                visible: (videoPageController.loading || playerLoading) &&
                    showDebugLog,
                child: Container(
                  color: Colors.black,
                  child: Align(
                    alignment: Alignment.center,
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: webviewLogLines.length,
                      itemBuilder: (context, index) {
                        return Text(
                          webviewLogLines[index],
                          style: const TextStyle(
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        );
                      },
                    ),
                  ),
                ),
              ),
              Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: EmbeddedNativeControlArea(
                      requireOffset: !videoPageController.isFullscreen,
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back,
                                color: Colors.white),
                            onPressed: _onBackPressed,
                          ),
                          const Expanded(
                              child: dtb.DragToMoveArea(
                                  child: SizedBox(height: 40))),
                          IconButton(
                            icon: const Icon(Icons.refresh_outlined,
                                color: Colors.white),
                            onPressed: () {
                              changeEpisode(
                                  videoPageController.selectedEpisode.episode,
                                  currentRoad:
                                      videoPageController.selectedEpisode.road);
                            },
                          ),
                          if (layout.hasSidePanel)
                            IconButton(
                              onPressed: _toggleSidePanel,
                              icon: const Icon(
                                Icons.menu_open_rounded,
                                color: Colors.white,
                              ),
                            ),
                          IconButton(
                            icon: Icon(
                                showDebugLog
                                    ? Icons.bug_report
                                    : Icons.bug_report_outlined,
                                color: Colors.white),
                            onPressed: _toggleDebugConsole,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Positioned.fill(
          child: playerLoading
              ? const SizedBox.shrink()
              : PlayerItem(
                  fillsWindow: layout.fillsWindow,
                  playerController: playerController,
                  videoPageController: videoPageController,
                  onToggleSidePanel:
                      layout.hasSidePanel ? _toggleSidePanel : null,
                  changeEpisode: changeEpisode,
                  onBackPressed: _onBackPressed,
                  keyboardFocus: keyboardFocus,
                  disableAnimations: disableAnimations,
                  pauseForTimedShutdown: pauseForTimedShutdown,
                ),
        ),
      ],
    );
  }

  TvPlaybackStatus get _tvStatus => _tvExhausted
      ? TvPlaybackStatus.exhausted
      : _tvSwitching ? TvPlaybackStatus.resolving : TvPlaybackStatus.from(
        error: videoPageController.errorMessage,
        resolvingSource: videoPageController.loading,
        playerLoading: playerController.playback.loading,
        hasPlayer: playerController.playback.mediaPlayer != null,
      );

  Future<void> _retryTvEpisode() async {
    // A second key event can arrive before the loading screen rebuilds.
    if (!_tvStatus.canRetry && !_tvSwitching) return;
    final selection = videoPageController.selectedEpisode;
    await changeEpisode(
      selection.episode,
      currentRoad: selection.road,
      offset: _tvStartOffset,
    );
  }

  Widget _tvPlaybackStatus(TvPlaybackStatus status) {
    final selection = videoPageController.selectedEpisode;
    final failed = status.canRetry;
    final panel = videoPageController.roadList.length > 1 ? '选集或换线' : '选集';
    return ColoredBox(
      color: TvPlaybackStyle.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PlayerKeyboardShortcuts(
              focusScopeNode: keyboardFocus,
              shortcuts: const {},
              actions: {
                'episodes': _toggleSidePanel,
                if (failed) 'playorpause': _retryTvEpisode,
              },
            ),
            if (failed)
              const Icon(Icons.videocam_off_rounded,
                  color: TvPlaybackStyle.accent, size: 44)
            else
              const CircularProgressIndicator(color: TvPlaybackStyle.accent),
            const SizedBox(height: 22),
            Text(_tvSwitching ? '正在查找同一集的其他来源' :
                status.title(selection.episode),
                style: const TextStyle(color: TvPlaybackStyle.text,
                    fontSize: 24, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            if (!videoPageController.isOfflineMode) ...[
              Text('${_tvAttempt > 0 ? "自动切换 · " : ""}'
                  '${videoPageController.currentPlugin.name} · 线路 ${selection.road + 1}',
                  style: const TextStyle(color: TvPlaybackStyle.accent, fontSize: 18)),
              const SizedBox(height: 12),
            ],
            Text('${failed ? '确定 重试　　' : ''}↓ $panel　　返回 退出',
                style: const TextStyle(
                    color: TvPlaybackStyle.secondary, fontSize: 17)),
          ],
        ),
      ),
    );
  }

  Widget get episodePanel => Observer(builder: (context) {
        final downloads = <String, DownloadEpisode>{};
        final downloadController = widget.downloadController;
        if (!isTv && downloadController != null && !videoPageController.isOfflineMode) {
          for (final record in downloadController.records) {
            if (record.bangumiId != videoPageController.bangumiItem.id ||
                record.pluginName != videoPageController.currentPlugin.name) {
              continue;
            }
            for (final episode in record.episodes.values) {
              if (episode.episodePageUrl.isNotEmpty) {
                downloads[episodeUrlKey(episode.episodePageUrl)] = episode;
              } else if (episode.road >= 0 &&
                  episode.road < videoPageController.roadList.length) {
                // Older records have no URL; only match within their own road.
                final urls = videoPageController.roadList[episode.road].data;
                if (episode.episodeNumber > 0 &&
                    episode.episodeNumber <= urls.length) {
                  downloads[episodeUrlKey(urls[episode.episodeNumber - 1])] =
                      episode;
                }
              }
            }
          }
        }
        return EpisodeSelectionPanel(
          key: _episodePanelKey,
          title: videoPageController.title,
          roads: videoPageController.roadList,
          selectedRoad: videoPageController.selectedEpisode.road,
          selectedEpisode: videoPageController.selectedEpisode.episode,
          downloads: downloads,
          isOffline: videoPageController.isOfflineMode,
          onEpisodeSelected: (episode, road) {
            if (episode == videoPageController.selectedEpisode.episode &&
                road == videoPageController.selectedEpisode.road) {
              if (isTv) {
                _closeSidePanel();
                unawaited(_retryTvEpisode());
              }
              return;
            }
            _closeSidePanel();
            changeEpisode(episode, currentRoad: road);
          },
          onDownload: isTv || downloadController == null
              ? null
              : (road) => showAdaptiveBottomSheet<void>(
                    context: context,
                    builder: (context) => DownloadEpisodeSheet(
                      road: road,
                      videoPageController: videoPageController,
                    ),
                  ),
        );
      });

  Widget _buildTabBody({VoidCallback? onClose}) {
    if (isTv) return episodePanel;
    final colors = Theme.of(context).colorScheme;
    final int episodeNum = videoPageController.commentsEpisode;

    Widget body = ColoredBox(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlayerContentTabs(
            controller: tabController,
            onEpisodesSelected: _revealCurrentEpisode,
            onClose: onClose,
          ),
          Expanded(
            child: TabBarView(
              controller: tabController,
              children: [
                episodePanel,
                EpisodeCommentsSheet(
                  episode: episodeNum,
                  selection: videoPageController.selectedEpisode,
                  videoPageController: videoPageController,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (disableAnimations) {
      final child = body;
      body = Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child,
        ),
      );
    }
    return body;
  }
}
