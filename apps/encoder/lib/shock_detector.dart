import 'dart:math';

/// Détecte un choc à partir de l'accélération du téléphone, gravité retirée.
///
/// Un choc est une accélération dont la norme dépasse [threshold]. Après un
/// choc, les suivants sont ignorés pendant [cooldown] : un accident produit
/// plusieurs pics rapprochés, et la séquence sauvegardée les couvre déjà.
class ShockDetector {
  ShockDetector({
    required this.onShock,
    this.threshold = defaultThreshold,
    this.cooldown = const Duration(seconds: 30),
  });

  /// 25 m/s², soit environ 2,5 g : au-dessus des freinages et des
  /// nids-de-poule courants, à calibrer sur route avec le support utilisé.
  static const defaultThreshold = 25.0;

  final void Function(DateTime at) onShock;
  final double threshold;
  final Duration cooldown;

  DateTime? _last;

  /// Ajoute une mesure, en m/s² ; vrai si elle déclenche un choc.
  bool add(double x, double y, double z, DateTime at) {
    if (sqrt(x * x + y * y + z * z) < threshold) return false;
    final last = _last;
    if (last != null && at.difference(last) < cooldown) return false;
    _last = at;
    onShock(at);
    return true;
  }
}
