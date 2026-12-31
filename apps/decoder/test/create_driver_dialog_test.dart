import 'package:dashcam_decoder/driver_accounts.dart';
import 'package:dashcam_decoder/ui/create_driver_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _open(
  WidgetTester tester,
  Future<CreatedDriver> Function(String) create,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: CreateDriverDialog(create: create)),
    ),
  );
}

void main() {
  group('EF-D10 : création d\'un compte conducteur', () {
    testWidgets('le mot de passe temporaire est affiché après création', (
      tester,
    ) async {
      String? sent;
      await _open(tester, (email) async {
        sent = email;
        return (email: email, temporaryPassword: 'Abc23defGH45jk');
      });

      await tester.enterText(find.byType(TextField), '  c3@alpha.test ');
      await tester.tap(find.text('Créer le compte'));
      await tester.pumpAndSettle();

      expect(sent, 'c3@alpha.test');
      expect(find.text('Compte créé'), findsOneWidget);
      expect(find.text('Abc23defGH45jk'), findsOneWidget);
      expect(find.textContaining('ne sera plus affiché'), findsOneWidget);
    });

    testWidgets('un refus affiche le message et garde le formulaire', (
      tester,
    ) async {
      await _open(
        tester,
        (_) async => throw DriverAccountException(messageForStatus(409)),
      );

      await tester.enterText(find.byType(TextField), 'c1@alpha.test');
      await tester.tap(find.text('Créer le compte'));
      await tester.pumpAndSettle();

      expect(
        find.text('Un compte existe déjà avec cette adresse.'),
        findsOneWidget,
      );
      expect(find.text('Créer le compte'), findsOneWidget);
    });
  });

  test('chaque refus de la fonction a son message', () {
    expect(messageForStatus(403), contains('agent'));
    expect(messageForStatus(400), contains('invalide'));
    expect(messageForStatus(500), contains('Réessayez'));
  });
}
