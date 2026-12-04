import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:totem_core/core/config/theme.dart';

extension TotemWidgetTester on WidgetTester {
  Future<void> pumpTotemWidget({
    Widget? home,
    RouterConfig<Object>? routerConfig,
    List<Override> overrides = const [],
    ProviderContainer? providerContainer,
    bool withProviderScope = false,
    bool withScaffold = false,
    bool withScaffoldMessenger = false,
    Size? screenSize,
    double? textScaleFactor,
    TargetPlatform? platform,
    ThemeData? theme,
  }) async {
    assert(
      (home == null) != (routerConfig == null),
      'Provide exactly one of home or routerConfig.',
    );
    assert(
      textScaleFactor == null || textScaleFactor > 0,
      'Text scale must be positive.',
    );

    if (screenSize != null) {
      view
        ..physicalSize = screenSize
        ..devicePixelRatio = 1.0;
      addTearDown(() {
        view
          ..resetPhysicalSize()
          ..resetDevicePixelRatio();
      });
    }
    if (platform != null) {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = previousPlatform);
    }

    final appTheme = theme ?? AppTheme.lightTheme;
    Widget buildContent(Widget child) {
      var content = child;
      if (withScaffold) content = Scaffold(body: content);
      if (withScaffoldMessenger) content = ScaffoldMessenger(child: content);
      return content;
    }

    Widget buildAppChild(BuildContext context, Widget? child) {
      var content = buildContent(child ?? const SizedBox.shrink());
      if (textScaleFactor case final scale?) {
        content = MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: content,
        );
      }
      return content;
    }

    assert(
      providerContainer == null || overrides.isEmpty,
      'Pass overrides to either the container or the host, not both.',
    );

    final app = routerConfig == null
        ? MaterialApp(
            theme: platform == null
                ? appTheme
                : appTheme.copyWith(platform: platform),
            home: home,
            builder: buildAppChild,
          )
        : MaterialApp.router(
            theme: platform == null
                ? appTheme
                : appTheme.copyWith(platform: platform),
            routerConfig: routerConfig,
            builder: buildAppChild,
          );

    final hostedApp = providerContainer != null
        ? UncontrolledProviderScope(container: providerContainer, child: app)
        : withProviderScope || overrides.isNotEmpty
        ? ProviderScope(overrides: overrides, child: app)
        : app;

    await pumpWidget(hostedApp);
  }
}

Future<T> runWithTestPlatform<T>(
  TargetPlatform platform,
  Future<T> Function() body,
) async {
  final previousPlatform = debugDefaultTargetPlatformOverride;
  debugDefaultTargetPlatformOverride = platform;
  try {
    return await body();
  } finally {
    debugDefaultTargetPlatformOverride = previousPlatform;
  }
}

Future<void> unmountTestWidget(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}
