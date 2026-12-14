import 'package:flutter/material.dart';

import 'core/control.dart';
import 'core/route_observer.dart';
import 'data/page_data.dart';
import 'ui/copilot_theme.dart';

/// Setup, once, in the app's `main.dart`.
class MusoCopilot {
  MusoCopilot._();

  /// Add to `MaterialApp.navigatorObservers`.
  static final CopilotRouteObserver observer = CopilotRouteObserver();

  static String _serverUrl = '';
  static String _token = '';
  static String _llmApiKey = '';
  static GlobalKey<NavigatorState>? _navigatorKey;
  static Map<String, WidgetBuilder> _routes = const {};
  static Map<String, VoidCallback> _tabs = const {};
  static List<CopilotAdapter> _adapters = const [];
  static bool? Function(Widget chip)? _chipSelected;
  static bool Function(Widget widget) _isPage = _namedPageOrScreen;
  static String _title = 'Assistant';
  static String _hint = 'Ask anything';
  static CopilotTheme? _theme;
  static String _speechLocale = 'en_US';

  /// - [serverUrl], [token]: the copilot backend and its access token.
  /// - [llmApiKey]: the app's own Claude key, sent to the backend with
  ///   each request; without it the backend uses its own.
  /// - [routes]: pages the copilot may open directly, by page class name.
  /// - [tabs]: pages that are tabs of the first page (bottom navigation); opening one
  ///   goes back to the first page and calls the app's own tab switch.
  /// - [adapters]: readers for the app's own widgets.
  /// - [chipSelected]: tells whether a chip is selected when the app shows it only by style.
  /// - [isPage]: tells which widget is a page; by default a class named `…Page` or `…Screen`.
  /// - [title]: the launcher's name for screen readers. [hint]: the empty field's text; keep it short.
  /// - [theme]: colours and launcher; by default the app's own colour scheme.
  /// - [speechLocale]: language of the phone's own speech engines (fallback when the
  ///   live call is unavailable), e.g. `en_IN`.
  static void init({
    required String serverUrl,
    required String token,
    required GlobalKey<NavigatorState> navigatorKey,
    String llmApiKey = '',
    Map<String, WidgetBuilder> routes = const {},
    Map<String, VoidCallback> tabs = const {},
    List<CopilotAdapter> adapters = const [],
    bool? Function(Widget chip)? chipSelected,
    bool Function(Widget widget)? isPage,
    String? title,
    String? hint,
    CopilotTheme? theme,
    String? speechLocale,
  }) {
    _serverUrl = serverUrl.endsWith('/') ? serverUrl.substring(0, serverUrl.length - 1) : serverUrl;
    _token = token;
    _llmApiKey = llmApiKey;
    _navigatorKey = navigatorKey;
    _routes = routes;
    _tabs = tabs;
    _adapters = adapters;
    _chipSelected = chipSelected;
    _isPage = isPage ?? _namedPageOrScreen;
    _title = title ?? _title;
    _hint = hint ?? _hint;
    _theme = theme;
    _speechLocale = speechLocale ?? _speechLocale;
    if (enabled) PageData.install();
  }

  /// On only when set up with a server URL.
  static bool get enabled => _serverUrl.isNotEmpty && _navigatorKey != null;

  static String get serverUrl => _serverUrl;
  static String get token => _token;

  /// Headers for every request to the backend.
  static Map<String, String> get headers => {
        'X-Voice-Token': _token,
        if (_llmApiKey.isNotEmpty) 'X-Llm-Api-Key': _llmApiKey,
      };
  static NavigatorState? get navigator => _navigatorKey?.currentState;
  static Map<String, WidgetBuilder> get routes => _routes;
  static Map<String, VoidCallback> get tabs => _tabs;
  static List<CopilotAdapter> get adapters => _adapters;
  static bool? Function(Widget chip)? get chipSelected => _chipSelected;
  static bool isPage(Widget widget) => _isPage(widget);
  static String get title => _title;
  static String get hint => _hint;
  static CopilotTheme? get theme => _theme;
  static String get speechLocale => _speechLocale;
}

bool _namedPageOrScreen(Widget widget) {
  final type = widget.runtimeType.toString().split('<').first;
  return type.endsWith('Page') || type.endsWith('Screen');
}
