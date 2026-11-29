import 'package:connect/features/academics/data/academics_models.dart';
import 'package:flutter_test/flutter_test.dart';

Course c(int units, String? grade) => Course(
      code: 'TST 101',
      title: 'Test',
      units: units,
      semester: 'first',
      session: '2025/2026',
      grade: grade,
    );

void main() {
  test('weighted GPA on 5-point scale', () {
    final r = computeGpa([c(3, 'A'), c(2, 'C')])!;
    // (5*3 + 3*2) / 5 = 4.2
    expect(r.gpa, closeTo(4.2, 0.001));
    expect(r.units, 5);
  });

  test('ungraded courses are ignored; none graded gives null', () {
    expect(computeGpa([c(3, null)]), isNull);
    expect(computeGpa([c(3, 'B'), c(4, null)])!.units, 3);
  });

  test('degree class boundaries', () {
    expect(degreeClass(4.5), 'First Class');
    expect(degreeClass(3.49), 'Second Class Lower');
  });
}
