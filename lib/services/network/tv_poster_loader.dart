import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:kazumi/services/network/bangumi_image_url_rewriter.dart';
import 'package:kazumi/services/network/image_acceleration.dart';
import 'package:kazumi/utils/constants.dart' show bangumiHTTPHeader;

typedef ImageConnection = ({
  Future<http.StreamedResponse> Function(http.BaseRequest) send,
  void Function() release,
});

/// Never send unrelated image requests or user credentials to a fallback.
class TvPosterLoader {
  TvPosterLoader({
    this.headerTimeout = const Duration(seconds: 4),
    this.idleTimeout = const Duration(seconds: 5),
  });

  final Duration headerTimeout;
  final Duration idleTimeout;
  static const _maxBytes = 8 * 1024 * 1024;
  static const _routes = [
    ImageAcceleration.direct,
    ImageAcceleration.mirror,
    ImageAcceleration.ech,
  ];

  // A failed CDN shouldn't delay each new row of covers. Only learn from
  // validated images, in memory, for a short time and per original host.
  final _recent = <String, (ImageAcceleration, DateTime)>{};

  static bool supports(Uri uri) =>
      BangumiImageUrlRewriter.isBangumiImage(uri) &&
      uri.userInfo.isEmpty &&
      !uri.hasPort &&
      (uri.host != 'lain.bgm.tv' || uri.path.contains('/pic/'));

  Future<FileServiceResponse> load(
    Uri source,
    ImageAcceleration mode,
    Map<String, String>? headers,
    ImageConnection Function(Uri, bool) connect,
  ) async {
    final automatic = mode == ImageAcceleration.automatic;
    final last = _recent[source.host];
    final preferred = last != null && DateTime.now().isBefore(last.$2)
        ? last.$1
        : ImageAcceleration.direct;
    final routes = automatic
        ? [preferred, ..._routes.where((route) => route != preferred)]
        : [mode];

    for (final route in routes) {
      final mirror = route == ImageAcceleration.mirror;
      final original = source.replace(scheme: 'https');
      final uri = mirror ? BangumiImageUrlRewriter.rewrite(original) : original;
      final abort = Completer<void>();
      final request = http.AbortableRequest(
        'GET',
        uri,
        abortTrigger: abort.future,
      );
      request.headers['user-agent'] = bangumiHTTPHeader['user-agent']!;
      if (headers != null) {
        for (final h in headers.entries) {
          if (!mirror || h.key.toLowerCase() == 'if-none-match') {
            request.headers[h.key] = h.value;
          }
        }
      }
      void Function()? release;
      try {
        final connection = connect(uri, route == ImageAcceleration.ech);
        release = connection.release;
        final response = await connection.send(request).timeout(headerTimeout);
        if (response.statusCode == 304) {
          await response.stream.listen(null).cancel();
          return HttpGetResponse(response);
        }
        final validated = await _read(response);
        if (automatic &&
            (last == null ||
                last.$1 != route ||
                DateTime.now().isAfter(last.$2))) {
          _recent[source.host] = (
            route,
            DateTime.now().add(const Duration(minutes: 10)),
          );
        }
        return validated;
      } catch (_) {
        abort.complete();
        if (route == routes.last) rethrow;
      } finally {
        release?.call();
      }
    }
    throw StateError('No poster route');
  }

  // CacheManager writes a 200 response before Flutter attempts to decode it.
  // Buffer one bounded poster so a stalled stream or an HTML error page can
  // be retried on another route without poisoning the disk cache.
  Future<FileServiceResponse> _read(http.StreamedResponse response) async {
    if (response.statusCode != 200 && response.statusCode != 202) {
      await response.stream.listen(null).cancel();
      throw HttpException('Poster HTTP ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(idleTimeout)) {
      if (bytes.length + chunk.length > _maxBytes) {
        throw const FormatException('Poster too large');
      }
      bytes.add(chunk);
    }
    if (bytes.isEmpty) throw const FormatException('Empty poster');
    final data = bytes.takeBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(data);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      descriptor.dispose();
    } finally {
      buffer.dispose();
    }
    return HttpGetResponse(
      http.StreamedResponse(
        Stream.value(data),
        response.statusCode,
        contentLength: data.length,
        headers: response.headers,
      ),
    );
  }
}
