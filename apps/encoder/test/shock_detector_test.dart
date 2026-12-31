import 'package:dashcam_encoder/shock_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EF-E13 : sauvegarde automatique en cas de choc', () {
    late List<DateTime> shocks;
    late ShockDetector detector;
    final t0 = DateTime.utc(2027, 1, 5, 8, 30);

    setUp(() {
      shocks = [];
      detector = ShockDetector(onShock: shocks.add);
    });

    test('une secousse sous le seuil ne déclenche rien', () {
      expect(detector.add(12, 8, 5, t0), isFalse);
      expect(shocks, isEmpty);
    });

    test('la norme combine les trois axes', () {
      // 15, 15 et 10 : chaque axe est sous le seuil, la norme (23,5) aussi.
      expect(detector.add(15, 15, 10, t0), isFalse);
      // 18, 18 et 5 : la norme vaut 25,9, au-dessus du seuil.
      expect(detector.add(18, 18, 5, t0), isTrue);
      expect(shocks, [t0]);
    });

    test('les pics rapprochés ne comptent qu\'une fois', () {
      detector.add(30, 0, 0, t0);
      final soon = t0.add(const Duration(seconds: 5));
      expect(detector.add(0, 40, 0, soon), isFalse);
      expect(shocks, hasLength(1));
    });

    test('un nouveau choc après le délai est détecté', () {
      detector.add(30, 0, 0, t0);
      final later = t0.add(const Duration(seconds: 31));
      expect(detector.add(0, 0, -30, later), isTrue);
      expect(shocks, [t0, later]);
    });
  });
}
