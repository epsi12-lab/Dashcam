import 'segment_name.dart';
import 'stored_fingerprint.dart';

/// Verdict rendu pour un fichier fourni.
enum Verdict { authentic, modified, unknown, inconsistent }

/// Alertes qui complètent le verdict sans le modifier.
enum Alert { lateDelivery, missingPrevious }

/// Nature d'une modification, quand les empreintes par seconde permettent
/// de la localiser.
enum ContentChange {
  /// Image et son identiques seconde par seconde : seul le conteneur a changé
  /// (métadonnées, remuxage).
  containerOnly,

  /// Certaines secondes seulement ont changé, en image ou en son :
  /// retouche localisée.
  partial,

  /// Début identique, mais la vidéo a été coupée.
  truncated,

  /// Toutes les secondes ont changé : vidéo réencodée ou remplacée.
  reencoded,
}

/// Fichier remis par le conducteur, avec le hash recalculé par le décodeur.
class ProvidedSegment {
  const ProvidedSegment({
    required this.fileName,
    required this.computedHash,
    this.computedSecondHashes,
  });

  final String fileName;
  final String computedHash;

  /// Empreintes par seconde recalculées, ou `null` si le fichier n'a pas pu
  /// être lu comme un MP4.
  final List<String>? computedSecondHashes;
}

/// Résultat de la vérification d'un fichier.
class SegmentResult {
  const SegmentResult({
    required this.fileName,
    required this.verdict,
    required this.reason,
    this.alerts = const {},
    this.startedAt,
    this.endedAt,
    this.change,
    this.changedSeconds = const [],
  });

  final String fileName;
  final Verdict verdict;

  /// Nature de la modification, pour un fichier « Modifié » dont les
  /// empreintes par seconde sont connues ; `null` sinon.
  final ContentChange? change;

  /// Secondes modifiées ou manquantes, comptées depuis le début du segment.
  final List<int> changedSeconds;
  final Set<Alert> alerts;

  /// Explication lisible du verdict, destinée à l'assureur.
  final String reason;

  /// Période filmée, d'après l'empreinte enregistrée.
  /// Vaut `null` lorsqu'aucune empreinte n'a été trouvée pour ce fichier.
  final DateTime? startedAt;
  final DateTime? endedAt;
}

/// Vérifie les fichiers fournis par rapport aux empreintes enregistrées.
///
/// Fonction pure, sans accès au réseau ni aux fichiers. Les résultats sont
/// renvoyés dans l'ordre des fichiers fournis.
List<SegmentResult> verifySegments({
  required List<ProvidedSegment> provided,
  required List<StoredFingerprint> stored,
  Duration segmentDuration = const Duration(seconds: 10),
  Duration tolerance = const Duration(seconds: 1),
}) {
  // 1. Empreintes enregistrées, rangées par appareil puis par numéro.
  final storedIndex = <String, Map<int, StoredFingerprint>>{};
  for (final s in stored) {
    (storedIndex[s.deviceId] ??= {})[s.seq] = s;
  }

  // 2. Délai médian de chaque appareil, qui représente son décalage habituel.
  final medianDelay = {
    for (final entry in storedIndex.entries)
      entry.key: _median(entry.value.values.map((s) => s.deliveryDelay)),
  };

  // 3. Fichiers fournis : noms analysés une seule fois, hashs rangés par appareil.
  final names = [for (final p in provided) SegmentName.tryParse(p.fileName)];
  final providedHashes = <String, Map<int, String>>{};
  for (var i = 0; i < provided.length; i++) {
    final name = names[i];
    if (name != null) {
      (providedHashes[name.deviceId] ??= {})[name.seq] = provided[i].computedHash;
    }
  }

  // 4. Vérification de chaque fichier, dans l'ordre d'origine,
  //    complétée par la période filmée quand l'empreinte est connue.
  return [
    for (var i = 0; i < provided.length; i++)
      _withPeriod(
        _verifyOne(
          segment: provided[i],
          name: names[i],
          storedIndex: storedIndex,
          providedHashes: providedHashes,
          medianDelay: medianDelay,
          segmentDuration: segmentDuration,
          tolerance: tolerance,
        ),
        names[i],
        storedIndex,
      ),
  ];
}

/// Recopie dans le résultat les heures de l'empreinte enregistrée, si elle existe.
SegmentResult _withPeriod(
  SegmentResult result,
  SegmentName? name,
  Map<String, Map<int, StoredFingerprint>> storedIndex,
) {
  final s = name == null ? null : storedIndex[name.deviceId]?[name.seq];
  if (s == null) return result;
  return SegmentResult(
    fileName: result.fileName,
    verdict: result.verdict,
    reason: result.reason,
    alerts: result.alerts,
    startedAt: s.startedAt,
    endedAt: s.endedAt,
    change: result.change,
    changedSeconds: result.changedSeconds,
  );
}

SegmentResult _verifyOne({
  required ProvidedSegment segment,
  required SegmentName? name,
  required Map<String, Map<int, StoredFingerprint>> storedIndex,
  required Map<String, Map<int, String>> providedHashes,
  required Map<String, Duration> medianDelay,
  required Duration segmentDuration,
  required Duration tolerance,
}) {
  final fileName = segment.fileName;

  // Étape 1 : nom du fichier.
  if (name == null) {
    return SegmentResult(
      fileName: fileName,
      verdict: Verdict.unknown,
      reason: 'Nom de fichier non reconnu : forme attendue <appareil>_<numéro>.mp4.',
    );
  }

  // Étape 2 : empreinte de référence.
  final deviceStored = storedIndex[name.deviceId] ?? const <int, StoredFingerprint>{};
  final record = deviceStored[name.seq];
  if (record == null) {
    return SegmentResult(
      fileName: fileName,
      verdict: Verdict.unknown,
      reason: 'Aucune empreinte de référence pour ce segment (jamais reçue ou purgée).',
    );
  }

  // Alertes : elles ne modifient pas le verdict.
  final alerts = <Alert>{};
  // Seuil de retard : le délai habituel de ce téléphone (sa médiane, qui
  // absorbe un réseau lent ou une horloge décalée) plus deux segments.
  // Une coupure courte, de l'ordre de deux segments, ne déclenche donc pas
  // d'alerte ; une empreinte arrivée bien au-delà est signalée.
  if (record.deliveryDelay > medianDelay[name.deviceId]! + segmentDuration * 2) {
    alerts.add(Alert.lateDelivery);
  }
  final deviceProvided = providedHashes[name.deviceId]!;
  // Le premier fichier fourni pour un appareil n'a pas de précédent parmi
  // les fichiers remis : l'assureur ne reçoit qu'un extrait (la période de
  // l'incident). Son absence n'est pas un trou ; seul un manque à
  // l'intérieur de la série fournie déclenche l'alerte missingPrevious.
  final isFirstOfSeries = !deviceProvided.keys.any((seq) => seq < name.seq);
  if (!deviceProvided.containsKey(name.seq - 1) && !isFirstOfSeries) {
    alerts.add(Alert.missingPrevious);
  }

  // Étape 3 : comparaison des hashs.
  if (segment.computedHash != record.segmentHash) {
    final located = locateChange(
      stored: record.secondHashes,
      computed: segment.computedSecondHashes,
    );
    return SegmentResult(
      fileName: fileName,
      verdict: Verdict.modified,
      alerts: alerts,
      change: located?.change,
      changedSeconds: located?.seconds ?? const [],
      reason: located?.reason ??
          'Le hash du fichier diffère de l\'empreinte enregistrée : le contenu a été modifié.',
    );
  }

  // Étape 4 : contrôles de cohérence.
  final problems = <String>[];
  final prevFileHash = deviceProvided[name.seq - 1];
  final prevStored = deviceStored[name.seq - 1];

  if (prevFileHash != null) {
    // Contrôle fort : le fichier précédent fourni doit être celui attendu.
    if (record.prevHash != prevFileHash) {
      problems.add('le fichier précédent ne correspond pas au hash précédent enregistré');
    }
  } else if (prevStored != null && record.prevHash != prevStored.segmentHash) {
    // Sans le fichier précédent, la chaîne enregistrée doit rester cohérente.
    problems.add('les empreintes enregistrées ne sont pas chaînées entre elles');
  }

  if (prevStored != null &&
      record.startedAt.isBefore(prevStored.endedAt.subtract(tolerance))) {
    problems.add('le segment commence avant la fin du précédent');
  }

  if (problems.isNotEmpty) {
    return SegmentResult(
      fileName: fileName,
      verdict: Verdict.inconsistent,
      alerts: alerts,
      reason: 'Contenu intact, mais ${problems.join(' ; ')}.',
    );
  }

  return SegmentResult(
    fileName: fileName,
    verdict: Verdict.authentic,
    alerts: alerts,
    reason: 'Le hash correspond à l\'empreinte enregistrée et la chaîne est cohérente.',
  );
}

/// Médiane d'une liste de durées non vide.
Duration _median(Iterable<Duration> values) {
  final sorted = values.toList()..sort();
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) ~/ 2;
}

/// Localise une modification en comparant les empreintes par seconde.
///
/// Renvoie `null` si l'une des deux listes manque : seul le verdict sur le
/// fichier entier est alors possible.
({ContentChange change, List<int> seconds, String reason})? locateChange({
  required List<String>? stored,
  required List<String>? computed,
}) {
  if (stored == null || computed == null || stored.isEmpty) return null;
  final common = stored.length < computed.length ? stored.length : computed.length;
  final differing = [
    for (var s = 0; s < common; s++)
      if (stored[s] != computed[s]) s,
  ];
  final missing = [for (var s = computed.length; s < stored.length; s++) s];
  final added = [for (var s = stored.length; s < computed.length; s++) s];

  if (differing.isEmpty && missing.isEmpty && added.isEmpty) {
    return (
      change: ContentChange.containerOnly,
      seconds: const <int>[],
      reason: 'Le fichier a été modifié, mais l\'image et le son de chaque '
          'seconde sont identiques à l\'original : seules les métadonnées '
          'du conteneur ont changé.',
    );
  }
  // Au moins 90 % des secondes changées : une vidéo réencodée dont le son
  // est copié tel quel garde par exemple sa dernière seconde, qui ne
  // contient que la fin du son.
  if (common > 0 && differing.length * 10 >= common * 9) {
    return (
      change: ContentChange.reencoded,
      seconds: [...differing, ...missing],
      reason: 'Toutes les secondes, ou presque, diffèrent de l\'original : '
          'vidéo réencodée (par exemple recompressée par une messagerie) ou '
          'remplacée.',
    );
  }
  if (differing.isEmpty && missing.isNotEmpty) {
    return (
      change: ContentChange.truncated,
      seconds: missing,
      reason: 'Vidéo coupée : les ${computed.length} premières secondes sont '
          'identiques à l\'original, la partie ${formatSeconds(missing)} manque.',
    );
  }
  final changed = [...differing, ...missing, ...added];
  return (
    change: ContentChange.partial,
    seconds: changed,
    reason: 'Retouche localisée : image ou son modifié ${formatSeconds(changed)}, '
        'sur ${stored.length} s. Les autres secondes sont identiques à '
        'l\'original.',
  );
}

/// Plages de secondes lisibles : [4, 5, 6, 9] donne « de 4 s à 7 s et de
/// 9 s à 10 s ».
String formatSeconds(List<int> seconds) {
  if (seconds.isEmpty) return '';
  final sorted = [...seconds]..sort();
  final ranges = <String>[];
  var start = sorted.first;
  var end = start;
  for (final s in sorted.skip(1)) {
    if (s == end + 1) {
      end = s;
    } else {
      ranges.add('de $start s à ${end + 1} s');
      start = end = s;
    }
  }
  ranges.add('de $start s à ${end + 1} s');
  return ranges.length == 1
      ? ranges.single
      : '${ranges.sublist(0, ranges.length - 1).join(', ')} et ${ranges.last}';
}
