import 'package:flutter/material.dart';
import 'package:kazumi/bean/tv/tv_style.dart';

abstract final class TvPlaybackStyle {
  static const surface = TvStyle.background;
  static const card = TvStyle.surface;
  static const accent = TvStyle.accent;
  static const secondary = TvStyle.lilac;
  static const text = TvStyle.text;
  static const radius = BorderRadius.all(Radius.circular(16));

  static ButtonStyle button({bool selected = false}) => ButtonStyle(
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
    minimumSize: const WidgetStatePropertyAll(Size.zero),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: radius),
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? accent
          : selected
          ? secondary
          : card,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.focused) || selected ? surface : text,
    ),
    animationDuration: const Duration(milliseconds: 90),
  );
}
