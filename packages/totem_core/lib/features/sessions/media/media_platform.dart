import 'package:totem_core/features/permissions/platform_info.dart';

bool isNativeMobile(PlatformInfo platform) => switch (platform) {
  IosApp() || AndroidApp() => true,
  _ => false,
};

/// Desktop-class devices, including desktop browsers, where users pick
/// cameras and audio outputs from a device list.
bool usesMediaDevicePicker(PlatformInfo platform) => switch (platform) {
  IosApp() || AndroidApp() => false,
  WebPlatform(os: HostOs.ios || HostOs.android) => false,
  WebPlatform(os: HostOs.macos, hasTouchScreen: true) => false,
  WebPlatform() || OtherPlatform() => true,
};
