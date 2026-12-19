import 'package:flutter_test/flutter_test.dart';
import 'package:si_untung/main.dart';

void main() {
  testWidgets('SiUntung menampilkan halaman login', (tester) async {
    await tester.pumpWidget(const SiUntung());
    expect(find.text('SiUntung'), findsOneWidget);
    expect(find.text('Masuk ke akun usaha'), findsOneWidget);
  });
}
