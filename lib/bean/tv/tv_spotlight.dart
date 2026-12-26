import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';

String tvCover(BangumiItem item, {bool large = false}) {
  final order = large
      ? const ['large', 'common', 'medium', 'small', 'grid']
      : const ['common', 'large', 'medium', 'small', 'grid'];
  for (final key in order) {
    final url = item.images[key]?.trim();
    if (url == null || url.isEmpty) continue;
    final uri = Uri.tryParse(url.startsWith('//') ? 'https:$url' : url);
    if (uri == null || uri.host.isEmpty) continue;
    if (uri.scheme == 'https' || uri.scheme == 'http') return uri.toString();
  }
  return '';
}

/// Poster art extends under the navigation, with a dark reading area on the
/// left and a fade to the exact shelf colour below. Only decode the large
/// source after the remote rests on a cover.
class TvArtwork extends StatefulWidget {
  const TvArtwork({super.key, required this.url});
  final String url;

  @override
  State<TvArtwork> createState() => _TvArtworkState();
}

class _TvArtworkState extends State<TvArtwork> {
  late String _shown = widget.url;
  Timer? _settle;

  @override
  void didUpdateWidget(TvArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url == oldWidget.url) return;
    _settle?.cancel();
    if (widget.url == _shown) return;
    if (widget.url.isEmpty || _shown.isEmpty) {
      _shown = widget.url;
      return;
    }
    _settle = Timer(const Duration(milliseconds: 110), () {
      setState(() => _shown = widget.url);
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = TvStyle.motion(context, 160);
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(decoration: TvStyle.backdrop),
          if (_shown.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: .62,
                heightFactor: 1,
                child: LayoutBuilder(
                  builder: (_, box) => NetworkImgLayer(
                    src: _shown,
                    type: 'bg',
                    width: box.maxWidth,
                    height: box.maxHeight,
                    borderRadius: BorderRadius.zero,
                    alignment: const Alignment(0, -.55),
                    origAspectRatio: .7,
                    fadeInDuration: fade,
                    fadeOutDuration: Duration.zero,
                    filterQuality: FilterQuality.low,
                  ),
                ),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xff191e36),
                  Color(0xff151a2f),
                  Color(0xde101426),
                  Color(0x140b0e19),
                  Color(0x080b0e19),
                ],
                stops: [0, .38, .46, .68, 1],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x300b0e19),
                  Color(0x000b0e19),
                  Color(0xb30b0e19),
                  TvStyle.background,
                ],
                stops: [0, .54, .8, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TvSpotlight extends StatelessWidget {
  const TvSpotlight({
    super.key,
    required this.item,
    required this.showRating,
    this.day,
  });

  final BangumiItem item;
  final bool showRating;
  final String? day;

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    final title = (item.nameCn.isEmpty ? item.name : item.nameCn).trim();
    final year = RegExp(r'^\d{4}').firstMatch(item.airDate)?.group(0);
    final episodes = RegExp(r'^(\d+)\s*[集话話]').firstMatch(item.info.trim())?[1];
    final tags = <String>{
      if (day != null) '${day}放送',
      if (year != null) year,
      if (episodes != null) '$episodes 话',
      ...item.metaTags,
      ...item.tags.map((tag) => tag.name),
    }.where((s) => s.isNotEmpty && s != title && s.length <= 10).take(5);
    final rating = showRating && item.ratingScore > 0;
    final fontSize = title.runes.length <= 15
        ? 35.0
        : title.runes.length <= 32
        ? 29.0
        : 24.0;
    return Align(
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .55,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize * scale,
                  height: 1.16,
                  color: TvStyle.text,
                  fontWeight: FontWeight.w800,
                  shadows: const [Shadow(color: Colors.black54, blurRadius: 7)],
                ),
              ),
            ),
            if (rating || tags.isNotEmpty) ...[
              SizedBox(height: 8 * scale),
              Row(
                children: [
                  if (rating) ...[
                    Icon(
                      Icons.star_rounded,
                      color: TvStyle.gold,
                      size: 18 * scale,
                    ),
                    Text(
                      ' ${item.ratingScore.toStringAsFixed(1)}',
                      semanticsLabel:
                          '评分 ${item.ratingScore.toStringAsFixed(1)}',
                      style: TextStyle(
                        color: TvStyle.gold,
                        fontSize: 16 * scale,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                    SizedBox(width: 16 * scale),
                  ],
                  Expanded(
                    child: Text(
                      tags.join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15 * scale,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                        color: TvStyle.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
