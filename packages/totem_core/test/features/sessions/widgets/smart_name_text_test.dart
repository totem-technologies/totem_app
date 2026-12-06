import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/widgets/smart_name_text.dart';

void main() {
  Future<void> pumpName(
    WidgetTester tester,
    String name, {
    double width = 300,
    double threshold = 10,
    TextStyle? style = const TextStyle(fontFamily: 'Ahem', fontSize: 16),
  }) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: width,
          child: SmartNameText(
            name: name,
            style: style,
            abbreviationThreshold: threshold,
          ),
        ),
      ),
    ),
  );

  String renderedName(WidgetTester tester) =>
      tester.widget<Text>(find.byType(Text)).data!;

  test('abbreviates repeated whitespace and leaves single names intact', () {
    check(
      SmartNameText.abbreviateName('  Bruno  Oliveira  silva  '),
    ).equals('Bruno S.');
    check(SmartNameText.abbreviateName('Madonna')).equals('Madonna');
  });

  test('uses a complete Unicode grapheme for the last-name initial', () {
    check(
      SmartNameText.abbreviateName('Family 👨‍👩‍👧‍👦'),
    ).equals('Family 👨‍👩‍👧‍👦.');
    check(SmartNameText.abbreviateName('🎉 🎊 🎈')).equals('🎉 🎈.');
  });

  testWidgets('re-evaluates abbreviation when width or threshold changes', (
    tester,
  ) async {
    await pumpName(tester, 'John Smith', width: 100);
    check(renderedName(tester)).equals('John Smith');
    check(
      tester.widget<Text>(find.byType(Text)).textAlign,
    ).equals(TextAlign.center);

    await pumpName(tester, 'John Smith', width: 99);
    check(renderedName(tester)).equals('John S.');

    await pumpName(tester, 'John Smith', width: 100, threshold: 20);
    check(renderedName(tester)).equals('John S.');

    await pumpName(tester, 'John Smith', width: 100, threshold: 10);
    check(renderedName(tester)).equals('John Smith');

    await pumpName(tester, '  John Smith  ', width: 300, style: null);
    check(renderedName(tester)).equals('John Smith');
    check(tester.widget<Text>(find.byType(Text)).style).isNull();
  });

  testWidgets('keeps single-word names intact at narrow widths', (
    tester,
  ) async {
    await pumpName(tester, 'Madonna', width: 10);
    check(renderedName(tester)).equals('Madonna');
  });
}
