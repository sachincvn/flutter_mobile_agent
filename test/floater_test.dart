import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/conversation/session.dart';
import 'package:muso_copilot/src/core/pointer.dart';

void main() {
  testWidgets('floater opens, shows typed text and the conversation', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    // The app's own field theme (white text) must not hide what is typed.
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      theme: ThemeData(
        inputDecorationTheme: const InputDecorationTheme(filled: true, fillColor: Colors.black, border: OutlineInputBorder()),
        textTheme: const TextTheme(titleMedium: TextStyle(color: Colors.white), bodyLarge: TextStyle(color: Colors.white)),
      ),
      builder: (context, child) => Stack(children: [if (child != null) child, const CopilotFloater()]),
      home: const Scaffold(body: Text('page')),
    ));

    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    await tester.tap(find.byIcon(Icons.auto_awesome), warnIfMissed: true);
    await tester.pump();
    expect(find.text(MusoCopilot.hint), findsOneWidget);

    expect(find.bySemanticsLabel('Talk instead'), findsOneWidget);
    expect(find.bySemanticsLabel('Send'), findsNothing);
    await tester.enterText(find.byType(TextField), 'add a lead');
    await tester.pump();
    expect(find.bySemanticsLabel('Send'), findsOneWidget, reason: 'typing turns the mic into send');
    expect(find.bySemanticsLabel('Talk instead'), findsNothing);
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(editable.controller.text, 'add a lead');
    expect(editable.style.color, isNot(Colors.white));

    CopilotSession.instance.history
      ..add(const ChatMessage(true, 'add a lead'))
      ..add(const ChatMessage(false, 'What is the name?'));
    CopilotSession.instance.dismissProblem(); // notifies listeners
    await tester.pump();
    expect(find.text('What is the name?'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('End conversation'));
    await tester.pump();
    expect(CopilotSession.instance.history, isEmpty);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets("the launcher follows the app's colours, or the theme the app gives", (tester) async {
    final key = GlobalKey<NavigatorState>();
    Color launcherColor() =>
        tester.widget<Material>(find.byWidgetPredicate((w) => w is Material && w.shape is CircleBorder)).color!;
    Future<void> pump(ThemeData appTheme) => tester.pumpWidget(MaterialApp(
          navigatorKey: key,
          theme: appTheme,
          builder: (context, child) => Stack(children: [if (child != null) child, const CopilotFloater()]),
          home: const Scaffold(body: Text('page')),
        ));

    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    final appTheme = ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.purple));
    await pump(appTheme);
    expect(launcherColor(), appTheme.colorScheme.primary);

    MusoCopilot.init(
      serverUrl: 'http://test',
      token: 't',
      navigatorKey: key,
      theme: const CopilotTheme(accent: Colors.teal, launcherIcon: Icons.support_agent),
    );
    await tester.pumpWidget(const SizedBox());
    await pump(appTheme);
    expect(launcherColor(), Colors.teal);
    expect(find.byIcon(Icons.support_agent), findsOneWidget);
  });

  testWidgets('the panel fades away while the copilot acts and comes back after', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      builder: (context, child) => Stack(children: [if (child != null) child, const CopilotFloater()]),
      home: const Scaffold(body: Text('page')),
    ));
    await tester.tap(find.byIcon(Icons.auto_awesome));
    await tester.pump();
    double shown() => tester.widget<AnimatedOpacity>(find.ancestor(of: find.byType(TextField), matching: find.byType(AnimatedOpacity))).opacity;
    expect(shown(), 1);

    pointer.value = const PointerTarget(Rect.fromLTWH(20, 300, 100, 40), 'Tapping Save');
    await tester.pump();
    expect(shown(), 0);
    pointer.value = null;
    await tester.pump(const Duration(milliseconds: 500));
    expect(shown(), 0, reason: 'stays away between steps');
    await tester.pump(const Duration(seconds: 1));
    expect(shown(), 1);
  });

  testWidgets('a task that acted shows its answer on the cursor and closes the panel; a plain answer stays in the panel', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      builder: (context, child) => Stack(children: [if (child != null) child, const CopilotFloater()]),
      home: const Scaffold(body: Text('page')),
    ));
    await tester.tap(find.byIcon(Icons.auto_awesome));
    await tester.pump();
    final session = CopilotSession.instance;
    pointer.value = const PointerTarget(Rect.fromLTWH(20, 300, 100, 40), 'Tapping Call');
    await tester.pump();
    pointer.value = null;
    session.history
      ..add(const ChatMessage(true, 'call Rahul'))
      ..add(ChatMessage(false, 'Calling ${'Rahul'}.'));
    session.dismissProblem();
    await tester.pump();
    expect(find.byType(TextField), findsNothing, reason: 'closed to the launcher');
    expect(pointer.value?.note, 'Calling Rahul.');
    expect(find.text('Calling Rahul.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(pointer.value, isNull);

    await tester.pump(const Duration(seconds: 2));
    session.history
      ..add(const ChatMessage(true, 'how many leads'))
      ..add(ChatMessage(false, '${'42'} leads.'));
    session.dismissProblem();
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget, reason: 'no action: the answer shows in the panel');
    expect(pointer.value, isNull, reason: 'no cursor without an action');

    session.history.add(ChatMessage(false, 'Which ${'Rahul'}?'));
    session.dismissProblem();
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget, reason: 'a question opens the panel');
    session.close();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('while the user is typing the panel stays open, even when a task ends', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      builder: (context, child) => Stack(children: [if (child != null) child, const CopilotFloater()]),
      home: const Scaffold(body: Text('page')),
    ));
    await tester.tap(find.byIcon(Icons.auto_awesome));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'and then');
    await tester.pump();
    final session = CopilotSession.instance;
    session.history.add(ChatMessage(false, 'Saved${'.'}'));
    session.dismissProblem();
    pointer.value = const PointerTarget(Rect.fromLTWH(20, 300, 100, 40), 'Tapping Save');
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.widget<AnimatedOpacity>(find.ancestor(of: find.byType(TextField), matching: find.byType(AnimatedOpacity))).opacity, 1);
    pointer.value = null;
    session.close();
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('while the copilot works the launcher opens the panel and the task goes on', (tester) async {
    final key = GlobalKey<NavigatorState>();
    MusoCopilot.init(serverUrl: 'http://test', token: 't', navigatorKey: key);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      builder: (context, child) => Stack(children: [if (child != null) child, const CopilotFloater()]),
      home: const Scaffold(body: Text('page')),
    ));
    const step = PointerTarget(Rect.fromLTWH(20, 300, 100, 40), 'Tapping Save');
    pointer.value = step;
    await tester.pump();
    await tester.tap(find.byIcon(Icons.auto_awesome));
    await tester.pump(const Duration(milliseconds: 300));
    double shown() => tester.widget<AnimatedOpacity>(find.ancestor(of: find.byType(TextField), matching: find.byType(AnimatedOpacity))).opacity;
    expect(shown(), 1, reason: 'opened while the copilot works, it stays');
    expect(pointer.value, step, reason: 'the task goes on');
    pointer.value = null;
    CopilotSession.instance.close();
    await tester.pump(const Duration(seconds: 2));
  });
}

