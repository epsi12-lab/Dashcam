import 'package:dashcam_encoder/export_period.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EF-E14 : export sur une période libre', () {
    final day = DateTime(2027, 1, 5);

    test('une période simple est convertie en UTC', () {
      final r = exportPeriod(
        day,
        fromHour: 8,
        fromMinute: 30,
        toHour: 8,
        toMinute: 45,
      );
      expect(r.error, isNull);
      expect(r.period!.start, DateTime(2027, 1, 5, 8, 30).toUtc());
      expect(r.period!.end, DateTime(2027, 1, 5, 8, 45).toUtc());
    });

    test('une fin plus tôt que le début désigne le lendemain', () {
      final r = exportPeriod(
        day,
        fromHour: 23,
        fromMinute: 50,
        toHour: 0,
        toMinute: 10,
      );
      final period = r.period!;
      expect(
        period.end.difference(period.start),
        const Duration(minutes: 20),
      );
    });

    test('un début égal à la fin est refusé', () {
      final r = exportPeriod(
        day,
        fromHour: 9,
        fromMinute: 0,
        toHour: 9,
        toMinute: 0,
      );
      expect(r.period, isNull);
      expect(r.error, contains('identiques'));
    });

    test('une heure est acceptée, au-delà la période est refusée', () {
      final hour = exportPeriod(
        day,
        fromHour: 9,
        fromMinute: 0,
        toHour: 10,
        toMinute: 0,
      );
      expect(hour.period, isNotNull);
      final more = exportPeriod(
        day,
        fromHour: 9,
        fromMinute: 0,
        toHour: 10,
        toMinute: 1,
      );
      expect(more.period, isNull);
      expect(more.error, contains('heure'));
    });
  });
}
