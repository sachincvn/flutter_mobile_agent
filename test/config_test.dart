import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';

class OrdersView extends StatelessWidget {
  const OrdersView({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  test('is off without a server URL', () {
    MusoCopilot.init(serverUrl: '', token: 't', navigatorKey: GlobalKey<NavigatorState>());
    expect(MusoCopilot.enabled, isFalse);
  });

  test('drops a trailing slash from the server URL', () {
    MusoCopilot.init(serverUrl: 'https://copilot.example.com/', token: 't', navigatorKey: GlobalKey<NavigatorState>());
    expect(MusoCopilot.serverUrl, 'https://copilot.example.com');
    expect(MusoCopilot.enabled, isTrue);
  });

  test('sends the app keys as headers only when given', () {
    MusoCopilot.init(serverUrl: 'http://x', token: 'tok', navigatorKey: GlobalKey<NavigatorState>());
    expect(MusoCopilot.headers, {'X-Voice-Token': 'tok'});
    MusoCopilot.init(
        serverUrl: 'http://x', token: 'tok', navigatorKey: GlobalKey<NavigatorState>(), llmApiKey: 'l');
    expect(MusoCopilot.headers, {'X-Voice-Token': 'tok', 'X-Llm-Api-Key': 'l'});
  });

  test('pages are classes named …Page or …Screen unless the app says otherwise', () {
    MusoCopilot.init(serverUrl: 'http://x', token: 't', navigatorKey: GlobalKey<NavigatorState>());
    expect(MusoCopilot.isPage(const OrdersView()), isFalse);
    MusoCopilot.init(
        serverUrl: 'http://x', token: 't', navigatorKey: GlobalKey<NavigatorState>(), isPage: (w) => w is OrdersView);
    expect(MusoCopilot.isPage(const OrdersView()), isTrue);
  });

  test('panel text, theme and speech language are the app\'s to set', () {
    const theme = CopilotTheme(accent: Colors.indigo, panelRadius: 8, launcherIcon: Icons.mic);
    MusoCopilot.init(
      serverUrl: 'http://x',
      token: 't',
      navigatorKey: GlobalKey<NavigatorState>(),
      title: 'Helper',
      hint: 'Say what to do',
      theme: theme,
      speechLocale: 'hi_IN',
    );
    expect([MusoCopilot.title, MusoCopilot.hint, MusoCopilot.theme, MusoCopilot.speechLocale],
        ['Helper', 'Say what to do', theme, 'hi_IN']);
  });

  test('without a theme the copilot takes the app\'s colour scheme', () {
    final scheme = ColorScheme.fromSeed(seedColor: Colors.deepOrange);
    final theme = CopilotTheme.fromColorScheme(scheme);
    expect([theme.accent, theme.onAccent, theme.surface, theme.text, theme.error],
        [scheme.primary, scheme.onPrimary, scheme.surface, scheme.onSurface, scheme.error]);
    expect(theme.copyWith(panelRadius: 4).panelRadius, 4);
    expect(theme.copyWith(panelRadius: 4).accent, scheme.primary);
  });
}
