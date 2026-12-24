import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/pages/download/download_controller.dart';
import 'package:kazumi/pages/history/history_controller.dart';
import 'package:kazumi/pages/player/player_controller.dart';
import 'package:kazumi/pages/route_error_page.dart';
import 'package:kazumi/pages/video/video_controller.dart';
import 'package:kazumi/pages/video/video_page.dart';
import 'package:kazumi/pages/video/video_playback_args.dart';
import 'package:kazumi/repositories/download_repository.dart';
import 'package:kazumi/services/download/download_manager.dart';
import 'package:kazumi/utils/tv.dart';

final videoModule = createModule(
  path: '/video',
  register: (c) {
    c.route(
      '/',
      provide: (s) => s
        ..add<VideoPageController>(
          isTv
              ? (HistoryController history) =>
                  VideoPageController(history, null, null)
              : (HistoryController history, IDownloadRepository downloads,
                      IDownloadManager manager) =>
                  VideoPageController(history, downloads, manager),
        )
        ..add<PlayerController>(
          isTv ? PlayerController.online : PlayerController.new,
        ),
      child: (context, state) {
        final args = state.arguments;
        if (args is! VideoPlaybackArgs ||
            (isTv && args is OfflineVideoPlaybackArgs)) {
          return const RouteErrorPage(message: '播放参数无效，请返回后重试。');
        }
        return VideoPage(
          args: args,
          playerController: context.read<PlayerController>(),
          videoPageController: context.read<VideoPageController>(),
          historyController: inject<HistoryController>(),
          downloadController: isTv ? null : inject<DownloadController>(),
        );
      },
    );
  },
);
