import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:verityra_bible/main.dart';
import 'package:verityra_bible/services/api_service.dart';

void main() {
  testWidgets('Verityra Bible app renders main navigation shell', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = ApiService();
    await api.init();

    await tester.pumpWidget(VerityraBibleApp(api: api, showSplash: false));
    expect(find.text('VERITYRA BIBLE'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Ask AI'), findsAtLeastNWidgets(1));
    expect(find.text('Challenge'), findsOneWidget);
    expect(find.text('Grow'), findsOneWidget);
  });
}
