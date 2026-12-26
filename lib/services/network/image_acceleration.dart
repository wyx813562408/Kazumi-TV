import 'package:kazumi/services/network/acceleration_mode.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/utils/tv.dart';

enum ImageAcceleration implements AccelerationMode {
  automatic,
  direct,
  ech,
  mirror;

  static const options = isTv ? values : [direct, ech, mirror];

  static ImageAcceleration get current =>
      options.asNameMap()[GStorage.getSetting(
        SettingsKeys.imageAcceleration,
      )] ??
      (isTv ? automatic : ech);

  @override
  String get label => switch (this) {
    automatic => '自动换线',
    direct => '直连',
    ech => 'ECH',
    mirror => '镜像',
  };

  @override
  String get description => switch (this) {
    automatic => '直连失败时尝试图片镜像和 ECH',
    direct => '加载原始图片',
    ech => '加密握手（推荐）',
    mirror => '使用图片镜像',
  };
}
