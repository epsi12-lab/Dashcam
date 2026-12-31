import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:dashcam_core/dashcam_core.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'local_retention.dart';
import 'segment_processor.dart';
import 'uploader.dart';

/// État de l'enregistrement, affiché à l'écran.
@immutable
class RecorderState {
  const RecorderState({
    this.recording = false,
    this.lastSeq,
    this.pending = 0,
    this.offline = false,
    this.error,
    this.lastGap,
    this.lastHashTime,
    this.startedAt,
  });

  final bool recording;
  final int? lastSeq;
  final int pending;
  final bool offline;
  final String? error;

  /// Temps mort entre la fin d'un segment et le début du suivant.
  final Duration? lastGap;

  /// Durée du calcul de l'empreinte du dernier segment.
  final Duration? lastHashTime;

  /// Début de l'enregistrement en cours, pour le compteur affiché.
  final DateTime? startedAt;

  RecorderState copyWith({
    bool? recording,
    int? lastSeq,
    int? pending,
    bool? offline,
    String? error,
    bool clearError = false,
    Duration? lastGap,
    Duration? lastHashTime,
    DateTime? startedAt,
    bool clearStartedAt = false,
  }) => RecorderState(
    recording: recording ?? this.recording,
    lastSeq: lastSeq ?? this.lastSeq,
    pending: pending ?? this.pending,
    offline: offline ?? this.offline,
    error: clearError ? null : (error ?? this.error),
    lastGap: lastGap ?? this.lastGap,
    lastHashTime: lastHashTime ?? this.lastHashTime,
    startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
  );
}

/// Enregistre la vidéo en segments successifs et traite chacun d'eux :
/// calcul de l'empreinte, rangement du fichier, envoi et purge locale.
class DashcamRecorder {
  DashcamRecorder({
    required this.camera,
    required this.processor,
    required this.uploader,
    required this.retention,
    required this.segmentsDir,
    this.segmentDuration = const Duration(seconds: 10),
  });

  final CameraController camera;
  final SegmentProcessor processor;
  final Uploader uploader;
  final LocalRetention retention;
  final Directory segmentsDir;
  final Duration segmentDuration;

  final state = ValueNotifier(const RecorderState());

  bool _running = false;
  Timer? _timer;
  DateTime? _segmentStart;
  DateTime? _previousEnd;

  /// Délai au-delà duquel la caméra est considérée comme ne répondant plus.
  static const _cameraTimeout = Duration(seconds: 5);

  /// Traitements en cours, chaînés : un segment à la fois, dans l'ordre.
  Future<void> _pending = Future.value();

  Future<void> start() async {
    if (_running) return;
    _running = true;
    state.value = state.value.copyWith(clearError: true);
    try {
      await _startSegment();
      // L'état « Enregistrement » n'est affiché qu'une fois le démarrage confirmé.
      state.value = state.value.copyWith(
        recording: true,
        startedAt: DateTime.now(),
      );
    } on CameraException catch (e) {
      _fail('Démarrage impossible : ${e.description}');
    } on TimeoutException {
      _fail('La caméra ne répond pas au démarrage. Relancez l\'application.');
    }
  }

  /// Arrête l'enregistrement en terminant proprement le segment en cours.
  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    try {
      if (camera.value.isRecordingVideo) await _closeSegment();
    } on CameraException catch (e) {
      state.value = state.value.copyWith(
        error: 'Arrêt incomplet : ${e.description}',
      );
    } on TimeoutException {
      state.value = state.value.copyWith(
        error: 'Arrêt incomplet : la caméra ne répond pas.',
      );
    }
    await _pending;
    state.value = state.value.copyWith(recording: false, clearStartedAt: true);
  }

  void dispose() {
    _timer?.cancel();
    state.dispose();
  }

  Future<void> _startSegment() async {
    await camera.startVideoRecording().timeout(_cameraTimeout);
    final start = DateTime.now().toUtc();
    final previousEnd = _previousEnd;
    if (previousEnd != null) {
      state.value = state.value.copyWith(
        lastGap: start.difference(previousEnd),
      );
    }
    _segmentStart = start;
    _timer = Timer(segmentDuration, _rollSegment);
  }

  Future<void> _rollSegment() async {
    if (!_running) return;
    try {
      await _closeSegment();
      if (_running) await _startSegment();
    } on CameraException catch (e) {
      _fail('Erreur de la caméra : ${e.description}');
    } on TimeoutException {
      _fail('La caméra ne répond plus. Relancez l\'application.');
    }
  }

  Future<void> _closeSegment() async {
    final file = await camera.stopVideoRecording().timeout(_cameraTimeout);
    final end = DateTime.now().toUtc();
    final start = _segmentStart!;
    _previousEnd = end;
    _pending = _pending.then((_) => _processSegment(file.path, start, end));
  }

  Future<void> _processSegment(
    String path,
    DateTime start,
    DateTime end,
  ) async {
    try {
      // Hachage dans un isolate, pour que l'aperçu de la caméra ne se fige pas :
      // le fichier entier, puis le contenu de chaque seconde (image et son).
      final watch = Stopwatch()..start();
      final digests = await Isolate.run(
        () async => segmentDigests(await File(path).readAsBytes()),
      );
      final hashTime = watch.elapsed;

      final fp = await processor.record(
        segmentHash: digests.fileHash,
        startedAt: start,
        endedAt: end,
        secondHashes: digests.secondHashes,
      );
      final name = SegmentName(deviceId: fp.deviceId, seq: fp.seq).fileName;
      await _move(path, p.join(segmentsDir.path, name));
      state.value = state.value.copyWith(
        lastSeq: fp.seq,
        lastHashTime: hashTime,
      );

      final report = await uploader.flush();
      await retention.run();
      state.value = state.value.copyWith(
        pending: report.remaining,
        offline: report.networkUnavailable,
        error: report.error,
        clearError: report.error == null,
      );
    } on Object catch (e) {
      // Un segment en échec ne doit pas bloquer les suivants : l'erreur est
      // seulement affichée.
      state.value = state.value.copyWith(error: 'Segment non traité : $e');
    }
  }

  void _fail(String message) {
    _running = false;
    _timer?.cancel();
    state.value = state.value.copyWith(
      recording: false,
      error: message,
      clearStartedAt: true,
    );
  }

  static Future<void> _move(String from, String to) async {
    try {
      await File(from).rename(to);
    } on FileSystemException {
      // Dossiers situés sur des partitions différentes : copie puis suppression.
      await File(from).copy(to);
      await File(from).delete();
    }
  }
}
