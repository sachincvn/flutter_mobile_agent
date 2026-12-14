import 'package:flutter/material.dart';

import '../../actions/gestures.dart';
import '../../core/control.dart';
import '../tree.dart';

CopilotControl buttonControl(String label, VoidCallback onTap, {bool enabled = true, VoidCallback? longPress}) {
  final c = CopilotControl(kind: 'button', label: label, enabled: enabled, act: _call(onTap));
  if (longPress != null) c.gestures['long_press'] = _call(longPress);
  return c;
}

/// A row in a scrolling list, named by its largest real text (the person's name, not
/// initials or a badge); its other texts are its value.
CopilotControl listItemControl(Element e, List<String> texts, VoidCallback onTap, {VoidCallback? longPress}) {
  bool real(String t) => t.length > 2 && t.contains(RegExp('[a-z]'));
  final sizes = <String, double>{};
  textSizes(e, sizes);
  String? name;
  for (final t in texts.where(real)) {
    if (name == null || (sizes[t] ?? 0) > (sizes[name] ?? 0)) name = t;
  }
  name ??= texts.firstWhere((t) => t.length > 2, orElse: () => texts.first);
  final c = CopilotControl(
    kind: 'item',
    label: name,
    value: texts.where((t) => t != name && t.length > 2).join(' · '),
    act: _call(onTap),
  );
  if (longPress != null) c.gestures['long_press'] = _call(longPress);
  return c;
}

/// A row that can only be swiped.
CopilotControl swipeOnlyItem(List<String> texts) => CopilotControl(
      kind: 'item',
      label: texts.first,
      value: texts.skip(1).join(' · '),
      act: (_) async => 'this row is swiped, not tapped',
    );

/// Adds the swipes a Dismissible allows (left-to-right layouts).
void addSwipes(Element e, Dismissible w, CopilotControl c) {
  final dir = w.direction;
  if (dir == DismissDirection.endToStart || dir == DismissDirection.horizontal) {
    c.gestures['swipe_left'] = (_) => drag(e, -0.8);
  }
  if (dir == DismissDirection.startToEnd || dir == DismissDirection.horizontal) {
    c.gestures['swipe_right'] = (_) => drag(e, 0.8);
  }
}

/// An area the user swipes sideways, such as a page that moves to the next or previous
/// record; named `page`. The swipe calls its drag-end callback with a fling's velocity.
CopilotControl pageSwipe(GestureDragEndCallback onEnd) {
  ControlAction fling(double dx) => (_) async {
        onEnd(DragEndDetails(velocity: Velocity(pixelsPerSecond: Offset(dx, 0)), primaryVelocity: dx));
        return null;
      };
  final c = CopilotControl(kind: 'button', label: 'page', act: (_) async => 'the page is swiped, not tapped');
  c.gestures['swipe_left'] = fling(-1500);
  c.gestures['swipe_right'] = fling(1500);
  return c;
}

ControlAction _call(VoidCallback f) => (_) async {
      f();
      return null;
    };
