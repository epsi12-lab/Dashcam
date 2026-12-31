import 'package:dashcam_encoder/password_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EF-E12 : choix du mot de passe à la première connexion', () {
    test('un mot de passe trop court est refusé', () {
      expect(checkNewPassword('court', 'court'), contains('10'));
    });

    test('10 caractères suffisent', () {
      expect(checkNewPassword('abcdefghij', 'abcdefghij'), isNull);
    });

    test('les espaces en bordure sont refusés', () {
      expect(checkNewPassword(' abcdefghij', ' abcdefghij'), isNotNull);
    });

    test('la confirmation doit être identique', () {
      expect(
        checkNewPassword('abcdefghij', 'abcdefghik'),
        contains('correspondent'),
      );
    });
  });
}
