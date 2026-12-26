import 'package:flutter/widgets.dart';
import 'package:kazumi/services/network/image_acceleration.dart';
import 'package:kazumi/services/network/tv_poster_loader.dart';

/// Depend only on the poster setting, so a route change retries mounted
/// covers without replacing the navigator or moving the current focus.
class TvPosterScope extends InheritedWidget {
  const TvPosterScope({super.key, required this.mode, required super.child});

  final ImageAcceleration mode;

  static String? cacheKey(BuildContext context, String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !TvPosterLoader.supports(uri)) return null;
    final scope = context.dependOnInheritedWidgetOfExactType<TvPosterScope>();
    // Older builds may have cached a gateway's HTML under the plain URL.
    return 'tv-poster-v2:${scope?.mode.name ?? "automatic"}:$url';
  }

  @override
  bool updateShouldNotify(TvPosterScope oldWidget) => oldWidget.mode != mode;
}
