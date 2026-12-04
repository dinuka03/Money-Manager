import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const reminderChannel = MethodChannel('moneytrack/reminders');

const mealCategories = {
  'meal:1': 'Food and Drinks / Breakfast',
  'meal:2': 'Food and Drinks / Lunch',
  'meal:3': 'Food and Drinks / Dinner',
};

final remindersProvider = FutureProvider.autoDispose((ref) async {
  if (!Platform.isAndroid) return <String, Object?>{};
  final data = await reminderChannel.invokeMapMethod<String, Object?>('state');
  return data ?? <String, Object?>{};
});

({String title, DateTime when})? nextMealReminder(
  Map<String, Object?>? data,
  DateTime now,
) {
  ({String title, DateTime when})? next;
  final reminders = data?['reminders'] as List? ?? [];
  for (final row in reminders.cast<Map<Object?, Object?>>()) {
    if (!mealCategories.containsKey('meal:${row['id']}') ||
        row['enabled'] != true) {
      continue;
    }
    final time = DateTime.fromMillisecondsSinceEpoch(row['next'] as int? ?? 0);
    if (time.isAfter(now) && (next == null || time.isBefore(next.when))) {
      next = (title: row['title'] as String, when: time);
    }
  }
  return next;
}

Future<void> refreshQuickNotification() async {
  if (!Platform.isAndroid) return;
  try {
    await reminderChannel.invokeMethod<void>('refreshQuick');
  } on PlatformException {
    // The ledger write remains successful if Android could not update the notification.
  }
}
