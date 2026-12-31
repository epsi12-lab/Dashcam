import 'package:dashcam_core/dashcam_core.dart';
import 'package:test/test.dart';

/// Empreinte fictive de la seconde [s], dans la version [v] du fichier.
String sec(int s, [int v = 0]) => (s * 16 + v).toRadixString(16).padLeft(64, '0');

List<String> original() => [for (var s = 0; s < 10; s++) sec(s)];

void main() {
  group('localisation d\'une modification seconde par seconde', () {
    test('mêmes images : seul le conteneur a changé', () {
      final r = locateChange(stored: original(), computed: original())!;
      expect(r.change, ContentChange.containerOnly);
      expect(r.seconds, isEmpty);
      expect(r.reason, contains('métadonnées'));
    });

    test('quelques secondes changées : retouche localisée', () {
      final computed = original()
        ..[4] = sec(4, 1)
        ..[5] = sec(5, 1)
        ..[6] = sec(6, 1);
      final r = locateChange(stored: original(), computed: computed)!;
      expect(r.change, ContentChange.partial);
      expect(r.seconds, [4, 5, 6]);
      expect(r.reason, contains('de 4 s à 7 s'));
    });

    test('toutes les secondes changées : vidéo réencodée', () {
      final computed = [for (var s = 0; s < 10; s++) sec(s, 1)];
      final r = locateChange(stored: original(), computed: computed)!;
      expect(r.change, ContentChange.reencoded);
      expect(r.seconds, hasLength(10));
    });

    test('90 % des secondes changées suffisent à conclure au réencodage', () {
      // Réencodage de l'image, son copié : la dernière seconde ne contient
      // que la fin du son et reste identique.
      final stored = [for (var s = 0; s < 11; s++) sec(s)];
      final computed = [for (var s = 0; s < 10; s++) sec(s, 1), sec(10)];
      final r = locateChange(stored: stored, computed: computed)!;
      expect(r.change, ContentChange.reencoded);
    });

    test('début identique et fin absente : vidéo coupée', () {
      final r = locateChange(
        stored: original(),
        computed: original().sublist(0, 7),
      )!;
      expect(r.change, ContentChange.truncated);
      expect(r.seconds, [7, 8, 9]);
      expect(r.reason, contains('de 7 s à 10 s'));
    });

    test('sans empreintes par seconde, pas de localisation', () {
      expect(locateChange(stored: null, computed: original()), isNull);
      expect(locateChange(stored: original(), computed: null), isNull);
    });

    test('les plages de secondes sont regroupées', () {
      expect(formatSeconds([9, 4, 5, 6]), 'de 4 s à 7 s et de 9 s à 10 s');
      expect(formatSeconds([2]), 'de 2 s à 3 s');
    });
  });

  test('le verdict « Modifié » porte la localisation', () {
    const device = '3f2a9c1e-7b4d-4e8a-9f10-2c6b8d4e5a71';
    final start = DateTime.utc(2027, 1, 5, 8);
    final storedHash = 'a' * 64;
    final results = verifySegments(
      provided: [
        ProvidedSegment(
          fileName: SegmentName(deviceId: device, seq: 1).fileName,
          computedHash: 'b' * 64,
          computedSecondHashes: original()..[3] = sec(3, 1),
        ),
      ],
      stored: [
        StoredFingerprint(
          deviceId: device,
          seq: 1,
          segmentHash: storedHash,
          prevHash: null,
          startedAt: start,
          endedAt: start.add(const Duration(seconds: 10)),
          receivedAt: start.add(const Duration(seconds: 12)),
          frozen: false,
          secondHashes: original(),
        ),
      ],
    );
    expect(results.single.verdict, Verdict.modified);
    expect(results.single.change, ContentChange.partial);
    expect(results.single.changedSeconds, [3]);
  });
}
