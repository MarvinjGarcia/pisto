import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/main.dart';

void main() {
  testWidgets('renders the application foundation', (tester) async {
    await tester.pumpWidget(const MoneyManagerApp());

    expect(find.text('Money Manager'), findsOneWidget);
    expect(find.text('Fundación técnica lista'), findsOneWidget);
  });
}
