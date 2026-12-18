import 'package:flutter_test/flutter_test.dart';
import 'package:pet_conecta/auth_screen.dart';
import 'package:pet_conecta/main.dart';

void main() {
  testWidgets('PET CONECTA informa cuando falta configurar Supabase',
      (WidgetTester tester) async {
    supabaseInitialized = false;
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
}
