import 'patterns.dart';

/// Empreinte d'un segment vidéo, telle qu'envoyée par l'encodeur.
///
/// Les règles de validation reprennent celles de la table `fingerprints` :
/// une donnée invalide est ainsi détectée ici, avant tout envoi.
class Fingerprint {
  Fingerprint({
    required this.deviceId,
    required this.seq,
    required this.segmentHash,
    required this.prevHash,
    required this.startedAt,
    required this.endedAt,
    this.secondHashes,
  }) {
    if (!uuidPattern.hasMatch(deviceId)) {
      throw ArgumentError.value(deviceId, 'deviceId', 'uuid en minuscules attendu');
    }
    if (seq < 1) {
      throw ArgumentError.value(seq, 'seq', 'doit être supérieur ou égal à 1');
    }
    if (!sha256HexPattern.hasMatch(segmentHash)) {
      throw ArgumentError.value(segmentHash, 'segmentHash', 'SHA-256 hexadécimal minuscule attendu');
    }
    final prev = prevHash;
    if (prev != null && !sha256HexPattern.hasMatch(prev)) {
      throw ArgumentError.value(prev, 'prevHash', 'SHA-256 hexadécimal minuscule attendu');
    }
    if ((seq == 1) != (prev == null)) {
      throw ArgumentError('Seul le segment 1 est sans hash précédent (seq = $seq)');
    }
    if (!endedAt.isAfter(startedAt)) {
      throw ArgumentError('endedAt doit être postérieure à startedAt');
    }
    final seconds = secondHashes;
    if (seconds != null &&
        (seconds.length > maxSecondHashes ||
            !seconds.every(sha256HexPattern.hasMatch))) {
      throw ArgumentError.value(
        seconds,
        'secondHashes',
        'au plus $maxSecondHashes SHA-256 hexadécimaux minuscules attendus',
      );
    }
  }

  /// Nombre maximal d'empreintes par seconde, comme dans la base.
  static const maxSecondHashes = 60;

  /// Premier segment d'un appareil : numéro 1, sans hash précédent.
  factory Fingerprint.first({
    required String deviceId,
    required String segmentHash,
    required DateTime startedAt,
    required DateTime endedAt,
    List<String>? secondHashes,
  }) =>
      Fingerprint(
        deviceId: deviceId,
        seq: 1,
        segmentHash: segmentHash,
        prevHash: null,
        startedAt: startedAt,
        endedAt: endedAt,
        secondHashes: secondHashes,
      );

  /// Reconstruit une empreinte à partir du format d'envoi, utilisé par la file
  /// d'attente locale.
  factory Fingerprint.fromInsertJson(Map<String, Object?> json) => Fingerprint(
        deviceId: json['device_id'] as String,
        seq: json['seq'] as int,
        segmentHash: json['segment_hash'] as String,
        prevHash: json['prev_hash'] as String?,
        startedAt: DateTime.parse(json['started_at'] as String),
        endedAt: DateTime.parse(json['ended_at'] as String),
        secondHashes: (json['second_hashes'] as List?)?.cast<String>(),
      );

  final String deviceId;
  final int seq;
  final String segmentHash;
  final String? prevHash;
  final DateTime startedAt;
  final DateTime endedAt;

  /// Empreinte du contenu de chaque seconde (image et son), ou `null` si le fichier
  /// n'a pas pu être lu comme un MP4. Sert à localiser une modification.
  final List<String>? secondHashes;

  /// Segment suivant de la chaîne : numéro incrémenté, hash précédent égal au
  /// hash de ce segment.
  Fingerprint next({
    required String segmentHash,
    required DateTime startedAt,
    required DateTime endedAt,
    List<String>? secondHashes,
  }) =>
      Fingerprint(
        deviceId: deviceId,
        seq: seq + 1,
        segmentHash: segmentHash,
        prevHash: this.segmentHash,
        startedAt: startedAt,
        endedAt: endedAt,
        secondHashes: secondHashes,
      );

  /// Format d'envoi à Supabase : uniquement les colonnes autorisées, avec des
  /// heures exprimées en UTC. Les empreintes par seconde ne sont envoyées que
  /// si elles existent.
  Map<String, Object?> toInsertJson() => {
        'device_id': deviceId,
        'seq': seq,
        'segment_hash': segmentHash,
        'prev_hash': prevHash,
        'started_at': startedAt.toUtc().toIso8601String(),
        'ended_at': endedAt.toUtc().toIso8601String(),
        if (secondHashes != null) 'second_hashes': secondHashes,
      };
}