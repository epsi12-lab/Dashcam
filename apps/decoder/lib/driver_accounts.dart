import 'package:supabase_flutter/supabase_flutter.dart';

/// Compte conducteur créé par un agent, avec son mot de passe temporaire.
typedef CreatedDriver = ({String email, String temporaryPassword});

/// Refus de la création, avec un message destiné à l'agent.
class DriverAccountException implements Exception {
  const DriverAccountException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Crée un compte conducteur dans la compagnie de l'agent connecté.
///
/// L'appel passe par l'Edge Function `create-driver`, seule à détenir la
/// clé secrète : le décodeur n'envoie que le jeton de session de l'agent.
Future<CreatedDriver> createDriver(String email) async {
  try {
    final response = await Supabase.instance.client.functions.invoke(
      'create-driver',
      body: {'email': email},
    );
    final data = response.data as Map<String, dynamic>;
    return (
      email: data['email'] as String,
      temporaryPassword: data['temporaryPassword'] as String,
    );
  } on FunctionException catch (e) {
    throw DriverAccountException(messageForStatus(e.status));
  } on Exception {
    throw const DriverAccountException(
      'Création impossible. Vérifiez votre réseau.',
    );
  }
}

/// Message affiché pour chaque refus de l'Edge Function.
String messageForStatus(int status) => switch (status) {
  400 => 'Adresse email invalide.',
  401 => 'Session expirée : reconnectez-vous.',
  403 => 'Seul un agent peut créer un compte conducteur.',
  409 => 'Un compte existe déjà avec cette adresse.',
  _ => 'Création impossible pour le moment. Réessayez plus tard.',
};
