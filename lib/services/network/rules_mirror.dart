import 'package:kazumi/services/network/acceleration_mode.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/utils/tv.dart';

enum RulesMirror implements AccelerationMode {
  ghProxy,
  ghfast,
  gitcode,
  direct;

  static RulesMirror get current =>
      // Map.[] accepts Object?. Keep a missing key from being read as null
      // instead of resolving the typed default on a fresh installation.
      values.asNameMap()[GStorage.getSetting<String>(SettingsKeys.rulesMirror)] ??
      (GStorage.getSetting(SettingsKeys.enableGitProxy) ? ghProxy : direct);

  @override
  String get label => switch (this) {
    ghProxy => 'gh-proxy',
    ghfast => 'ghfast',
    gitcode => 'GitCode',
    direct => '直连',
  };

  @override
  String get description => switch (this) {
    ghProxy => isTv ? '使用加密握手' : '默认镜像',
    ghfast => '备用镜像',
    gitcode => isTv ? '国内镜像（默认）' : '国内镜像',
    direct => '访问 GitHub',
  };
}
