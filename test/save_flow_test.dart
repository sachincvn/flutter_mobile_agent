import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/screen/reader.dart';
import 'package:muso_copilot/src/actions/executor.dart';

/// A form like Leadrat's: the error is drawn as its own Text, and saving is slow.
class SlowFormPage extends StatefulWidget {
  const SlowFormPage({super.key});

  @override
  State<SlowFormPage> createState() => _SlowFormPageState();
}

class _SlowFormPageState extends State<SlowFormPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  bool saving = false;
  String? message;

  Widget field(String label, TextEditingController c) => FormField<String>(
        validator: (_) => c.text.isEmpty ? '$label is required field' : null,
        builder: (state) => Column(children: [
          Text(label),
          TextField(controller: c),
          Text(state.errorText ?? ''),
        ]),
      );

  Future<void> save() async {
    if (!form.currentState!.validate()) return setState(() {});
    setState(() => saving = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    setState(() {
      saving = false;
      message = 'lead added successfully';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Form(
          key: form,
          child: Column(children: [
            field('name', name),
            field('phone', phone),
            if (message != null) Text(message!),
            if (saving) const CircularProgressIndicator(),
            GestureDetector(onTap: save, child: const Text('save & finish')),
          ]),
        ),
      );
}

Future<T> drive<T>(WidgetTester tester, Future<T> work) async {
  T? result;
  var done = false;
  work.then((r) {
    result = r;
    done = true;
  });
  for (var i = 0; i < 300 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(done, isTrue, reason: 'executor did not finish');
  return result as T;
}

void main() {
  test('fills a run of fields top to bottom; presses stay in place', () {
    final ids = ['text:name', 'text:phone', 'text:email', 'button:save'];
    final cmds = [
      {'op': 'set', 'id': 'text:email'},
      {'op': 'set', 'id': 'text:name'},
      {'op': 'set', 'id': 'text:later'},
      {'op': 'set', 'id': 'text:phone'},
      {'op': 'press', 'id': 'button:save'},
      {'op': 'set', 'id': 'text:phone'},
      {'op': 'set', 'id': 'text:name'},
    ];
    expect(inPageOrder(cmds, ids).map((c) => (c as Map)['id']), [
      'text:name', 'text:phone', 'text:email', 'text:later', 'button:save', 'text:name', 'text:phone',
    ]);
  });

  testWidgets('reports field errors, waits through a slow save, reports the result', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(navigatorKey: key, navigatorObservers: [MusoCopilot.observer], home: const SlowFormPage()));

    final failed = await drive(tester, run([{'op': 'press', 'id': 'button:save & finish'}]));
    expect(failed.appeared, containsAll(['name is required field', 'phone is required field']));
    final snap = discover();
    expect(snap.messages, ['name: name is required field', 'phone: phone is required field']);
    // The error line is not taken for the next field's heading.
    expect(snap.controls.map((c) => c.id), ['text:name', 'text:phone', 'button:save & finish']);

    final saved = await drive(tester, run([
      {'op': 'set', 'id': 'text:phone', 'value': '9845012345'},
      {'op': 'set', 'id': 'text:name', 'value': 'Arjun'},
      {'op': 'press', 'id': 'button:save & finish'},
    ]));
    expect(saved.appeared, contains('lead added successfully'));
    expect(saved.stillLoading, isFalse);
    expect(discover().messages, isEmpty);
  });

  testWidgets('a page opened on an inner navigator counts as a screen change', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: Scaffold(
        body: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeadDetailsPage())),
                child: const Text('open lead'),
              ),
            ),
          ),
        ),
      ),
    ));
    final out = await drive(tester, run([{'op': 'press', 'id': 'button:open lead'}]));
    expect(out.screenChanged, isTrue);
    expect(discover().screen, 'LeadDetailsPage');
  });
}

class LeadDetailsPage extends StatelessWidget {
  const LeadDetailsPage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('details'));
}
