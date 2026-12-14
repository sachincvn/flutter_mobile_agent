import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/screen/controls/dialogs.dart';
import 'package:muso_copilot/src/screen/reader.dart';

void main() {
  test('times are read in the ways people say them', () {
    expect(parseTime('17:30'), const TimeOfDay(hour: 17, minute: 30));
    expect(parseTime('5:30 pm'), const TimeOfDay(hour: 17, minute: 30));
    expect(parseTime('5 PM'), const TimeOfDay(hour: 17, minute: 0));
    expect(parseTime('12 am'), const TimeOfDay(hour: 0, minute: 0));
    expect(parseTime('25:00'), isNull);
    expect(parseTime('tomorrow'), isNull);
  });

  testWidgets('an open date dialog, then a time dialog, are set and return their values', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    DateTime? date;
    TimeOfDay? time;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: Scaffold(
        body: Builder(
          builder: (context) => TextField(
            readOnly: true, // like the app's "schedule date" box: tapping opens the picker
            decoration: const InputDecoration(labelText: 'schedule date'),
            onTap: () async {
              date = await showDatePicker(
                  context: context, initialDate: DateTime(2026, 12, 9), firstDate: DateTime(2026, 12, 9), lastDate: DateTime(2027, 12, 31));
              if (date != null && context.mounted) {
                time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
              }
            },
          ),
        ),
      ),
    ));
    final box = discover().controls.singleWhere((c) => c.label == 'schedule date');
    expect(box.kind, 'button');
    await box.act(null);
    await tester.pumpAndSettle();

    CopilotControl field(String label) => discover().controls.singleWhere((c) => c.label == label);
    // Only the dialog can be acted on while it is open.
    expect(discover().controls.where((c) => c.label == 'schedule date'), isEmpty);
    expect(field('date (YYYY-MM-DD)').value, '2026-12-09');
    expect(await field('date (YYYY-MM-DD)').act('2026-01-01'), contains('cannot be picked'));
    expect(await field('date (YYYY-MM-DD)').act('2027-01-15'), isNull);
    await tester.pumpAndSettle();
    expect(date, DateTime(2027, 1, 15));

    expect(await field('time (HH:mm, 24-hour)').act('5:30 pm'), isNull);
    await tester.pumpAndSettle();
    expect(time, const TimeOfDay(hour: 17, minute: 30));
  });
}
