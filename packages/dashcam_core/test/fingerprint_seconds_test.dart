import 'package:dashcam_core/dashcam_core.dart';
import 'package:test/test.dart';

const device = '3f2a9c1e-7b4d-4e8a-9f10-2c6b8d4e5a71';
final start = DateTime.utc(2027, 1, 5, 8);
final seconds = [for (var s = 0; s < 10; s++) s.toRadixString(16).padLeft(64, '0')];

Fingerprint withSeconds(List<String>? s) => Fingerprint.first(
  deviceId: device,
  segmentHash: 'a' * 64,
  startedAt: start,
  endedAt: start.add(const Duration(seconds: 10)),
  secondHashes: s,
);

void main() {
  group('empreintes par seconde dans l\'empreinte envoyée', () {
    test('elles sont envoyées et relues à l\'identique', () {
      final json = withSeconds(seconds).toInsertJson();
      expect(json['second_hashes'], seconds);
      expect(Fingerprint.fromInsertJson(json).secondHashes, seconds);
    });

    test('absentes, la colonne n\'est pas envoyée', () {
      expect(withSeconds(null).toInsertJson().containsKey('second_hashes'), isFalse);
    });

    test('elles se transmettent au segment suivant', () {
      final next = withSeconds(seconds).next(
        segmentHash: 'b' * 64,
        startedAt: start.add(const Duration(seconds: 10)),
        endedAt: start.add(const Duration(seconds: 20)),
        secondHashes: seconds,
      );
      expect(next.secondHashes, seconds);
    });

    test('un format invalide est refusé avant l\'envoi', () {
      expect(() => withSeconds(['pas un hash']), throwsArgumentError);
      expect(
        () => withSeconds(List.filled(Fingerprint.maxSecondHashes + 1, 'a' * 64)),
        throwsArgumentError,
      );
    });
  });
}
