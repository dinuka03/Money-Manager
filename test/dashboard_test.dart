import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:moneytrack/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('empty dashboard renders and balance can be hidden', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          snapshotProvider.overrideWith(
            (ref) async => (
              wallets: <LedgerRow>[],
              entries: <LedgerRow>[],
              income: 0,
              expense: 0,
              week: List<int>.filled(7, 0),
            ),
          ),
        ],
        child: MoneyTrack(prefs: prefs),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('MoneyTrack'), findsOneWidget);
    expect(find.byTooltip('Hide balance'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide balance'));
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsOneWidget);
    expect(prefs.getBool('hidden'), isTrue);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Wallets'));
    await tester.pumpAndSettle();
    expect(find.text('New wallet'), findsOneWidget);
  });
}
