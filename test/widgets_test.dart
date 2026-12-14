import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/actions/executor.dart';
import 'package:muso_copilot/src/screen/reader.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool updates = false;
  bool dark = false;
  String plan = 'basic';
  String? city;
  String? tapped;
  String? longPressed;
  bool removed = false;
  final name = TextEditingController();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListView(children: [
          const Row(children: [Text('Name'), Text(' *')]),
          TextField(controller: name),
          Row(children: [
            Checkbox(value: updates, onChanged: (v) => setState(() => updates = v ?? false)),
            const Text('Email updates'),
          ]),
          SwitchListTile(title: const Text('Dark mode'), value: dark, onChanged: (v) => setState(() => dark = v)),
          const Text('Plan'),
          RadioGroup<String>(
            groupValue: plan,
            onChanged: (v) => setState(() => plan = v ?? plan),
            child: Column(children: [
              for (final p in ['basic', 'pro']) Row(children: [Radio<String>(value: p), Text(p)]),
            ]),
          ),
          Form(
            child: DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: 'City'),
              initialValue: city,
              validator: (v) => v == null ? 'pick a city' : null,
              items: [for (final c in ['Pune', 'Mumbai']) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setState(() => city = v),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.call, semanticLabel: 'Call'),
            onPressed: () => setState(() => tapped = 'call'),
          ),
          InkWell(onTap: () => setState(() => tapped = 'share'), child: const Icon(Icons.share, semanticLabel: 'Share')),
          if (!removed)
            Dismissible(
              key: const ValueKey('rahul'),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => setState(() => removed = true),
              child: ListTile(
                title: const Text('Rahul Demo'),
                subtitle: const Text('New lead'),
                onTap: () {},
                onLongPress: () => setState(() => longPressed = 'Rahul Demo'),
              ),
            ),
        ]),
      );
}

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
  testWidgets('reads checkboxes, switches, radios, dropdowns, labelled icons, required fields and gestures',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(
        MaterialApp(navigatorKey: key, navigatorObservers: [MusoCopilot.observer], home: const SettingsPage()));

    final snap = discover();
    String idOf(String label) => snap.controls.firstWhere((c) => c.label == label).id;
    final ids = snap.controls.map((c) => c.id).toList();
    expect(ids, containsAll(['text:name', 'choice:city', 'button:call', 'button:share', 'item:rahul demo']));
    expect(snap.byId('text:name')!.required, isTrue);
    expect(snap.byId('choice:city')!.required, isFalse, reason: 'validators are never run');
    expect(snap.byId('choice:city')!.options, ['Pune', 'Mumbai']);
    expect(snap.controls.where((c) => c.label == 'basic' || c.label == 'pro').map((c) => c.section).toSet(), {'Plan'});
    expect(snap.byId(idOf('basic'))!.value, isTrue);
    expect(snap.byId('item:rahul demo')!.gestures.keys, containsAll(['long_press', 'swipe_left']));

    await drive(tester, run([
      {'op': 'set', 'id': idOf('Email updates'), 'value': true},
      {'op': 'set', 'id': idOf('Dark mode'), 'value': true},
      {'op': 'set', 'id': idOf('pro'), 'value': true},
      {'op': 'set', 'id': 'choice:city', 'value': 'mumbai'},
      {'op': 'set', 'id': 'text:name', 'value': 'Asha'},
    ]));
    final state = tester.state<_SettingsPageState>(find.byType(SettingsPage));
    expect([state.updates, state.dark, state.plan, state.city, state.name.text], [true, true, 'pro', 'Mumbai', 'Asha']);

    await drive(tester, run([{'op': 'press', 'id': 'button:call'}]));
    expect(state.tapped, 'call');
    await drive(tester, run([{'op': 'press', 'id': 'button:share'}]));
    expect(state.tapped, 'share');

    await drive(tester, run([{'op': 'press', 'id': 'item:rahul demo', 'how': 'long_press'}]));
    expect(state.longPressed, 'Rahul Demo');

    final swiped = await drive(tester, run([{'op': 'press', 'id': 'item:rahul demo', 'how': 'swipe_left'}]));
    expect(swiped.results.single['ok'], isTrue);
    await tester.pumpAndSettle();
    expect(state.removed, isTrue);

    final refused = await drive(tester, run([{'op': 'press', 'id': 'button:call', 'how': 'swipe_left'}]));
    expect(refused.results.single['error'], 'cannot swipe_left this');
  });
}
