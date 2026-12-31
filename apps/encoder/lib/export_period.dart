/// Durée maximale d'un export : au-delà, le partage devient trop lourd
/// pour une messagerie ou un email.
const maxExportDuration = Duration(hours: 1);

/// Période d'export choisie par le conducteur, ou la raison de son refus.
typedef ExportPeriod = ({DateTime start, DateTime end})?;

/// Construit la période d'un jour donné, en heure locale du téléphone.
///
/// Une fin plus tôt que le début désigne le lendemain : 23:50 à 00:10
/// couvre le passage de minuit.
({ExportPeriod period, String? error}) exportPeriod(
  DateTime day, {
  required int fromHour,
  required int fromMinute,
  required int toHour,
  required int toMinute,
}) {
  final start = DateTime(day.year, day.month, day.day, fromHour, fromMinute);
  var end = DateTime(day.year, day.month, day.day, toHour, toMinute);
  if (end == start) {
    return (period: null, error: 'Le début et la fin sont identiques.');
  }
  if (end.isBefore(start)) end = end.add(const Duration(days: 1));
  if (end.difference(start) > maxExportDuration) {
    return (period: null, error: 'Une heure au plus par export.');
  }
  return (period: (start: start.toUtc(), end: end.toUtc()), error: null);
}
