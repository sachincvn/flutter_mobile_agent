import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/conversation/session.dart';
import 'package:muso_copilot/src/core/pointer.dart';

/// Answers each request with the next scripted reply and keeps what was sent.
class ScriptedBackend implements HttpClientAdapter {
  ScriptedBackend(this.replies);
  final List<Map<String, Object?>> replies;
  final sent = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    sent.add(Map<String, dynamic>.from(options.data as Map));
    return ResponseBody.fromString(jsonEncode(replies.removeAt(0)), 200,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

/// A list whose search results arrive from the "network" a moment after typing.
class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key});

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  static const everyone = ['Asha Rao', 'Rahul Demo', 'Vikram Shah'];
  List<String> shown = everyone;
  bool loading = false;

  void search(String q) {
    setState(() => loading = true);
    Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        setState(() {
          loading = false;
          shown = everyone.where((n) => n.toLowerCase().contains(q.toLowerCase())).toList();
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          TextField(decoration: const InputDecoration(labelText: 'search'), onChanged: search),
          if (loading) const CircularProgressIndicator(),
          Expanded(
            child: ListView(children: [
              for (final n in shown) ListTile(title: Text(n), onTap: () {}),
            ]),
          ),
        ]),
      );
}

void main() {
  testWidgets('a reply that follows waits for search results and reports them back', (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(navigatorKey: key, navigatorObservers: [MusoCopilot.observer], home: const PeoplePage()));
    final backend = ScriptedBackend([
      {'say': '', 'follow': true, 'commands': [{'op': 'set', 'id': 'text:search', 'value': 'rahul'}]},
      {'say': 'Calling Rahul.', 'commands': []},
    ]);
    final session = CopilotSession.instance;
    session.dio.httpClientAdapter = backend;

    final cursor = <String?>[];
    void track() => cursor.add(pointer.value?.note);
    pointer.addListener(track);
    var done = false;
    session.send('call rahul').then((_) => done = true);
    for (var i = 0; i < 80 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(done, isTrue);
    expect(backend.sent.length, 2);
    final elements = (backend.sent[1]['snapshot'] as Map)['elements'] as List;
    final labels = elements.map((e) => (e as Map)['label']);
    expect(labels, contains('Rahul Demo'));
    expect(labels, isNot(contains('Asha Rao')));
    expect(session.history.last.text, 'Calling Rahul.');
    pointer.removeListener(track);
    expect(cursor.first, 'Typing “rahul”');
    expect(cursor.indexOf(null), cursor.length - 1, reason: 'the cursor waits with dots until the task ends');
    expect(cursor[cursor.length - 2], '');
    await session.close();
  });

  testWidgets('a plain question never shows the cursor; the panel stays with the answer', (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      builder: (context, child) => Stack(children: [if (child != null) child, const CopilotFloater()]),
      home: const PeoplePage(),
    ));
    await tester.tap(find.byIcon(Icons.auto_awesome));
    await tester.pump();
    final session = CopilotSession.instance;
    session.dio.httpClientAdapter = ScriptedBackend([
      {'say': 'Hello there.', 'commands': []},
    ]);
    final cursor = <PointerTarget?>[];
    void track() => cursor.add(pointer.value);
    pointer.addListener(track);
    double shown() => tester.widget<AnimatedOpacity>(find.ancestor(of: find.byType(TextField).last, matching: find.byType(AnimatedOpacity))).opacity;

    var done = false;
    session.send('hi').then((_) => done = true);
    await tester.pump();
    expect(shown(), 1, reason: 'stays while thinking');
    for (var i = 0; i < 30 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 2));
    pointer.removeListener(track);
    expect(cursor.whereType<PointerTarget>(), isEmpty);
    expect(shown(), 1);
    expect(find.text('Hello there.'), findsOneWidget);
    session.close();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a new request mid-task cancels the task under way and says so', (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(navigatorKey: key, navigatorObservers: [MusoCopilot.observer], home: const PeoplePage()));
    final backend = ScriptedBackend([
      {'say': '', 'follow': true, 'commands': [{'op': 'set', 'id': 'text:search', 'value': 'rahul'}]},
      {'say': 'Searching for Vikram.', 'commands': []},
    ]);
    final session = CopilotSession.instance;
    session.dio.httpClientAdapter = backend;

    session.send('find rahul');
    for (var i = 0; i < 20 && pointer.value == null; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(pointer.value, isNotNull, reason: 'the first task is acting');
    var done = false;
    session.send('cancel that, find vikram').then((_) => done = true);
    for (var i = 0; i < 60 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(backend.sent.length, 2, reason: 'the first task reports nothing more');
    expect(backend.sent[1]['text'], 'cancel that, find vikram');
    expect((backend.sent[1]['event'] as Map)['type'], 'interrupted');
    expect(session.history.last.text, 'Searching for Vikram.');
    session.close();
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}
