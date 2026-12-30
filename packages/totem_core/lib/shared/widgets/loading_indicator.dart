import 'package:material_ui/material_ui.dart';

class TotemLoadingIndicator extends StatelessWidget {
  const TotemLoadingIndicator({
    super.key,
    this.size = 36.0,
    this.color,
    this.semanticsLabel = 'Loading',
  });

  final Color? color;
  final double size;

  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SizedBox(
        height: size,
        width: size,
        child: CircularProgressIndicator.adaptive(
          strokeWidth: 1.5,
          valueColor: AlwaysStoppedAnimation<Color>(
            color ?? theme.colorScheme.primary,
          ),
          backgroundColor: switch (theme.platform) {
            TargetPlatform.iOS || TargetPlatform.macOS => color,
            _ => null,
          },
          semanticsLabel: semanticsLabel,
        ),
      ),
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: TotemLoadingIndicator());
  }
}
