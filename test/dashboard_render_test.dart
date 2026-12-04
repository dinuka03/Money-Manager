import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneytrack/features/ledger/ledger.dart';
import 'package:moneytrack/features/reminders/reminder_bridge.dart';
import 'package:moneytrack/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (family, variable) in [
      ('Roboto', 'MONEYTRACK_SCREENSHOT_FONT'),
      ('MaterialIcons', 'MONEYTRACK_SCREENSHOT_ICONS'),
    ]) {
      final font = Platform.environment[variable];
      if (font == null) continue;
      final bytes = await File(font).readAsBytes();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final large in [false, true]) {
      testWidgets(
        'render ${mode.name} dashboard at ${large ? 'large' : 'normal'} text size',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = large
              ? const Size(320, 740)
              : const Size(390, 780);
          tester.platformDispatcher.textScaleFactorTestValue = large ? 1.6 : 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          SharedPreferences.setMockInitialValues({'mode': mode.index});
          final prefs = await SharedPreferences.getInstance();
          final boundary = GlobalKey();
          final now = DateTime.now();
          final dinner = DateTime(now.year, now.month, now.day + 1, 19);
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: ProviderScope(
                overrides: [
                  snapshotProvider.overrideWith(
                    (ref) async => (
                      wallets: <LedgerRow>[
                        {'id': 1, 'name': 'Cash', 'balance': 2350000},
                      ],
                      entries: <LedgerRow>[
                        {
                          'id': 1,
                          'category': 'Dinner',
                          'amount': 125000,
                          'kind': 'expense',
                        },
                      ],
                      income: 4500000,
                      expense: 2150000,
                      week: [
                        12000,
                        125000,
                        185000,
                        67000,
                        142000,
                        208000,
                        77000,
                      ],
                    ),
                  ),
                  remindersProvider.overrideWith(
                    (ref) async => {
                      'reminders': [
                        {
                          'id': 3,
                          'title': 'Dinner',
                          'enabled': true,
                          'next': dinner.millisecondsSinceEpoch,
                        },
                      ],
                    },
                  ),
                ],
                child: MoneyTrack(prefs: prefs),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final subtitle = find.text('PERSONAL FINANCE');
          final title = find.text('MoneyTrack', findRichText: true);
          expect(
            tester.getTopLeft(subtitle).dy,
            lessThan(tester.getTopLeft(title).dy),
          );
          final income = find.text('Income').last;
          final savings = find.text('Savings');
          if (large) {
            expect(
              tester.getTopLeft(income).dy,
              lessThan(tester.getTopLeft(savings).dy),
            );
          } else {
            expect(tester.getTopLeft(income).dy, tester.getTopLeft(savings).dy);
          }
          expect(tester.takeException(), isNull);
          final directory = Platform.environment['MONEYTRACK_SCREENSHOTS'];
          if (directory != null) {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await render.toImage(pixelRatio: 2);
              try {
                final png = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                await Directory(directory).create(recursive: true);
                await File(
                  '$directory/${mode.name}-${large ? 'large' : 'normal'}.png',
                ).writeAsBytes(png!.buffer.asUint8List());
              } finally {
                image.dispose();
              }
            });
          }
        },
      );
    }
  }
}
