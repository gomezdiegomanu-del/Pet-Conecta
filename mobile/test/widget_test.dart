import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_conecta/auth_screen.dart';
import 'package:pet_conecta/main.dart';

void main() {
  testWidgets('PET CONECTA informa cuando falta configurar Supabase',
      (WidgetTester tester) async {
    supabaseInitialized = false;
    passwordRecoveryNotifier.value = false;
    supabaseInitializationError =
        'Falta configurar la URL o la clave pública de Supabase.';

    await tester.pumpWidget(const PetConectaApp());

    expect(
      find.text(
        'Falta configurar la URL o la clave pública de Supabase.',
      ),
      findsOneWidget,
    );
  });

  test('reconoce los enlaces válidos de recuperación de PET CONECTA', () {
    expect(
      isPasswordRecoveryDeepLink(Uri.parse('petconecta://reset-password/')),
      isTrue,
    );
    expect(
      isPasswordRecoveryDeepLink(Uri.parse('petconecta://reset-pass/')),
      isTrue,
    );
    expect(
      isPasswordRecoveryDeepLink(Uri.parse('petconecta://login-callback/')),
      isFalse,
    );
    expect(
      isPasswordRecoveryDeepLink(Uri.parse('https://example.com/reset-password')),
      isFalse,
    );
    expect(isPasswordRecoveryDeepLink(null), isFalse);
  });

  testWidgets('AuthGate muestra el formulario al activar recuperación',
      (WidgetTester tester) async {
    supabaseInitialized = true;
    passwordRecoveryNotifier.value = true;

    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          homeBuilder: (_) => const Scaffold(body: Text('INICIO')),
        ),
      ),
    );

    expect(find.text('Crear nueva contraseña'), findsOneWidget);
    expect(find.text('Nueva contraseña'), findsOneWidget);
    expect(find.text('GUARDAR NUEVA CONTRASEÑA'), findsOneWidget);

    // Dispose AuthGate before switching back to the login route, because
    // the isolated widget test intentionally has no initialized Supabase client.
    await tester.pumpWidget(const SizedBox.shrink());
    passwordRecoveryNotifier.value = false;
    supabaseInitialized = false;
  });
}
