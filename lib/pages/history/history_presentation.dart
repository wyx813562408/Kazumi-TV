import 'package:kazumi/modules/history/history_module.dart';

extension HistoryPresentation on History {
  String get displayTitle =>
      bangumiItem.nameCn.isEmpty ? bangumiItem.name : bangumiItem.nameCn;

  String get displayEpisode => lastWatchEpisodeName.isEmpty
      ? '第 $lastWatchEpisode 话'
      : lastWatchEpisodeName;

  String get displayPosition {
    final progress = progresses[lastWatchEpisode]?.progress;
    if (progress == null || progress.inSeconds <= 0) return '';
    final seconds = (progress.inSeconds % 60).toString().padLeft(2, '0');
    final minutes = (progress.inMinutes % 60).toString().padLeft(2, '0');
    final position = progress.inHours > 0
        ? '${progress.inHours}:$minutes:$seconds'
        : '${progress.inMinutes}:$seconds';
    return '看到 $position';
  }
}
