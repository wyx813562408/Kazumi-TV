import 'package:flutter/material.dart';
import 'package:kazumi/pages/player/controller/player_aspect_ratio.dart';
import 'package:kazumi/pages/player/tv_playback_style.dart';
import 'package:kazumi/utils/format.dart';

// Keep controls inside the safe picture area on TVs with overscan.
EdgeInsets _insets(Size size) => EdgeInsets.symmetric(
  horizontal: size.width * .04,
  vertical: size.height * .05,
);

/// Transient playback information. The video keeps focus for direct D-pad
/// control. Only the explicit menu and episode panel take focus away.
class TvPlayerOverlay extends StatelessWidget {
  const TvPlayerOverlay({
    super.key,
    required this.title,
    required this.playing,
    required this.position,
    required this.duration,
    required this.buffered,
    required this.seekSeconds,
  });

  final String title;
  final bool playing;
  final Duration position;
  final Duration duration;
  final Duration buffered;
  final int seekSeconds;

  double _fraction(Duration value) => duration.inMilliseconds > 0
      ? (value.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
      : 0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final scale = (size.width / 960).clamp(1.0, 1.4);
    Widget guide(String key, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          key,
          style: const TextStyle(
            color: TvPlaybackStyle.accent,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Text(label),
      ],
    );

    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          padding: _insets(size).copyWith(top: size.height * .08),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x000b0e19),
                Color(0xe00b0e19),
                TvPlaybackStyle.surface,
              ],
              stops: [0, .45, 1],
            ),
          ),
          child: DefaultTextStyle(
            style: TextStyle(
              color: TvPlaybackStyle.text,
              fontSize: 16 * scale,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      playing ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      size: 30 * scale,
                      color: TvPlaybackStyle.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 21 * scale,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      '${durationToString(position)}  /  ${durationToString(duration)}',
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 12 * scale),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Stack(
                      children: [
                        for (final (value, color) in [
                          (1.0, Colors.white24),
                          (
                            _fraction(buffered),
                            TvPlaybackStyle.secondary.withValues(alpha: .6),
                          ),
                          (_fraction(position), TvPlaybackStyle.accent),
                        ])
                          FractionallySizedBox(
                            widthFactor: value,
                            child: Container(height: 5 * scale, color: color),
                          ),
                      ],
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    spacing: 32 * scale,
                    children: [
                      guide('确定', playing ? '暂停' : '播放'),
                      guide('← →', '前后 $seekSeconds 秒'),
                      guide('↑', '播放设置'),
                      guide('↓', '线路与选集'),
                      guide('返回', '退出播放'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep the menu mounted behind the choice dialog. Back restores focus to
/// the exact setting the user came from without triggering a player shortcut.
class TvPlayerMenu extends StatelessWidget {
  const TvPlayerMenu({
    super.key,
    required this.playing,
    required this.danmakuOn,
    required this.speed,
    required this.aspectRatio,
    required this.onSpeed,
    required this.onAspectRatio,
  });

  final bool playing;
  final bool danmakuOn;
  final double speed;
  final PlayerAspectRatio aspectRatio;
  final ValueChanged<double> onSpeed;
  final ValueChanged<PlayerAspectRatio> onAspectRatio;

  Future<void> _choose<T extends Object>(
    BuildContext context,
    String title,
    List<T> values,
    T current,
    String Function(T) label,
    ValueChanged<T> apply,
  ) async {
    final value = await showDialog<T>(
      context: context,
      useRootNavigator: false,
      builder: (context) => Dialog(
        backgroundColor: TvPlaybackStyle.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: TvPlaybackStyle.radius,
        ),
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: TvPlaybackStyle.text,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                spacing: 10,
                children: [
                  for (final option in values)
                    Expanded(
                      child: SizedBox(
                        height: 58,
                        child: FilledButton(
                          autofocus: option == current,
                          style: TvPlaybackStyle.button(
                            selected: option == current,
                          ),
                          onPressed: () => Navigator.of(context).pop(option),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label(option),
                              style: const TextStyle(fontSize: 18),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (context.mounted && value != null) apply(value);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final scale = (size.width / 960).clamp(1.0, 1.4);
    Widget button(
      String command,
      String label,
      IconData icon, {
      VoidCallback? onPressed,
    }) => Expanded(
      child: SizedBox(
        height: 82 * scale,
        child: FilledButton(
          autofocus: command == 'playorpause',
          onPressed: onPressed ?? () => Navigator.of(context).pop(command),
          style: TvPlaybackStyle.button(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28 * scale),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: TextStyle(fontSize: 16 * scale)),
              ),
            ],
          ),
        ),
      ),
    );

    return Dialog(
      alignment: Alignment.bottomCenter,
      insetPadding: _insets(size),
      constraints: const BoxConstraints(),
      backgroundColor: TvPlaybackStyle.surface,
      shape: const RoundedRectangleBorder(borderRadius: TvPlaybackStyle.radius),
      child: Padding(
        padding: EdgeInsets.all(12 * scale),
        child: Row(
          spacing: 8 * scale,
          children: [
            button('prev', '上一集', Icons.skip_previous_rounded),
            button(
              'playorpause',
              playing ? '暂停' : '播放',
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            button('next', '下一集', Icons.skip_next_rounded),
            SizedBox(
              height: 48 * scale,
              child: const VerticalDivider(color: Colors.white24),
            ),
            button('episodes', '选集', Icons.playlist_play_rounded),
            button(
              'toggledanmaku',
              danmakuOn ? '关闭弹幕' : '开启弹幕',
              Icons.subtitles_rounded,
            ),
            button(
              'speed',
              '倍速 $speed×',
              Icons.speed_rounded,
              onPressed: () => _choose<double>(
                context,
                '播放速度',
                ({.75, 1.0, 1.25, 1.5, 1.75, 2.0, speed}.toList()..sort()),
                speed,
                (value) => '$value×',
                onSpeed,
              ),
            ),
            button(
              'aspect',
              '画幅 · ${aspectRatio.label}',
              Icons.aspect_ratio_rounded,
              onPressed: () => _choose<PlayerAspectRatio>(
                context,
                '画面比例',
                PlayerAspectRatio.values,
                aspectRatio,
                (value) => value.label,
                onAspectRatio,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
