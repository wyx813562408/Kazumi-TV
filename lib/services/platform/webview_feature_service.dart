import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview_platform_interface/flutter_inappwebview_platform_interface.dart';
import 'package:kazumi/utils/tv.dart';

class WebViewFeatureService {
  WebViewFeatureService._();

  static bool? _isDocumentStartScriptSupported;

  static Future<void> initialize() async {
    if (Platform.isAndroid) {
      try {
        _isDocumentStartScriptSupported = await PlatformWebViewFeature.static()
            .isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT);
      } catch (error) {
        if (!isTv) rethrow;
        // Some TV ROMs omit a system WebView. Keep non-WebView sources usable.
        _isDocumentStartScriptSupported = false;
        debugPrint('TV WebView feature check failed: $error');
      }
    }
  }

  static bool get isDocumentStartScriptSupported =>
      _isDocumentStartScriptSupported ?? false;
}
