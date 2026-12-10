import 'package:flutter_test/flutter_test.dart';
import 'package:pet_conecta/main.dart';

void main() {
  testWidgets('PET CONECTA informa cuando falta configurar Supabase',
      (WidgetTester tester) async {
    await tester.pumpWidget(const PetConectaApp());
    expect(find.textContaining('No se pudo conectar con Supabase'), findsOneWidget);
  });
}
