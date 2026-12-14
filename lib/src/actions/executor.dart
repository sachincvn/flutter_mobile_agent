import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../copilot.dart';
import '../core/control.dart';
import '../core/pointer.dart';
import '../data/page_data.dart';
import '../screen/reader.dart';
import '../screen/tree.dart';
import 'outcome.dart';

const _fieldPause = Duration(milliseconds: 120);
const _pointPause = Duration(milliseconds: 380);
const _nextPointPause = Duration(milliseconds: 260);
const _resultsPause = 400;
const _pressTimeout = Duration(seconds: 10);
const _loadTimeout = Duration(seconds: 5);
const _maxAppeared = 12;

/// Runs the backend's commands on the live screen, one by one, reading the screen
/// again before each (a choice can reveal new fields).
///
/// Commands: `{op: set, id, value}`, `{op: press, id, how?}` (how: `tap`,
/// `long_press`, `swipe_left`, `swipe_right`), `{op: open, screen}` and
/// `{op: read, ids}` (page data, sent back in the report).
///
/// [awaitResults]: the backend continues from what these commands bring up (search
/// results, a filtered list), so wait for the app to load them before reporting.
Future<Outcome> run(List<dynamic> commands, {bool awaitResults = false}) async {
  final outcome = Outcome();
  final first = discover().controls;
  final before = first.map((c) => c.id).toSet();
  final total = Stopwatch()..start();
  final steps = <String>[];
  for (final raw in inPageOrder(commands, [for (final c in first) c.id])) {
    final cmd = Map<String, Object?>.from(raw as Map);
    final op = cmd['op'];
    final step = Stopwatch()..start();
    try {
      if (op == 'read') {
        _read(cmd['ids'], outcome);
        continue;
      }
      if (op == 'open') {
        await _open(cmd['screen'] as String? ?? '', outcome);
        continue;
      }
      final id = cmd['id'] as String? ?? '';
      final problem = await _act(op, id, cmd, outcome, steps.isEmpty ? _pointPause : _nextPointPause);
      outcome.results.add({'op': op, 'id': id, 'ok': problem == null, if (problem != null) 'error': problem});
    } catch (e) {
      outcome.results.add({'op': op, 'id': cmd['id'], 'ok': false, 'error': 'app error: $e'});
    } finally {
      steps.add('$op ${_secs(step)}');
    }
  }
  final acted = commands.any((c) => c is Map && c['op'] != 'read');
  pointer.value = awaitResults && acted ? PointerTarget.thinking : null;
  if (awaitResults && acted) {
    final wait = Stopwatch()..start();
    await _settle(_resultsPause);
    outcome.stillLoading = await _whileLoading();
    steps.add('results ${_secs(wait)}');
  }
  outcome.newFields = discover().controls.map((c) => c.id).toSet().difference(before).isNotEmpty;
  if (steps.isNotEmpty) debugPrint('COPILOT timing: app ${_secs(total)} (${steps.join(', ')})');
  return outcome;
}

void _read(Object? ids, Outcome outcome) {
  for (final id in ids is List ? ids : const []) {
    final data = PageData.byId('$id');
    outcome.results.add(data == null
        ? {'op': 'read', 'id': id, 'ok': false, 'error': 'no longer loaded'}
        : {'op': 'read', 'id': id, 'ok': true, 'data': shrink(data.json)});
  }
}

String _secs(Stopwatch w) => '${(w.elapsedMilliseconds / 1000).toStringAsFixed(1)}s';

Future<String?> _act(Object? op, String id, Map<String, Object?> cmd, Outcome outcome, Duration pause) async {
  final control = discover().byId(id);
  if (control == null) return 'not on screen any more';
  if (!control.enabled) return 'disabled';
  await _reveal(control.context);
  await _point(control.context, _note(op, cmd, control), pause);
  if (op != 'press') {
    HapticFeedback.selectionClick();
    final problem = await control.act(cmd['value']);
    await _settle(150);
    await Future<void>.delayed(_fieldPause);
    return problem;
  }
  final how = cmd['how'] as String? ?? 'tap';
  final ControlAction? action = how == 'tap' ? control.act : control.gestures[how];
  if (action == null) return 'cannot $how this';
  HapticFeedback.lightImpact();
  final problem = await _press(action, outcome);
  debugPrint('COPILOT $how ${control.kind == 'item' ? 'a list row' : id}: changed=${outcome.screenChanged} '
      'appeared=${outcome.appeared.length} loading=${outcome.stillLoading} screen=${discover().screen}');
  return problem;
}

/// Fills top to bottom, as a person would: each run of `set` commands is sorted by the
/// fields' order on the page; presses and opens keep their place.
List<dynamic> inPageOrder(List<dynamic> commands, List<String> pageIds) {
  int rank(dynamic c) {
    final i = pageIds.indexOf((c as Map)['id'] as String? ?? '');
    return i < 0 ? pageIds.length : i;
  }

  final out = <dynamic>[];
  var run = <dynamic>[];
  void flush() {
    final indexed = [for (var i = 0; i < run.length; i++) (i, run[i])];
    indexed.sort((a, b) {
      final r = rank(a.$2).compareTo(rank(b.$2));
      return r != 0 ? r : a.$1.compareTo(b.$1);
    });
    out.addAll(indexed.map((e) => e.$2));
    run = [];
  }

  for (final c in commands) {
    if ((c as Map)['op'] == 'set') {
      run.add(c);
    } else {
      flush();
      out.add(c);
    }
  }
  flush();
  return out;
}

/// Acts, then waits until the app is done (a save shows loading, then a message or
/// closes the page), collecting every text that appears meanwhile.
Future<String?> _press(ControlAction action, Outcome outcome) async {
  final textsBefore = visibleTexts();
  final routeBefore = MusoCopilot.observer.visible.whereType<PageRoute>().lastOrNull;
  final pageBefore = discover().screen;
  final seen = <String>{};
  void collect() {
    final fresh = visibleTexts().difference(textsBefore).where((t) => t.length <= 160 && !seen.contains(t)).toList();
    seen.addAll(fresh);
    outcome.appeared.addAll(fresh);
  }

  final problem = await action(null);
  outcome.pressedOrOpened = true;
  final started = DateTime.now();
  var quiet = 0;
  while (true) {
    await _settle(300);
    final count = outcome.appeared.length;
    collect();
    final routeNow = MusoCopilot.observer.visible.whereType<PageRoute>().lastOrNull;
    if (!identical(routeNow, routeBefore) || discover().screen != pageBefore) {
      outcome.screenChanged = true;
      await _settle(400);
      outcome.stillLoading = await _whileLoading();
      collect();
      break;
    }
    final busy = _loading();
    quiet = busy || outcome.appeared.length > count ? 0 : quiet + 1;
    if (!busy && quiet >= (outcome.appeared.isEmpty ? 6 : 2)) break;
    if (DateTime.now().difference(started) >= _pressTimeout) {
      outcome.stillLoading = busy;
      break;
    }
  }
  if (outcome.appeared.length > _maxAppeared) outcome.appeared.removeRange(_maxAppeared, outcome.appeared.length);
  return problem;
}

Future<void> _open(String screen, Outcome outcome) async {
  final builder = MusoCopilot.routes[screen];
  final tab = MusoCopilot.tabs[screen];
  final nav = MusoCopilot.navigator;
  if ((builder == null && tab == null) || nav == null) {
    outcome.results.add({'op': 'open', 'screen': screen, 'ok': false, 'error': 'not a registered screen'});
    return;
  }
  if (tab != null) {
    nav.popUntil((route) => route.isFirst);
    tab();
  } else {
    nav.push(MaterialPageRoute<void>(builder: builder!));
  }
  await _settle(700);
  outcome.stillLoading = await _whileLoading();
  outcome.pressedOrOpened = true;
  outcome.results.add({'op': 'open', 'screen': screen, 'ok': true});
}

/// A loading indicator anywhere on screen, including overlays outside any route.
bool _loading() {
  var found = false;
  void visit(Element e) {
    if (found) return;
    final w = e.widget;
    if ((w is TickerMode && !w.enabled) || (w is Offstage && w.offstage)) return;
    found = w is ProgressIndicator || isPlaceholder(w);
    if (!found) e.visitChildElements(visit);
  }

  final nav = MusoCopilot.navigator?.context;
  if (nav is Element) visit(nav);
  return found;
}

/// Waits while something is loading; true if it still was at the timeout.
Future<bool> _whileLoading() async {
  final until = DateTime.now().add(_loadTimeout);
  while (_loading()) {
    if (DateTime.now().isAfter(until)) return true;
    await _settle(250);
  }
  return false;
}

/// Scrolls the control into the upper part of the screen (the panel covers the bottom).
Future<void> _reveal(BuildContext? context) async {
  if (context == null || !context.mounted || Scrollable.maybeOf(context) == null) return;
  await Scrollable.ensureVisible(context, alignment: 0.25, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
}

/// Shows the user where the copilot acts, and what it does, before it does.
Future<void> _point(BuildContext? context, String note, Duration pause) async {
  final box = context != null && context.mounted ? context.findRenderObject() : null;
  if (box is! RenderBox || !box.attached || !box.hasSize) return;
  pointer.value = PointerTarget(box.localToGlobal(Offset.zero) & box.size, note);
  await Future<void>.delayed(pause);
}

String _note(Object? op, Map<String, Object?> cmd, CopilotControl control) {
  String short(String s) => s.length > 28 ? '${s.substring(0, 27)}…' : s;
  final name = short(control.label);
  final value = cmd['value'];
  if (op != 'press') {
    return switch (value) {
      null => 'Clearing $name',
      true => 'Turning on $name',
      false => 'Turning off $name',
      String v when control.kind == 'text' => 'Typing “${short(v)}”',
      String v => 'Choosing ${short(v)}',
      List v => 'Choosing ${short(v.join(', '))}',
      _ => 'Filling $name',
    };
  }
  return switch (cmd['how']) {
    'long_press' => 'Holding $name',
    'swipe_left' || 'swipe_right' => 'Swiping $name',
    _ when control.kind == 'item' => 'Opening $name',
    _ => 'Tapping $name',
  };
}

Future<void> _settle(int ms) async {
  await WidgetsBinding.instance.endOfFrame;
  await Future<void>.delayed(Duration(milliseconds: ms));
  await WidgetsBinding.instance.endOfFrame;
}
