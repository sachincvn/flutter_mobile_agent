import 'package:flutter/widgets.dart';

/// Acts on a control with [value]. Returns a problem to report, or null.
typedef ControlAction = Future<String?> Function(Object? value);

/// Something on screen the copilot can read and act on.
class CopilotControl {
  CopilotControl({
    required this.kind,
    required this.label,
    required this.act,
    this.value,
    this.options = const [],
    this.multi = false,
    this.enabled = true,
    this.truncated = false,
  });

  /// `text`, `choice`, `toggle`, `button` or `item` (a row in a list).
  final String kind;
  final String label;
  final Object? value;
  final List<String> options;
  final bool multi;
  final bool enabled;

  /// [options] is not the full list; [act] matches other names itself.
  final bool truncated;

  /// Sets the value, or taps for a button or item.
  final ControlAction act;

  /// Other ways to act on it: `long_press`, `swipe_left`, `swipe_right`.
  final Map<String, ControlAction> gestures = {};

  /// Filled in by the screen reader.
  String section = '';
  String id = '';
  bool required = false;
  BuildContext? context;
}

/// Reads one of the app's own widgets that the built-in rules cannot. Returns its
/// controls, an empty list to hide it, or null when the widget is not this adapter's.
typedef CopilotAdapter = List<CopilotControl>? Function(Widget widget, String section);
