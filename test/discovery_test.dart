import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/screen/reader.dart';
import 'package:muso_copilot/src/actions/executor.dart';

class FormPage extends StatefulWidget {
  const FormPage({super.key});

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  final name = TextEditingController();
  String enquired = '';
  bool saved = false;
  bool showEmail = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: GestureDetector(
          onTap: () {}, // a page-wide "dismiss keyboard" tap must not become a button
          child: Column(children: [
            const Row(children: [Text('name'), Text(' *')]), // a required field's red star
            TextField(controller: name),
            const Row(children: [Text('phone'), Text(' *')]),
            TextField(controller: TextEditingController()),
            const Text('enquired for'),
            Wrap(children: [
              for (final t in ['buy', 'rent'])
                RawChip(
                  label: Text(t),
                  backgroundColor: enquired == t ? Colors.green : Colors.white,
                  onPressed: () => setState(() => enquired = enquired == t ? '' : t),
                ),
            ]),
            const Text('email'),
            GestureDetector(onTap: () => setState(() => showEmail = true), child: const Text('add email')),
            if (showEmail) TextField(controller: TextEditingController()),
            if (saved) const Text('lead saved'),
            GestureDetector(onTap: () => setState(() => saved = true), child: const Text('save & finish')),
          ]),
        ),
      );
}

/// The executor waits for frames and delays; in a widget test those only happen
/// when the test pumps, so pump until it finishes.
Future<T> drive<T>(WidgetTester tester, Future<T> work) async {
  T? result;
  var done = false;
  work.then((r) {
    result = r;
    done = true;
  });
  for (var i = 0; i < 100 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(done, isTrue, reason: 'executor did not finish');
  return result as T;
}

void main() {
  testWidgets('discovers controls by the naming rules and acts on them', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(
      serverUrl: 'http://test',
      token: 't',
      navigatorKey: key,
      chipSelected: (chip) => chip is RawChip ? chip.backgroundColor == Colors.green : null,
    );
    await tester.pumpWidget(MaterialApp(navigatorKey: key, navigatorObservers: [MusoCopilot.observer], home: const FormPage()));

    final snap = discover();
    expect(snap.screen, 'FormPage');
    expect(snap.controls.map((c) => c.id), [
      'text:name',
      'text:phone', // not "*": the required-field star is not a heading
      'toggle:enquired for/buy',
      'toggle:enquired for/rent',
      'button:add email',
      'button:save & finish',
    ]);
    expect(snap.byId('toggle:enquired for/buy')!.value, false);

    final outcome = await drive(tester, run([
          {'op': 'set', 'id': 'text:name', 'value': 'Arjun'},
          {'op': 'set', 'id': 'toggle:enquired for/rent', 'value': true},
          {'op': 'press', 'id': 'button:add email'},
        ]));
    final state = tester.state<_FormPageState>(find.byType(FormPage));
    expect(state.name.text, 'Arjun');
    expect(state.enquired, 'rent');
    expect(outcome.newFields, isTrue);
    // The email field appeared under the "email" heading and is named by it.
    expect(discover().byId('text:email'), isNotNull);

    final saved = await drive(tester, run([
          {'op': 'press', 'id': 'button:save & finish'},
        ]));
    expect(saved.appeared, contains('lead saved'));
    expect(saved.results.single['ok'], isTrue);
  });

  testWidgets('rows of a list are items named by their largest text; a page wrapper is not', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    String? opened;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: Scaffold(
        body: GestureDetector(
          onTap: () {}, // dismisses the keyboard: wraps everything, not a row
          child: Column(children: [
            const Text('leads'),
            Expanded(
              child: ListView(children: [
                for (final name in ['Rahul Demo', 'Priya Demo'])
                  InkWell(
                    onTap: () => opened = name,
                    child: Column(children: [
                      Text(name.substring(0, 2).toUpperCase()), // initials: not the row's name
                      const Text('Direct', style: TextStyle(fontSize: 10)), // source line above the name (data rows)
                      Text(name, style: const TextStyle(fontSize: 12)),
                      const Text('new'),
                      IconButton(tooltip: 'call', onPressed: () {}, icon: const Icon(Icons.call)),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    ));
    final snap = discover();
    final items = snap.controls.where((c) => c.kind == 'item').toList();
    expect(items.map((c) => c.label), ['Rahul Demo', 'Priya Demo']);
    expect(items.first.value, 'Direct · new');
    expect(snap.controls.where((c) => c.kind == 'button' && c.label == 'call'), hasLength(2));
    await items.last.act(null);
    expect(opened, 'Priya Demo');
  });

  testWidgets('with a sheet open, only the sheet can be acted on', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: Scaffold(
        // The page lives on an inner navigator, as Leadrat's tabs do.
        body: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute(
            builder: (context) => Column(children: [
              TextButton(onPressed: () {}, child: const Text('Apply')),
              TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => TextButton(onPressed: () {}, child: const Text('Apply')),
                ),
                child: const Text('filter'),
              ),
            ]),
          ),
        ),
      ),
    ));
    expect(discover().controls.map((c) => c.label), containsAll(['Apply', 'filter']));
    await tester.tap(find.text('filter'));
    await tester.pumpAndSettle();
    final labels = discover().controls.map((c) => c.label).toList();
    expect(labels, ['Apply']); // the sheet's own; the page's Apply and filter are covered
  });

  testWidgets('a keyboard-hiding wrapper is skipped for the real handler inside', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    final pressed = <String>[];
    Widget wrapped(Widget child) => GestureDetector(onTap: () => pressed.add('unfocus'), child: child);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: Scaffold(
        body: Column(children: [
          wrapped(GestureDetector(onTap: () => pressed.add('apply'), child: const Text('Apply'))),
          wrapped(ElevatedButton(onPressed: null, child: const Text('assign'))),
          Expanded(
            child: ListView(children: [
              wrapped(GestureDetector(
                onTap: () => pressed.add('open lead'),
                child: Column(children: [
                  const Text('Suresh Demo'),
                  const Text('Direct'),
                  GestureDetector(onTap: () => pressed.add('claim'), child: const Text('Claim Lead')),
                ]),
              )),
            ]),
          ),
        ]),
      ),
    ));
    final snap = discover();
    await snap.controls.firstWhere((c) => c.label == 'Apply').act(null);
    await snap.controls.firstWhere((c) => c.kind == 'item').act(null);
    expect(pressed, ['apply', 'open lead']);
    expect(snap.controls.firstWhere((c) => c.label == 'assign').enabled, isFalse);
  });
}
