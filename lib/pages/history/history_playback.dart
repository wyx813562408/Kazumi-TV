import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/dialog/dialog_helper.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/services/player/history_playback_service.dart';
import 'package:kazumi/services/plugin/rule_engine_models.dart'
    show RuleCancelToken;
import 'package:kazumi/utils/device.dart';

/// Keep the history list and TV shortcuts on the same cancellable playback path.
Future<void> playHistory(
  History history,
  KazumiDialogController dialogs,
) async {
  if (dialogs.isRunning) return;
  await dialogs.run((task) async {
    final cancelToken = RuleCancelToken();
    final result = await task.loading(
      message: '获取中',
      barrierDismissible: isDesktop(),
      onCancel: cancelToken.cancel,
      action: () => inject<HistoryPlaybackService>().open(
        history,
        cancelToken: cancelToken,
      ),
    );
    switch (result) {
      case HistoryPlaybackReady(:final args):
        task.withContext(
          (context) => context.pushNamed('/video/', arguments: args),
        );
      case HistoryPlaybackUnavailable(:final reason):
        KazumiDialog.showToast(message: reason);
    }
  }, errorMessage: '暂时无法继续播放，请稍后重试');
}
