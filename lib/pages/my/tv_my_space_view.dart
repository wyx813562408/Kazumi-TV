import 'package:flutter/material.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/tv/tv_spotlight.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/my/watch_stats.dart';
import 'package:kazumi/pages/history/history_presentation.dart';
import 'package:kazumi/pages/my/my_space_view.dart';

class TvMySpaceView extends StatelessWidget {
  const TvMySpaceView({
    super.key,
    required this.stats,
    required this.recent,
    required this.onResume,
    required this.onOpen,
    required this.onSettings,
  });

  final WatchStats stats;
  final List<History> recent;
  final ValueChanged<History> onResume;
  final ValueChanged<MyDestination> onOpen;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    final gap = 18 * scale;
    final inset = TvStyle.inset(context);
    final hasHistory = stats.watchedBangumiCount > 0;

    Widget shortcut(String title, IconData icon, VoidCallback onTap) {
      return Expanded(
        child: _LibraryAction(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: gap,
              vertical: 22 * scale,
            ),
            child: Row(
              children: [
                Icon(icon, color: TvStyle.accent, size: 27 * scale),
                SizedBox(width: 12 * scale),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: TvStyle.text,
                      fontSize: 20 * scale,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: TvStyle.muted,
                  size: 24 * scale,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: TvStyle.background,
      body: DecoratedBox(
        decoration: TvStyle.backdrop,
        child: SizedBox.expand(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(inset, 24 * scale, inset, 32 * scale),
            child: Column(
              children: [
                Row(
                  spacing: gap,
                  children: [
                    shortcut(
                      '历史记录',
                      Icons.history_rounded,
                      () => onOpen(MyDestination.history),
                    ),
                    shortcut(
                      '规则管理',
                      Icons.extension_outlined,
                      () => onOpen(MyDestination.rules),
                    ),
                    shortcut('电视设置', Icons.settings_outlined, onSettings),
                  ],
                ),
                SizedBox(height: 36 * scale),
                if (recent.isNotEmpty || hasHistory)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          recent.isEmpty ? '观看足迹' : '继续观看',
                          style: TextStyle(
                            fontSize: 25 * scale,
                            fontWeight: FontWeight.w700,
                            color: TvStyle.text,
                          ),
                        ),
                      ),
                      if (hasHistory)
                        Expanded(
                          child: Text(
                            '已看 ${stats.watchedBangumiCount} 部 · ${stats.watchedEpisodeCount} 集',
                            maxLines: 1,
                            textAlign: TextAlign.end,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: TvStyle.muted,
                              fontSize: 16 * scale,
                            ),
                          ),
                        ),
                    ],
                  ),
                SizedBox(height: gap),
                if (recent.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 54 * scale),
                    child: Column(
                      spacing: 14 * scale,
                      children: [
                        Icon(
                          Icons.ondemand_video_rounded,
                          size: 58 * scale,
                          color: TvStyle.accent,
                        ),
                        Text(
                          hasHistory ? '暂无可续播的番剧' : '看过的番剧会出现在这里',
                          style: TextStyle(
                            fontSize: 21 * scale,
                            color: TvStyle.muted,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    spacing: gap,
                    children: [
                      for (final entry in recent.take(3))
                        Expanded(
                          key: ValueKey(entry.key),
                          child: TvEntry(
                            active: entry == recent.first,
                            child: _ResumeCard(
                              entry: entry,
                              wide: recent.length == 1,
                              onTap: () => onResume(entry),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.entry,
    required this.wide,
    required this.onTap,
  });

  final History entry;
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    final position = entry.displayPosition;
    final poster = tvCover(entry.bangumiItem, large: true);
    final color = TvStyle.panel;
    final titleSize = (wide ? 30 : 20) * scale;
    final textScale = MediaQuery.textScalerOf(context);
    // Leave room for two lines and a timestamp even at large system text sizes.
    final height =
        144 * scale +
        textScale.scale(titleSize) * 2.6 +
        textScale.scale(16 * scale) * 2;
    return _LibraryAction(
      onTap: onTap,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (_, box) => Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: Align(
                  alignment: wide
                      ? Alignment.centerRight
                      : const Alignment(0, -.5),
                  child: poster.isEmpty
                      ? Padding(
                          padding: EdgeInsets.symmetric(horizontal: 56 * scale),
                          child: Icon(
                            Icons.movie_outlined,
                            size: 46 * scale,
                            color: TvStyle.lilac,
                          ),
                        )
                      : NetworkImgLayer(
                          src: poster,
                          width: box.maxWidth * (wide ? .59 : 1),
                          height: height,
                          type: 'bg',
                          alignment: const Alignment(0, -.48),
                          origAspectRatio: 2 / 3,
                          borderRadius: BorderRadius.zero,
                          fadeInDuration: TvStyle.motion(context, 120),
                        ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: wide ? Alignment.centerLeft : Alignment.bottomCenter,
                    end: wide ? Alignment.centerRight : Alignment.topCenter,
                    colors: [
                      color,
                      color.withValues(alpha: .99),
                      color.withValues(alpha: .76),
                      color.withValues(alpha: 0),
                    ],
                    stops: wide
                        ? const [0, .41, .51, .8]
                        : const [0, .27, .49, .82],
                  ),
                ),
              ),
              Align(
                alignment: wide ? Alignment.centerLeft : Alignment.bottomLeft,
                child: SizedBox(
                  width: box.maxWidth * (wide ? .54 : 1),
                  child: Padding(
                    padding: EdgeInsets.all((wide ? 28 : 17) * scale),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: (wide ? 18 : 9) * scale,
                      children: [
                        Text(
                          entry.displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: TvStyle.text,
                            fontSize: titleSize,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Row(
                          children: [
                            Icon(
                              Icons.play_arrow_rounded,
                              color: TvStyle.accent,
                              size: 24 * scale,
                            ),
                            SizedBox(width: 4 * scale),
                            Flexible(
                              child: Text(
                                entry.displayEpisode,
                                style: TextStyle(
                                  color: TvStyle.text,
                                  fontSize: 16 * scale,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (position.isNotEmpty) ...[
                              SizedBox(width: 12 * scale),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: box.maxWidth * .53,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    position,
                                    style: TextStyle(
                                      color: TvStyle.accent,
                                      fontSize: 16 * scale,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryAction extends StatelessWidget {
  const _LibraryAction({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: TvStyle.panel,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        focusColor: TvStyle.accent.withValues(alpha: .12),
        child: child,
      ),
    ),
  );
}
