import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/conversation/session.dart';

/// Answers each POST with the next reply and keeps what the app sent.
class FakeBackend implements HttpClientAdapter {
  FakeBackend(this.replies);
  final List<Map<String, Object?>> replies;
  final sent = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    sent.add(options.data as Map<String, dynamic>);
    return ResponseBody.fromString(jsonEncode(replies.removeAt(0)), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('waits while the user does a step by hand, then carries on by itself', (tester) async {
    // No text-to-speech engine in tests.
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    final backend = FakeBackend([
      {'say': 'Please pick the location.', 'commands': [], 'end': false, 'wait': true},
      {'say': 'Got the location. Shall I save?', 'commands': [], 'end': false, 'wait': false},
    ]);
    final session = CopilotSession.instance..dio.httpClientAdapter = backend;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: const Scaffold(body: Column(children: [Text('location'), TextField()])),
    ));

    var sentFirst = false;
    session.send('add the location').then((_) => sentFirst = true);
    for (var i = 0; i < 50 && !sentFirst; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(sentFirst, isTrue);
    expect(session.waiting, isTrue);
    expect(backend.sent, hasLength(1));

    // Nothing changes: it keeps waiting, says nothing.
    await tester.pump(const Duration(seconds: 3));
    expect(backend.sent, hasLength(1));

    // The user types; once it holds still for a check, the app reports it.
    await tester.enterText(find.byType(TextField), 'Baner, Pune');
    await tester.pump(const Duration(seconds: 1));
    expect(backend.sent, hasLength(1), reason: 'reports only after the change settles');
    for (var i = 0; i < 20 && backend.sent.length < 2; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(backend.sent, hasLength(2));
    final event = backend.sent.last['event'] as Map;
    expect(event['type'], 'user_done');
    expect(event['changed'], contains(startsWith('text:')));
    for (var i = 0; i < 10 && session.history.last.text != 'Got the location. Shall I save?'; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(session.history.last.text, 'Got the location. Shall I save?');
    // One reply bubble: each step replaces the one before.
    expect(session.history.map((m) => m.fromUser), [true, false]);
    expect(session.waiting, isFalse);
    await session.close();
  });

  testWidgets('the keyboard closes when the reply needs no answer, stays for a question', (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    final backend = FakeBackend([
      {'say': 'Which source should I pick?', 'commands': [], 'end': false},
      {'say': 'Done, the filter is applied.', 'commands': [], 'end': false},
    ]);
    final session = CopilotSession.instance..dio.httpClientAdapter = backend;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      navigatorObservers: [MusoCopilot.observer],
      home: const Scaffold(body: TextField()),
    ));
    Future<void> say(String text) async {
      await tester.showKeyboard(find.byType(TextField));
      var done = false;
      session.send(text).then((_) => done = true);
      for (var i = 0; i < 50 && !done; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    bool typing() => tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
    await say('filter leads');
    expect(typing(), isTrue, reason: 'a question: keep typing');
    await say('facebook');
    expect(typing(), isFalse, reason: 'done: keyboard closed');
    await session.close();
  });
}
