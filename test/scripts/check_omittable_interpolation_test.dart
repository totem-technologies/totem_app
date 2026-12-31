import 'dart:io';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../scripts/check_omittable_interpolation.dart';

void main() {
  test('flags an interpolated Omittable, not its value', () async {
    final dir = Directory('.dart_tool/check_omittable_interpolation_test')
      ..createSync(recursive: true);
    addTearDown(() => dir.deleteSync(recursive: true));
    final sample = File('${dir.path}/sample.dart')
      ..writeAsStringSync('''
class Omittable<T> {
  const Omittable(this.value);
  final T value;
}

const name = Omittable<String?>('Ada');
final wrong = 'with \${name}';
final right = 'with \${name.value}';
''');
    File('${dir.path}/unrelated.dart').writeAsStringSync('''
class Omittable<T> {
  const Omittable(this.value);
  final T value;
}
const ignored = Omittable<String?>('Ada');
final wrong = 'with \${ignored}';
''');

    final found = await findOmittableInterpolations(
      [dir.path],
      files: [sample.path],
    );

    check(found).length.equals(1);
    check(found.single).endsWith('sample.dart:7: name');
  });

  test('detects imported and inferred Omittable interpolations only', () async {
    final dir = Directory('.dart_tool/check_omittable_interpolation_test')
      ..createSync(recursive: true);
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/omittable.dart').writeAsStringSync('''
class Omittable<T> {
  const Omittable(this.value);
  final T value;
}
''');
    final sample = File('${dir.path}/sample.dart')
      ..writeAsStringSync('''
import 'omittable.dart';

const name = Omittable<String?>('Ada');
const inferredName = name;
final plain = 'Ada';
final bad = '\${name}';
final inferredBad = '\${inferredName}';
final good = '\${name.value}';
final ordinary = 'Hello \${plain}!';
final raw = r'\${name}';
// '\${name}' is only a comment.
final propertyName = '\${name.value}';
''');

    final found = await findOmittableInterpolations(
      [dir.path],
      files: [sample.path],
    );

    check(found).length.equals(2);
    check(
      found.map((entry) => entry.split(': ').last).toList(),
    ).deepEquals(['name', 'inferredName']);
  });
}
