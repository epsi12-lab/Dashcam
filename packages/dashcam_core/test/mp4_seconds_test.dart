import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dashcam_core/dashcam_core.dart';
import 'package:test/test.dart';

/// Boîte MP4 : taille, type, contenu.
List<int> _box(String type, List<int> content) {
  final header = ByteData(8)..setUint32(0, 8 + content.length);
  return [...header.buffer.asUint8List(0, 4), ...ascii.encode(type), ...content];
}

List<int> _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();

/// Fichier MP4 minimal : une piste son puis une piste vidéo, chacune à
/// 10 échantillons par seconde et un échantillon par bloc.
Uint8List _mp4(
  List<List<int>> video, {
  List<List<int>>? audio,
  String title = 'origine',
}) {
  const timescale = 1000;
  const delta = 100;
  final sound = audio ?? _sound();
  final ftyp = _box('ftyp', ascii.encode('isom0000'));
  final mdat = _box('mdat', [for (final s in [...sound, ...video]) ...s]);

  var offset = ftyp.length + 8;
  List<int> offsetsOf(List<List<int>> samples) => [
    for (final s in samples) (offset += s.length) - s.length,
  ];
  final soundOffsets = offsetsOf(sound);
  final videoOffsets = offsetsOf(video);

  List<int> track(String handler, List<List<int>> samples, List<int> offsets) =>
      _box('trak', [
        ..._box('mdia', [
          ..._box('mdhd', [..._u32(0), ..._u32(0), ..._u32(0), ..._u32(timescale), ..._u32(0)]),
          ..._box('hdlr', [..._u32(0), ..._u32(0), ...ascii.encode(handler)]),
          ..._box('minf', [
            ..._box('stbl', [
              ..._box('stts', [..._u32(0), ..._u32(1), ..._u32(samples.length), ..._u32(delta)]),
              ..._box('stsc', [..._u32(0), ..._u32(1), ..._u32(1), ..._u32(1), ..._u32(1)]),
              ..._box('stsz', [
                ..._u32(0), ..._u32(0), ..._u32(samples.length),
                for (final s in samples) ..._u32(s.length),
              ]),
              ..._box('stco', [
                ..._u32(0), ..._u32(offsets.length),
                for (final o in offsets) ..._u32(o),
              ]),
            ]),
          ]),
        ]),
      ]);

  final moov = _box('moov', [
    ..._box('udta', ascii.encode(title)),
    ...track('soun', sound, soundOffsets),
    ...track('vide', video, videoOffsets),
  ]);
  return Uint8List.fromList([...ftyp, ...mdat, ...moov]);
}

/// 30 paquets de son de 8 octets : 3 secondes.
List<List<int>> _sound() => [
  for (var i = 0; i < 30; i++) List.filled(8, 200 - i),
];

/// 30 images de 50 octets, toutes différentes : 3 secondes de vidéo.
List<List<int>> _frames() => [
  for (var i = 0; i < 30; i++) List.filled(50, i),
];

String _sha(List<List<int>> parts) =>
    sha256.convert([for (final p in parts) ...p]).toString();

void main() {
  group('empreintes par seconde', () {
    test('une empreinte par seconde, calculée sur les images de cette seconde', () {
      final frames = _frames();
      final sound = _sound();
      final hashes = secondHashesOfMp4(_mp4(frames))!;
      expect(hashes, hasLength(3));
      // Son puis image de la seconde, dans l'ordre des pistes.
      expect(hashes[0], _sha([...sound.sublist(0, 10), ...frames.sublist(0, 10)]));
      expect(hashes[2], _sha([...sound.sublist(20, 30), ...frames.sublist(20, 30)]));
    });

    test('une image retouchée ne change que sa seconde', () {
      final original = secondHashesOfMp4(_mp4(_frames()))!;
      final frames = _frames()..[15] = List.filled(50, 99);
      final edited = secondHashesOfMp4(_mp4(frames))!;
      expect(edited[0], original[0]);
      expect(edited[1], isNot(original[1]));
      expect(edited[2], original[2]);
    });

    test('un son retouché change aussi sa seconde', () {
      final original = secondHashesOfMp4(_mp4(_frames()))!;
      final sound = _sound()..[25] = List.filled(8, 0);
      final edited = secondHashesOfMp4(_mp4(_frames(), audio: sound))!;
      expect(edited.sublist(0, 2), original.sublist(0, 2));
      expect(edited[2], isNot(original[2]));
    });

    test('des métadonnées changées laissent les secondes intactes', () {
      final a = _mp4(_frames());
      final b = _mp4(_frames(), title: 'retouche');
      expect(sha256.convert(a), isNot(sha256.convert(b)));
      expect(secondHashesOfMp4(b), secondHashesOfMp4(a));
    });

    test('segmentDigests renvoie aussi l\'empreinte du fichier entier', () {
      final bytes = _mp4(_frames());
      final digests = segmentDigests(bytes);
      expect(digests.fileHash, sha256.convert(bytes).toString());
      expect(digests.secondHashes, hasLength(3));
    });

    test('un fichier qui n\'est pas un MP4 donne null', () {
      expect(secondHashesOfMp4(Uint8List.fromList(utf8.encode('pas une vidéo'))), isNull);
      expect(secondHashesOfMp4(Uint8List(0)), isNull);
    });

    test('un fichier tronqué donne null au lieu d\'une erreur', () {
      final bytes = _mp4(_frames());
      expect(secondHashesOfMp4(Uint8List.sublistView(bytes, 0, 200)), isNull);
    });
  });
}
