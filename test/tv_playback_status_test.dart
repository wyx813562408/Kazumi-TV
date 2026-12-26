import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/pages/video/tv_playback_status.dart';

void main() {
  TvPlaybackStatus status({
    String? error,
    bool resolving = false,
    bool loading = true,
    bool hasPlayer = false,
  }) => TvPlaybackStatus.from(
    error: error,
    resolvingSource: resolving,
    playerLoading: loading,
    hasPlayer: hasPlayer,
  );

  test('TV does not restart an in-flight or playing episode', () {
    final resolving = status(resolving: true);
    expect(resolving.title(4), '正在解析第 4 集');
    expect(resolving.canRetry, isFalse);
    expect(status(resolving: true, loading: false), resolving);
    expect(status(), TvPlaybackStatus.startingPlayer);
    expect(status().canRetry, isFalse);
    final playing = status(loading: false, hasPlayer: true);
    expect(playing, TvPlaybackStatus.playing);
    expect(playing.canRetry, isFalse);
  });

  test('TV can retry the same episode even when the player never started', () {
    final timeout = status(error: '视频解析超时，请重试');
    expect(timeout.title(3), '第 3 集解析超时');
    expect(timeout.canRetry, isTrue);

    final incompatible = status(error: '当前线路与电视内核不兼容');
    expect(incompatible.title(3), '当前线路不兼容这台电视');
    expect(incompatible.canRetry, isTrue);

    final failed = status(loading: false);
    expect(failed.title(3), '播放器启动失败');
    expect(failed.canRetry, isTrue);
  });

  test('TV does not display provider errors or playback URLs', () {
    final failure = status(
      error: '视频解析失败：https://provider.invalid/watch?token=private',
    );
    expect(failure.title(5), '第 5 集解析失败');
    expect(failure.canRetry, isTrue);
  });
}
