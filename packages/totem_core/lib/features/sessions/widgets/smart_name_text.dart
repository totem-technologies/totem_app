import 'package:material_ui/material_ui.dart';

class SmartNameText extends StatelessWidget {
  const SmartNameText({
    required this.name,
    required this.style,
    this.abbreviationThreshold = 10.0,
    this.textAlign = TextAlign.center,
    super.key,
  });
  final String name;
  final TextStyle? style;
  final double abbreviationThreshold;
  final TextAlign textAlign;

  static String normalizeName(String name) => name.trim();

  static String abbreviateName(String input) {
    final parts = input.trim().split(RegExp(r'\s+'));
    if (parts.length <= 1) return input;
    final firstChar = parts.last.characters.firstOrNull ?? '';
    return '${parts.first} ${firstChar.toUpperCase()}.';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fullName = name;
        final abbreviatedName = abbreviateName(fullName);

        final fullFits = _doesTextFit(
          text: fullName,
          style: (style ?? const TextStyle()).copyWith(
            fontSize: abbreviationThreshold,
          ),
          maxWidth: constraints.maxWidth,
          minFontSize: abbreviationThreshold,
        );

        final textToShow = fullFits ? fullName : abbreviatedName;

        return Text(
          normalizeName(textToShow),
          textAlign: textAlign,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }

  // Logic to measure text
  bool _doesTextFit({
    required String text,
    required TextStyle style,
    required double maxWidth,
    required double minFontSize,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    );
    try {
      textPainter.layout(minWidth: 0, maxWidth: double.infinity);
      return !textPainter.didExceedMaxLines &&
          textPainter.size.width <= maxWidth;
    } finally {
      textPainter.dispose();
    }
  }
}
