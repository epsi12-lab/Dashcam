import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Empreintes d'un segment : le fichier entier, et le contenu de chaque
/// seconde (image et son).
typedef SegmentDigests = ({String fileHash, List<String>? secondHashes});

/// Calcule l'empreinte du fichier et celles de chaque seconde.
SegmentDigests segmentDigests(Uint8List bytes) => (
  fileHash: sha256.convert(bytes).toString(),
  secondHashes: secondHashesOfMp4(bytes),
);

/// Empreinte SHA-256 du contenu de chaque seconde d'un fichier MP4.
///
/// Le fichier n'est pas décodé : la table des échantillons du conteneur
/// (ISO/IEC 14496-12) donne la position, la taille et l'horodatage de chaque
/// échantillon compressé (une image, ou un paquet de son). Les échantillons
/// de toutes les pistes sont regroupés par seconde, selon leur heure de
/// décodage, et les octets de chaque groupe sont hachés, piste après piste.
///
/// Une seconde change donc si son image ou son son change. Les métadonnées
/// du conteneur restent couvertes par l'empreinte du fichier entier.
/// Renvoie `null` si le fichier n'est pas un MP4 lisible.
List<String>? secondHashesOfMp4(Uint8List bytes) {
  try {
    return _Mp4(bytes)._secondHashes();
  } on FormatException {
    return null;
  } on RangeError {
    return null;
  } on StateError {
    return null;
  }
}

class _Mp4 {
  _Mp4(this.b) : d = ByteData.sublistView(b);

  final Uint8List b;
  final ByteData d;

  int _u32(int at) => d.getUint32(at);
  // Pas de getUint64 : il n'existe pas dans les navigateurs, où tourne le
  // décodeur. Deux mots de 32 bits suffisent jusqu'à 2^53 octets.
  int _u64(int at) => _u32(at) * 0x100000000 + _u32(at + 4);

  /// Boîtes contenues entre [start] et [end] : type, début et fin du contenu.
  Iterable<({String type, int start, int end})> _boxes(int start, int end) sync* {
    var i = start;
    while (i + 8 <= end) {
      var size = _u32(i);
      final type = String.fromCharCodes(b, i + 4, i + 8);
      var header = 8;
      if (size == 1) {
        size = _u64(i + 8);
        header = 16;
      } else if (size == 0) {
        size = end - i;
      }
      if (size < header || i + size > end) {
        throw const FormatException('boîte MP4 incohérente');
      }
      yield (type: type, start: i + header, end: i + size);
      i += size;
    }
  }

  ({int start, int end})? _child(({int start, int end}) parent, String type) {
    for (final box in _boxes(parent.start, parent.end)) {
      if (box.type == type) return (start: box.start, end: box.end);
    }
    return null;
  }

  ({int start, int end}) _need(({int start, int end})? box) =>
      box ?? (throw const FormatException('boîte MP4 manquante'));

  List<String>? _secondHashes() {
    final moov = _child((start: 0, end: b.length), 'moov');
    if (moov == null) return null;
    final perSecond = <int, List<Uint8List>>{};
    var tracks = 0;
    for (final trak in _boxes(moov.start, moov.end)) {
      if (trak.type != 'trak') continue;
      final mdia = _need(_child((start: trak.start, end: trak.end), 'mdia'));
      _addTrack(mdia, perSecond);
      tracks++;
    }
    if (tracks == 0) return null;
    if (perSecond.isEmpty) return const [];

    final last = perSecond.keys.reduce((a, c) => a > c ? a : c);
    return [
      for (var s = 0; s <= last; s++) _hashAll(perSecond[s] ?? const []),
    ];
  }

  /// Ajoute les échantillons d'une piste au groupe de leur seconde.
  void _addTrack(
    ({int start, int end}) mdia,
    Map<int, List<Uint8List>> perSecond,
  ) {
    // mdhd : l'échelle de temps suit les dates, sur 4 ou 8 octets selon la version.
    final mdhd = _need(_child(mdia, 'mdhd'));
    final timescale = _u32(mdhd.start + (b[mdhd.start] == 1 ? 20 : 12));
    if (timescale == 0) throw const FormatException('échelle de temps nulle');

    final stbl = _need(_child(_need(_child(mdia, 'minf')), 'stbl'));

    // Taille de chaque échantillon.
    final stsz = _need(_child(stbl, 'stsz'));
    final fixedSize = _u32(stsz.start + 4);
    final count = _u32(stsz.start + 8);
    final sizes = [
      for (var k = 0; k < count; k++)
        fixedSize != 0 ? fixedSize : _u32(stsz.start + 12 + 4 * k),
    ];

    // Position de chaque bloc d'échantillons (chunk), sur 32 ou 64 bits.
    final stco = _child(stbl, 'stco');
    final co64 = stco == null ? _need(_child(stbl, 'co64')) : null;
    final chunks = stco ?? co64!;
    final chunkCount = _u32(chunks.start + 4);
    final chunkOffsets = [
      for (var k = 0; k < chunkCount; k++)
        stco != null
            ? _u32(chunks.start + 8 + 4 * k)
            : _u64(chunks.start + 8 + 8 * k),
    ];

    // Nombre d'échantillons par bloc, par plages de blocs.
    final stsc = _need(_child(stbl, 'stsc'));
    final runs = [
      for (var k = 0; k < _u32(stsc.start + 4); k++)
        (
          firstChunk: _u32(stsc.start + 8 + 12 * k),
          perChunk: _u32(stsc.start + 12 + 12 * k),
        ),
    ];
    if (runs.isEmpty) throw const FormatException('table stsc vide');

    // Durée de chaque échantillon, en unités de l'échelle de temps.
    final stts = _need(_child(stbl, 'stts'));
    final deltas = <int>[];
    for (var k = 0; k < _u32(stts.start + 4); k++) {
      final n = _u32(stts.start + 8 + 8 * k);
      final delta = _u32(stts.start + 12 + 8 * k);
      if (deltas.length + n > count) {
        throw const FormatException('table stts trop longue');
      }
      deltas.addAll(List.filled(n, delta));
    }
    if (deltas.length != count) throw const FormatException('table stts incomplète');

    // Rangement de chaque échantillon dans le groupe de sa seconde.
    var sample = 0;
    var time = 0;
    var run = 0;
    for (var chunk = 1; chunk <= chunkOffsets.length && sample < count; chunk++) {
      while (run + 1 < runs.length && runs[run + 1].firstChunk <= chunk) {
        run++;
      }
      var offset = chunkOffsets[chunk - 1];
      for (var k = 0; k < runs[run].perChunk && sample < count; k++) {
        final size = sizes[sample];
        if (offset + size > b.length) {
          throw const FormatException('échantillon hors du fichier');
        }
        (perSecond[time ~/ timescale] ??= []).add(
          Uint8List.sublistView(b, offset, offset + size),
        );
        offset += size;
        time += deltas[sample];
        sample++;
      }
    }
    if (sample != count) throw const FormatException('échantillons manquants');
  }

  static String _hashAll(List<Uint8List> parts) {
    final out = _DigestSink();
    final input = sha256.startChunkedConversion(out);
    for (final part in parts) {
      input.add(part);
    }
    input.close();
    return out.value.toString();
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
