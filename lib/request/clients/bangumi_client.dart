import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/request/core/dio_factory.dart';
import 'package:kazumi/request/core/ech_adapter.dart';
import 'package:kazumi/request/core/network_error_mapper.dart';
import 'package:kazumi/services/network/bangumi_acceleration.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/utils/bangumi_mirror_credentials.dart';
import 'package:kazumi/utils/constants.dart';
import 'package:kazumi/utils/crypto.dart';
import 'package:kazumi/utils/tv.dart';

class BangumiClient {
  BangumiClient._();

  static final BangumiClient instance = BangumiClient._();

  Future<dynamic> get(
    String url, {
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = false,
    String? accessToken,
    CancelToken? cancelToken,
  }) => _request(
    'GET',
    url,
    queryParameters: queryParameters,
    requiresAuth: requiresAuth,
    accessToken: accessToken,
    cancelToken: cancelToken,
  );

  Future<dynamic> post(
    String url, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = false,
    CancelToken? cancelToken,
  }) => _request(
    'POST',
    url,
    data: data,
    queryParameters: queryParameters,
    requiresAuth: requiresAuth,
    cancelToken: cancelToken,
  );

  Future<dynamic> _request(
    String method,
    String url, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    required bool requiresAuth,
    String? accessToken,
    CancelToken? cancelToken,
  }) async {
    final uri = Uri.parse(url);
    var route = _route(uri, requiresAuth);
    final tvSearch = isTv &&
        !requiresAuth &&
        method == 'POST' &&
        uri.origin == ApiEndpoints.bangumiAPIDomain &&
        uri.path == '/v0/search/subjects';
    BangumiAcceleration? fallback;
    // Personal builds do not have the upstream CI's mirror credentials.
    if (isTv && route == BangumiAcceleration.mirror &&
        _isProtectedMirrorPath(method, uri.path) &&
        bangumiMirrorCredentials.values.any((value) => value.isEmpty)) {
      // Public search is read-only. Avoid depending on the TV's DNS for the
      // first attempt, and only retry the same query on the official host.
      route = tvSearch ? BangumiAcceleration.ech : BangumiAcceleration.direct;
      if (tvSearch) fallback = BangumiAcceleration.direct;
    } else if (tvSearch && route == BangumiAcceleration.direct) {
      fallback = BangumiAcceleration.ech;
    }

    Future<dynamic> send(BangumiAcceleration route) async {
      final response = await DioFactory.bangumiDio.request(
        route == BangumiAcceleration.mirror
            ? ApiEndpoints.bangumiMirrorDomain +
                  uri.path +
                  (uri.hasQuery ? '?${uri.query}' : '')
            : url,
        data: data,
        queryParameters: queryParameters,
        options: Options(
          method: method,
          connectTimeout: fallback == null ? null : const Duration(seconds: 4),
          receiveTimeout: fallback == null ? null : const Duration(seconds: 7),
          headers: _headers(
            route: route,
            requiresAuth: requiresAuth,
            accessToken: accessToken,
            method: method,
            path: uri.path,
            data: data,
          ),
          extra: route == BangumiAcceleration.ech ? echExtra : null,
        ),
        cancelToken: cancelToken,
      );
      return response.data;
    }

    try {
      if (fallback == null) return await send(route);
      try {
        return await send(route);
      } on DioException catch (e) {
        if (cancelToken?.isCancelled == true || !_canRetrySearch(e)) rethrow;
        return await send(fallback);
      }
    } on DioException catch (e) {
      throw await NetworkErrorMapper.mapException(e);
    }
  }

  static bool _canRetrySearch(DioException error) => switch (error.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => true,
    DioExceptionType.badResponse =>
      const {502, 503, 504}.contains(error.response?.statusCode),
    _ => false,
  };

  /// Requests carrying the access token only reach the official API over ECH.
  BangumiAcceleration _route(Uri uri, bool requiresAuth) {
    if (!ApiEndpoints.bangumiPublicApiHosts.contains(uri.host)) {
      return BangumiAcceleration.direct;
    }
    return requiresAuth ? BangumiAcceleration.ech : BangumiAcceleration.current;
  }

  Map<String, dynamic> _headers({
    required BangumiAcceleration route,
    required bool requiresAuth,
    String? accessToken,
    required String method,
    required String path,
    Object? data,
  }) {
    final headers = <String, dynamic>{...bangumiHTTPHeader};
    final token =
        (accessToken ??
                GStorage.getSetting<String>(SettingsKeys.bangumiAccessToken))
            .trim();
    if (requiresAuth && route == BangumiAcceleration.ech && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    if (route == BangumiAcceleration.mirror &&
        _isProtectedMirrorPath(method, path)) {
      final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final body = data == null ? '' : jsonEncode(data);
      headers['X-AppId'] = bangumiMirrorCredentials['id'];
      headers['X-Timestamp'] = timestamp;
      headers['X-Signature'] = generateBangumiMirrorSearchSignature(
        method: method,
        path: path,
        body: body,
        timestamp: timestamp,
      );
    }
    return headers;
  }

  bool _isProtectedMirrorPath(String method, String path) {
    if (method == 'POST' && path == '/v0/search/subjects') {
      return true;
    }
    if (method != 'GET') {
      return false;
    }
    return path.startsWith('/p1/subjects/') && path.endsWith('/comments') ||
        path.startsWith('/p1/episodes/') && path.endsWith('/comments') ||
        path.startsWith('/p1/characters/') && path.endsWith('/comments');
  }
}
