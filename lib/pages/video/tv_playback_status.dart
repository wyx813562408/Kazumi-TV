/// Keep addresses and provider exceptions out of the TV's playback messages.
enum TvPlaybackStatus {
  resolving,
  startingPlayer,
  playing,
  timeout,
  incompatible,
  exhausted,
  resolutionFailed,
  playerFailed;

  static TvPlaybackStatus from({
    required String? error,
    required bool resolvingSource,
    required bool playerLoading,
    required bool hasPlayer,
  }) {
    // Stopping the old player leaves playerLoading true during resolution,
    // including when resolution fails and no new player is created.
    if (error != null) {
      return switch (error) {
        '视频解析超时，请重试' => timeout,
        '当前线路与电视内核不兼容' => incompatible,
        _ => resolutionFailed,
      };
    }
    if (resolvingSource) return resolving;
    if (playerLoading) return startingPlayer;
    return hasPlayer ? playing : playerFailed;
  }

  bool get canRetry => switch (this) {
    resolving || startingPlayer || playing => false,
    timeout ||
    incompatible ||
    resolutionFailed ||
    playerFailed ||
    exhausted => true,
  };

  String title(int episode) => switch (this) {
    resolving => '正在解析第 $episode 集',
    startingPlayer => '正在启动播放器',
    playing => '',
    timeout => '第 $episode 集解析超时',
    incompatible => '当前线路不兼容这台电视',
    exhausted => '暂无可用线路，请重试或返回选择其他来源',
    resolutionFailed => '第 $episode 集解析失败',
    playerFailed => '播放器启动失败',
  };
}
