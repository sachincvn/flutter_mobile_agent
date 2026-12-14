import 'package:flutter/widgets.dart';

/// Tracks the root navigator's routes, bottom to top.
class CopilotRouteObserver extends NavigatorObserver {
  final List<Route<dynamic>> stack = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => stack.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => stack.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => stack.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : stack.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      stack[i] = newRoute;
    } else if (newRoute != null) {
      stack.add(newRoute);
    }
  }

  /// The top page and any dialogs or sheets above it.
  List<ModalRoute<dynamic>> get visible {
    final out = <ModalRoute<dynamic>>[];
    for (final route in stack.reversed) {
      if (route is! ModalRoute) continue;
      out.insert(0, route);
      if (route is PageRoute) break;
    }
    return out;
  }
}
