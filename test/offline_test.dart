import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/conversation/backend.dart';
import 'package:muso_copilot/src/conversation/session.dart';

/// Fails to connect [failures] times, then answers.
class FlakyBackend implements HttpClientAdapter {
  FlakyBackend(this.failures);
  int failures;
  int calls = 0;
  Map<String, dynamic> headers = {};

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    calls++;
    headers = options.headers;
    if (failures-- > 0) {
      throw DioException.connectionError(requestOptions: options, reason: 'no route to host');
    }
    return ResponseBody.fromString(jsonEncode({'say': 'Hello.', 'commands': [], 'end': false}), 200,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<void> sendHi(WidgetTester tester, CopilotSession session) async {
    var done = false;
    session.send('hi').then((_) => done = true);
    for (var i = 0; i < 40 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(done, isTrue);
  }

  testWidgets('a request that never reached the server is sent once more', (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://192.168.1.5:8790', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold(body: Text('home'))));
    final session = CopilotSession.instance;

    final blip = FlakyBackend(1);
    session.dio.httpClientAdapter = blip;
    await sendHi(tester, session);
    expect(blip.calls, 2);
    expect(session.problem, isNull);
    expect(session.history.last.text, 'Hello.');

    // Down for good: says where it tried.
    final down = FlakyBackend(9);
    session.dio.httpClientAdapter = down;
    await sendHi(tester, session);
    expect(down.calls, 2);
    expect(session.problem, contains('192.168.1.5:8790'));
    await session.close();
  });

  testWidgets("the app's own Claude key goes to the server with each request", (tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key, llmApiKey: 'sk-app');
    await tester.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold(body: Text('home'))));
    final backend = FlakyBackend(0);
    CopilotSession.instance.dio.httpClientAdapter = backend;
    await sendHi(tester, CopilotSession.instance);
    expect(backend.headers['X-Llm-Api-Key'], 'sk-app');
    await CopilotSession.instance.close();
  });

  test('the timing line splits a turn into server, Claude and network', () {
    expect(timing(3400, 'claude;dur=2100;desc="2 calls", total;dur=2600'),
        'turn 3.4s = server 2.6s (claude 2.1s, 2 calls) + network 0.8s');
    expect(timing(900, null), 'turn 0.9s');
  });

  test("each turn carries the phone's local time with its offset", () {
    expect(localNow(DateTime.utc(2026, 12, 12, 11, 38)), '2026-12-12T11:38:00+00:00');
    expect(localNow(), matches(RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d\d:\d\d$')));
  });

  test('a list reply is spoken as sentences', () {
    expect(spoken('He is interested.\n- Status: Pending\n- Calls: 5'), 'He is interested. Status: Pending. Calls: 5.');
  });

  test('speech starts on whole sentences only, never mid-number', () {
    const text = 'Budget is 2.5 crore. He wants a call';
    expect(sentencesEnd(text, 0), 'Budget is 2.5 crore.'.length);
    expect(sentencesEnd('Status: Pending', 0), 0);
    expect(sentencesEnd('- Status: Pending\n- Calls', 0), '- Status: Pending\n'.length);
  });
}
