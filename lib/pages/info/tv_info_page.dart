import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/collect/collect_type.dart';

class TvInfoPage extends StatelessWidget {
  const TvInfoPage({
    super.key,
    required this.item,
    required this.loading,
    required this.showRating,
    required this.collection,
    required this.onCollect,
    required this.onPlay,
    this.resume,
  });

  final BangumiItem item;
  final bool loading;
  final bool showRating;
  final CollectType collection;
  final ValueChanged<CollectType> onCollect;
  final VoidCallback onPlay;
  final ({int episode, VoidCallback play})? resume;

  Future<void> _chooseCollection(BuildContext context) async {
    final choice = await showDialog<CollectType>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: TvStyle.surface,
        title: const Text('追番状态'),
        children: [
          for (final type in CollectType.values)
            if (type.isCollected || collection.isCollected)
              ListTile(
                autofocus: collection.isCollected
                    ? type == collection
                    : type == CollectType.watching,
                title: Text(type.isCollected ? type.label : '取消追番'),
                selected: type == collection,
                trailing: type == collection
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(context, type),
              ),
        ],
      ),
    );
    if (context.mounted && choice != null && choice != collection) {
      onCollect(choice);
    }
  }

  Widget _actions(BuildContext context, bool hasMore, double scale) {
    final buttonStyle = FilledButton.styleFrom(
      minimumSize: Size(94 * scale, 50 * scale),
      padding: EdgeInsets.symmetric(horizontal: 17 * scale),
      textStyle: TextStyle(fontSize: 17 * scale, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: TvStyle.panel,
      foregroundColor: TvStyle.text,
      iconSize: 21 * scale,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        spacing: 14 * scale,
        children: [
          FilledButton.icon(
            autofocus: true,
            style: buttonStyle.copyWith(
              backgroundColor: const WidgetStatePropertyAll(TvStyle.accent),
              foregroundColor: const WidgetStatePropertyAll(TvStyle.background),
            ),
            onPressed: resume?.play ?? onPlay,
            icon: Icon(Icons.play_arrow_rounded, size: 27 * scale),
            label: Text(resume == null ? '开始观看' : '续播 第 ${resume!.episode} 话'),
          ),
          if (resume != null)
            FilledButton.icon(
              style: buttonStyle,
              onPressed: onPlay,
              icon: const Icon(Icons.swap_horiz_rounded),
              label: const Text('换源'),
            ),
          FilledButton.icon(
            style: buttonStyle,
            onPressed: () => _chooseCollection(context),
            icon: Icon(
              collection.isCollected
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
            ),
            label: Text(collection.isCollected ? collection.label : '追番'),
          ),
          if (hasMore)
            FilledButton.icon(
              style: buttonStyle,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _TvSynopsis(text: item.summary.trim()),
              ),
              icon: const Icon(Icons.subject_rounded),
              label: const Text('完整简介'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final poster = ['large', 'common', 'medium', 'small']
        .map((key) => item.images[key]?.trim() ?? '')
        .where((url) => url.isNotEmpty)
        .firstOrNull;
    return Scaffold(
      backgroundColor: TvStyle.background,
      body: DecoratedBox(
        decoration: poster == null
            ? TvStyle.backdrop
            : const BoxDecoration(color: TvStyle.background),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final width = bounds.maxWidth;
            final artWidth = width * .54;
            final scale = width / 960;
            final copyWidth = width * (poster == null ? .74 : .50);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (poster != null)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: artWidth,
                    child: ExcludeSemantics(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          NetworkImgLayer(
                            type: 'bg',
                            src: poster,
                            alignment: const Alignment(0, -.36),
                            width: artWidth,
                            height: bounds.maxHeight,
                            borderRadius: BorderRadius.zero,
                            origAspectRatio: .7,
                            fadeInDuration:
                                MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : null,
                          ),
                          // Darken the copy area even on predominantly white covers.
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  TvStyle.background,
                                  TvStyle.background.withValues(alpha: .87),
                                  TvStyle.background.withValues(alpha: 0),
                                ],
                                stops: const [0, .19, .58],
                              ),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  TvStyle.background.withValues(alpha: .9),
                                  TvStyle.background.withValues(alpha: 0),
                                ],
                                stops: const [0, .41],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                SafeArea(
                  minimum: EdgeInsets.symmetric(
                    horizontal: TvStyle.inset(context),
                    vertical: bounds.maxHeight * .065,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: copyWidth,
                        child: _details(context, scale, copyWidth),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _details(BuildContext context, double scale, double width) {
    final title = item.nameCn.isEmpty ? item.name : item.nameCn;
    final episodes = item.info.split(' / ').first.trim();
    final metadata = <String>{
      if (item.airDate.length >= 4) item.airDate.substring(0, 4),
      if (RegExp(r'^\d+\s*[集话話]$').hasMatch(episodes)) episodes,
      ...item.metaTags,
      ...item.tags.map((tag) => tag.name),
    }.where((tag) => tag.isNotEmpty && tag != title).take(4).join('   ·   ');
    final summary = item.summary.trim().replaceAll(RegExp(r'\s+'), ' ');
    final synopsisStyle = TextStyle(
      fontSize: 17 * scale,
      height: 1.6,
      color: TvStyle.muted,
    );
    final painter = TextPainter(
      text: TextSpan(
        text: summary,
        style: DefaultTextStyle.of(context).style.merge(synopsisStyle),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 4,
    )..layout(maxWidth: width);
    final hasMore = painter.didExceedMaxLines;
    final synopsisHeight = painter.preferredLineHeight * 4;
    painter.dispose();
    final rated = showRating && item.ratingScore > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (metadata.isNotEmpty || rated) ...[
          Row(
            children: [
              if (rated) ...[
                Icon(Icons.star_rounded, size: 23 * scale, color: TvStyle.gold),
                SizedBox(width: 4 * scale),
                Text(
                  item.ratingScore.toStringAsFixed(1),
                  semanticsLabel: '评分 ${item.ratingScore.toStringAsFixed(1)}',
                  style: TextStyle(
                    fontSize: 18 * scale,
                    fontWeight: FontWeight.bold,
                    color: TvStyle.gold,
                  ),
                ),
                SizedBox(width: 18 * scale),
              ],
              Expanded(
                child: Text(
                  metadata,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16 * scale, color: TvStyle.lilac),
                ),
              ),
            ],
          ),
          SizedBox(height: 14 * scale),
        ],
        Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: (title.runes.length > 24 ? 30 : 39) * scale,
              fontWeight: FontWeight.w800,
              color: TvStyle.text,
              height: 1.24,
            ),
          ),
        ),
        if (item.name.isNotEmpty && item.name != title) ...[
          SizedBox(height: 9 * scale),
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 15 * scale, color: TvStyle.muted),
          ),
        ],
        SizedBox(height: 22 * scale),
        SizedBox(
          height: loading || hasMore ? synopsisHeight : null,
          child: Text(
            summary.isNotEmpty
                ? summary
                : loading
                ? '正在加载简介…'
                : '暂无简介',
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: synopsisStyle,
          ),
        ),
        SizedBox(height: 30 * scale),
        _actions(context, hasMore, scale),
      ],
    );
  }
}

class _TvSynopsis extends StatefulWidget {
  const _TvSynopsis({required this.text});
  final String text;

  @override
  State<_TvSynopsis> createState() => _TvSynopsisState();
}

class _TvSynopsisState extends State<_TvSynopsis> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(int direction) {
    final position = _scroll.position;
    _scroll.jumpTo(
      (position.pixels + direction * position.viewportDimension * .8).clamp(
        0.0,
        position.maxScrollExtent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _page(-1),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _page(1),
    },
    child: AlertDialog(
      title: const Text('剧情简介'),
      backgroundColor: TvStyle.surface,
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width * .62,
        height: MediaQuery.sizeOf(context).height * .45,
        child: Scrollbar(
          thumbVisibility: true,
          controller: _scroll,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(right: 16),
            child: Text(
              widget.text,
              style: const TextStyle(fontSize: 19, height: 1.65),
            ),
          ),
        ),
      ),
      actions: [
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
