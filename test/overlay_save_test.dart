import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/actions/executor.dart';
import 'package:muso_copilot/src/actions/outcome.dart';

/// Saves like Leadrat's Add Lead: a spinner as an overlay entry (not a route), a slow
/// network call, then a snackbar and the page closes.
class OverlaySavePage extends StatelessWidget {
  const OverlaySavePage({super.key});

  Future<void> save(BuildContext context) async {
    final overlay = Overlay.of(context);
    final spinner = OverlayEntry(builder: (_) => const Center(child: CircularProgressIndicator()));
    overlay.insert(spinner);
    await Future<void>.delayed(const Duration(seconds: 3));
    spinner.remove();
    final toast = OverlayEntry(builder: (_) => const Align(child: Text('Lead added successfully')));
    overlay.insert(toast);
    if (context.mounted) Navigator.of(context).pop();
    await Future<void>.delayed(const Duration(seconds: 2));
    toast.remove();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Builder(builder: (context) => GestureDetector(onTap: () => save(context), child: const Text('save & finish'))),
      );
}

void main() {
  testWidgets('waits through an overlay spinner and sees the page close', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OverlaySavePage())),
            child: const Text('add lead'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('add lead'));
    await tester.pumpAndSettle();

    Outcome? outcome;
    run([{'op': 'press', 'id': 'button:save & finish'}]).then((o) => outcome = o);
    for (var i = 0; i < 150 && outcome == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(outcome, isNotNull);
    expect(outcome!.screenChanged, isTrue);
    expect(outcome!.appeared, contains('Lead added successfully'));
    expect(outcome!.stillLoading, isFalse);
    await tester.pump(const Duration(seconds: 3));
  });
}
