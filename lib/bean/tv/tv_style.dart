import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

abstract final class TvStyle {
  static const background = Color(0xff0b0e19);
  static const surface = Color(0xff191e31);
  static const panel = Color(0xff252b45);
  static const stroke = Color(0xff3d4565);
  static const accent = Color(0xffb7b4ff);
  static const lilac = Color(0xffd5ccff);
  static const text = Color(0xfff8f9ff);
  static const muted = Color(0xffb6bfd7);
  static const gold = Color(0xffffcf79);
  static const focus = Colors.white;
  static const backdrop = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xff212541), background, Color(0xff0e1021)],
      stops: [0, .58, 1],
    ),
  );

  static Duration motion(BuildContext context, int millis) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Duration(milliseconds: millis);

  static double scale(BuildContext context) =>
      (MediaQuery.sizeOf(context).width / 1050).clamp(.72, 2);
  static double header(BuildContext context) => 68 * scale(context);
  static double inset(BuildContext context) =>
      MediaQuery.sizeOf(context).width * .045;
}

class TvBrand extends StatelessWidget {
  const TvBrand({super.key, required this.scale});
  final double scale;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SvgPicture.asset(
        'assets/images/logo/tv_cat.svg',
        width: 35 * scale,
        excludeFromSemantics: true,
      ),
      SizedBox(width: 5 * scale),
      Text(
        'Kazumi',
        style: TextStyle(
          fontSize: 24 * scale,
          color: TvStyle.text,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          letterSpacing: -1 * scale,
        ),
      ),
    ],
  );
}

/// Preferred entry for directional navigation, for example the current weekday.
class TvEntry extends StatelessWidget {
  const TvEntry({super.key, required this.child, required this.active});
  final bool active;
  final Widget child;

  static FocusNode? activeIn(Iterable<FocusNode> nodes) => nodes
      .where(
        (node) =>
            node.context?.findAncestorWidgetOfExactType<TvEntry>()?.active ==
            true,
      )
      .firstOrNull;

  @override
  Widget build(BuildContext context) => child;
}

/// Keep the last cover for each tab/filter during this session, including when
/// RouterOutlet replaces the nested route and its own PageStorage bucket.
class TvBrowseStorage extends InheritedWidget {
  const TvBrowseStorage({
    super.key,
    required this.bucket,
    required this.tab,
    required super.child,
  });

  final PageStorageBucket bucket;
  final int tab;
  static TvBrowseStorage? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvBrowseStorage>();

  @override
  bool updateShouldNotify(TvBrowseStorage oldWidget) =>
      bucket != oldWidget.bucket || tab != oldWidget.tab;
}
