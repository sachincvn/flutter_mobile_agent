import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/actions/executor.dart';
import 'package:muso_copilot/src/screen/reader.dart';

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

Future<void> show(WidgetTester tester, Widget body, {List<CopilotAdapter> adapters = const []}) async {
  final key = GlobalKey<NavigatorState>();
  MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key, adapters: adapters);
  await tester.pumpWidget(MaterialApp(
    navigatorKey: key,
    navigatorObservers: [MusoCopilot.observer],
    home: Scaffold(body: body),
  ));
}

void main() {
  testWidgets('a text field is required by its label star, never by running its validator', (tester) async {
    var validated = 0;
    await show(
      tester,
      Form(
        child: Column(children: [
          const TextField(decoration: InputDecoration(labelText: 'Email *')),
          TextFormField(decoration: const InputDecoration(labelText: 'Phone'), validator: (v) {
            validated++;
            return v!.isEmpty ? 'needed' : null;
          }),
          const TextField(decoration: InputDecoration(labelText: 'Notes')),
        ]),
      ),
    );
    final required = {for (final c in discover().controls) c.label: c.required};
    expect(required, {'Email *': true, 'Phone': false, 'Notes': false});
    expect(validated, 0);
  });

  testWidgets('a heading star marks only the next field', (tester) async {
    await show(
      tester,
      const Column(children: [
        Row(children: [Text('Name'), Text(' *')]),
        TextField(),
        TextField(decoration: InputDecoration(labelText: 'Nickname')),
      ]),
    );
    final snap = discover();
    expect(snap.byId('text:name')!.required, isTrue);
    expect(snap.byId('text:nickname')!.required, isFalse);
  });

  testWidgets('field errors are reported with the field name', (tester) async {
    await show(tester, const TextField(decoration: InputDecoration(labelText: 'Phone', errorText: 'too short')));
    expect(discover().messages, ['Phone: too short']);
  });

  testWidgets('accessibility labels name icon-only controls; unlabelled icons are skipped', (tester) async {
    await show(
      tester,
      Row(children: [
        Tooltip(message: 'Filter', child: InkWell(onTap: () {}, child: const Icon(Icons.filter_list))),
        Semantics(label: 'Sort', child: GestureDetector(onTap: () {}, child: const Icon(Icons.sort))),
        IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert)),
        FloatingActionButton(onPressed: () {}, child: const Icon(Icons.add, semanticLabel: 'Add lead')),
      ]),
    );
    expect(discover().controls.map((c) => c.id), ['button:filter', 'button:sort', 'button:add lead']);
  });

  testWidgets('disabled controls are reported and never acted on', (tester) async {
    var pressed = false;
    await show(tester, ElevatedButton(onPressed: null, child: const Text('Save')));
    final save = discover().byId('button:save')!;
    expect(save.enabled, isFalse);
    final outcome = await drive(tester, run([{'op': 'press', 'id': 'button:save'}]));
    expect(outcome.results.single, {'op': 'press', 'id': 'button:save', 'ok': false, 'error': 'disabled'});
    expect(pressed, isFalse);
  });

  testWidgets('a control that is gone, or an unknown gesture, is reported, not guessed', (tester) async {
    await show(tester, TextButton(onPressed: () {}, child: const Text('Call')));
    final outcome = await drive(tester, run([
      {'op': 'press', 'id': 'button:email'},
      {'op': 'press', 'id': 'button:call', 'how': 'long_press'},
    ]));
    expect(outcome.results.map((r) => r['error']), ['not on screen any more', 'cannot long_press this']);
  });

  testWidgets('radios with the classic groupValue / onChanged API', (tester) async {
    var size = 'small';
    await show(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(children: [
          const Text('Size'),
          for (final s in ['small', 'large'])
            // ignore: deprecated_member_use
            RadioListTile<String>(value: s, groupValue: size, onChanged: (v) => setState(() => size = v!), title: Text(s)),
        ]),
      ),
    );
    final large = discover().controls.firstWhere((c) => c.label == 'large');
    expect([large.kind, large.section, large.value], ['toggle', 'Size', false]);
    await drive(tester, run([{'op': 'set', 'id': large.id, 'value': true}]));
    expect(size, 'large');
  });

  testWidgets('a field that reformats what is typed reports the reformatted text', (tester) async {
    final phone = TextEditingController();
    phone.addListener(() {
      final digits = phone.text.replaceAll(' ', '');
      if (digits != phone.text) phone.value = TextEditingValue(text: digits);
    });
    String? changed;
    await show(tester, TextField(controller: phone, decoration: const InputDecoration(labelText: 'phone'), onChanged: (v) => changed = v));
    await drive(tester, run([{'op': 'set', 'id': 'text:phone', 'value': '88616 11833'}]));
    expect(phone.text, '8861611833');
    expect(changed, '8861611833');
  });

  testWidgets('a dropdown refuses an option it does not have', (tester) async {
    String? city;
    await show(
      tester,
      DropdownButton<String>(
        hint: const Text('City'),
        value: city,
        items: const [DropdownMenuItem(value: 'pune', child: Text('Pune'))],
        onChanged: (v) => city = v,
      ),
    );
    final outcome = await drive(tester, run([{'op': 'set', 'id': 'choice:city', 'value': 'Delhi'}]));
    expect(outcome.results.single['error'], 'Delhi is not an option');
    expect(city, isNull);
  });

  testWidgets('a row that can only be swiped is an item with swipes and no tap', (tester) async {
    await show(
      tester,
      ListView(children: [
        Dismissible(
          key: const ValueKey('a'),
          child: const Column(children: [Text('Asha Rao'), Text('Follow up')]),
          onDismissed: (_) {},
        ),
      ]),
    );
    final row = discover().byId('item:asha rao')!;
    expect(row.gestures.keys, ['swipe_left', 'swipe_right']);
    expect(await row.act(null), 'this row is swiped, not tapped');
  });

  testWidgets('a page swiped sideways to the next record is a page with both swipes', (tester) async {
    double? flung;
    await show(
      tester,
      GestureDetector(
        onHorizontalDragEnd: (d) => flung = d.velocity.pixelsPerSecond.dx,
        child: SizedBox.expand(
          child: Column(children: [const Text('Asha Rao'), TextButton(onPressed: () {}, child: const Text('call'))]),
        ),
      ),
    );
    expect(discover().byId('button:call'), isNotNull);
    final page = discover().byId('button:page')!;
    expect(page.gestures.keys, ['swipe_left', 'swipe_right']);
    await drive(tester, run([{'op': 'press', 'id': 'button:page', 'how': 'swipe_left'}]));
    expect(flung, lessThan(0));
  });

  testWidgets('an adapter reads a widget the rules cannot, and nothing inside it is walked', (tester) async {
    await show(
      tester,
      const Card(child: Text('Rating: 3')),
      adapters: [
        (w, section) => w is Card
            ? [CopilotControl(kind: 'choice', label: 'rating', options: ['1', '2', '3'], value: '3', act: (_) async => null)]
            : null,
      ],
    );
    expect(discover().controls.map((c) => c.id), ['choice:rating']);
  });

  testWidgets('hidden widgets are not listed', (tester) async {
    await show(
      tester,
      Column(children: [
        Offstage(child: TextButton(onPressed: () {}, child: const Text('Hidden'))),
        Visibility(visible: false, child: TextButton(onPressed: () {}, child: const Text('Gone'))),
        Opacity(opacity: 0, child: TextButton(onPressed: () {}, child: const Text('Clear'))),
        TextButton(onPressed: () {}, child: const Text('Shown')),
      ]),
    );
    expect(discover().controls.map((c) => c.id), ['button:shown']);
  });

  testWidgets('a tab opens on the first page, closing what is on top, not as a new page', (tester) async {
    final key = GlobalKey<NavigatorState>();
    final tab = ValueNotifier('Home');
    MusoCopilot.init(
      serverUrl: 'http://test',
      token: 't',
      navigatorKey: key,
      tabs: {'OrdersPage': () => tab.value = 'Orders'},
    );
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      home: Scaffold(
        body: ValueListenableBuilder<String>(valueListenable: tab, builder: (_, t, __) => Text('tab $t')),
        bottomNavigationBar: const Text('nav bar'),
      ),
    ));
    key.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('a form'))));
    await tester.pumpAndSettle();
    expect(discover().toJson()['routes'], ['OrdersPage']);

    final outcome = await drive(tester, run([{'op': 'open', 'screen': 'OrdersPage'}]));
    expect(outcome.results.single['ok'], isTrue);
    expect(find.text('a form'), findsNothing);
    expect(find.text('tab Orders'), findsOneWidget);
    expect(find.text('nav bar'), findsOneWidget);
    expect(key.currentState!.canPop(), isFalse);
  });

  testWidgets('loading placeholders are not read: their texts are made up', (tester) async {
    await show(
      tester,
      ListView(children: [
        for (var i = 0; i < 3; i++)
          SkeletonCard(child: ListTile(title: const Text('Placeholder Name'), subtitle: const Text('status'), onTap: () {})),
        ListTile(title: const Text('Asha Rao'), subtitle: const Text('new'), onTap: () {}),
      ]),
    );
    expect(discover().controls.map((c) => c.label), ['Asha Rao']);
  });

  testWidgets('a lazy list with rows past the screen says so; a short one does not', (tester) async {
    await show(
      tester,
      Column(children: [
        const Text('Source'),
        SizedBox(height: 200, child: ListView.builder(itemCount: 50, itemBuilder: (_, i) => CheckboxListTile(value: false, onChanged: (_) {}, title: Text('source $i')))),
        const Text('Status'),
        SizedBox(height: 200, child: ListView.builder(itemCount: 2, itemBuilder: (_, i) => CheckboxListTile(value: false, onChanged: (_) {}, title: Text('status $i')))),
      ]),
    );
    expect(discover().messages, ['Source: more rows below those shown; find one with its search box']);
  });
}

class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
