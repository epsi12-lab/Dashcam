import 'package:flutter/material.dart';

/// Logo de PreuvCam : l'icône de l'application (bouclier et objectif).
///
/// Il reprend le fichier utilisé pour l'icône du lanceur, pour que le logo
/// affiché dans l'application soit identique à celui de l'écran d'accueil.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size, this.framed = false});

  /// Côté de l'icône, en pixels logiques.
  final double size;

  /// Ajoute un liseré blanc, pour poser le logo sur un fond vert.
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final icon = ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset(
        'assets/icon/icon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'PreuvCam',
      ),
    );
    if (!framed) return icon;
    return Container(
      padding: EdgeInsets.all(size * 0.06),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: icon,
    );
  }
}
