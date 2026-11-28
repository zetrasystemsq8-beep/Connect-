import 'package:connect/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('full name needs two words', () {
    expect(Validators.fullName('Ada'), isNotNull);
    expect(Validators.fullName('Ada Obi'), isNull);
  });

  test('matric accepts any non-empty value', () {
    expect(Validators.matric(''), isNotNull);
    expect(Validators.matric('ANY/FORMAT/123'), isNull);
  });

  test('phone, email, password, session', () {
    expect(Validators.phone('0803 123 4567'), isNull);
    expect(Validators.phone('123'), isNotNull);
    expect(Validators.email('a@b.co'), isNull);
    expect(Validators.email('nope'), isNotNull);
    expect(Validators.password('1234567'), isNotNull);
    expect(Validators.password('12345678'), isNull);
    expect(Validators.session('2025/2026'), isNull);
    expect(Validators.session('2025-2026'), isNotNull);
  });
}
