/// Longueur minimale du mot de passe choisi par le conducteur.
const minPasswordLength = 10;

/// Message d'erreur pour un nouveau mot de passe, ou null s'il convient.
String? checkNewPassword(String password, String confirmation) {
  if (password.length < minPasswordLength) {
    return 'Au moins $minPasswordLength caractères.';
  }
  if (password.trim() != password) {
    return 'Pas d\'espace au début ni à la fin.';
  }
  if (password != confirmation) {
    return 'Les deux mots de passe ne correspondent pas.';
  }
  return null;
}
