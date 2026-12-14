import 'package:flutter/material.dart';

/// Whether [w] draws anything a person could see.
bool isShown(Widget w) => switch (w) {
      Offstage(:final offstage) => !offstage,
      Visibility(:final visible) => visible,
      TickerMode(:final enabled) => enabled,
      Opacity(:final opacity) => opacity > 0,
      _ => !isPlaceholder(w),
    };

/// A loading placeholder (skeleton or shimmer packages): its texts are made up.
bool isPlaceholder(Widget w) {
  final name = w.runtimeType.toString();
  return name.startsWith('Skeleton') || name.startsWith('Shimmer');
}

String textOf(Text w) => (w.data ?? w.textSpan?.toPlainText() ?? '').trim();

List<String> textsOf(Element e, {int limit = 5}) {
  final out = <String>{};
  collectTexts(e, out, limit);
  return out.toList();
}

void collectTexts(Element e, Set<String> out, int limit) {
  if (out.length >= limit) return;
  final w = e.widget;
  if (!isShown(w)) return;
  if (w is Text) {
    final text = textOf(w);
    if (text.isNotEmpty) out.add(text);
    return;
  }
  e.visitChildElements((c) => collectTexts(c, out, limit));
}

/// Font size of each text under [e]; 0 when the Text sets none.
void textSizes(Element e, Map<String, double> out) {
  final w = e.widget;
  if (!isShown(w)) return;
  if (w is Text) {
    out.putIfAbsent(textOf(w), () => w.style?.fontSize ?? 0);
    return;
  }
  e.visitChildElements((c) => textSizes(c, out));
}

/// The text of a simple widget: a Text, possibly padded or aligned.
String? plainText(Widget w) => switch (w) {
      Text() => textOf(w),
      Padding(:final child?) || Align(:final child?) || SizedBox(:final child?) => plainText(child),
      _ => null,
    };

/// The label beside a checkbox or radio: the nearest wrapper holding exactly one text.
String? textNear(Element e) {
  String? found;
  var depth = 0;
  e.visitAncestorElements((a) {
    if (++depth > 4) return false;
    final texts = textsOf(a);
    if (texts.length == 1) found = texts.first;
    return texts.isEmpty;
  });
  return found;
}

/// The accessibility name of an icon-only control: a Semantics label, a Tooltip or
/// the icon's semanticLabel, inside it or around it (up to the first wrapper with text).
String? a11yLabel(Element e) {
  String? of(Widget w) {
    final label = switch (w) {
      Semantics(:final properties) => properties.label,
      Tooltip(:final message) => message,
      Icon(:final semanticLabel) => semanticLabel,
      Image(:final semanticLabel) => semanticLabel,
      _ => null,
    };
    return label == null || label.trim().isEmpty ? null : label.trim();
  }

  String? found;
  void visit(Element c) {
    found ??= of(c.widget);
    if (found == null) c.visitChildElements(visit);
  }

  visit(e);
  var depth = 0;
  if (found == null) {
    e.visitAncestorElements((a) {
      found = of(a.widget);
      return found == null && ++depth < 12 && textsOf(a, limit: 1).isEmpty;
    });
  }
  return found;
}

VoidCallback? tapOf(Widget w) => switch (w) {
      GestureDetector(:final onTap) => onTap,
      InkResponse(:final onTap) => onTap,
      ListTile(:final onTap) => onTap,
      ButtonStyleButton(:final onPressed) => onPressed,
      _ => null,
    };

VoidCallback? longPressOf(Widget w) => switch (w) {
      GestureDetector(:final onLongPress) => onLongPress,
      InkResponse(:final onLongPress) => onLongPress,
      ListTile(:final onLongPress) => onLongPress,
      _ => null,
    };

/// The real handler of a tappable: the innermost one that still wraps the same
/// texts, since apps often wrap whole widgets in a tap that only hides the keyboard.
/// Also tells whether it is enabled (a disabled button inside).
(VoidCallback, bool) innermostTap(Element e, VoidCallback outer, List<String> texts) {
  var best = outer;
  var enabled = true;
  void visit(Element c) {
    final w = c.widget;
    if (w is ButtonStyleButton && w.onPressed == null && textsOf(c).toSet().containsAll(texts)) {
      enabled = false;
      return;
    }
    final tap = tapOf(w);
    if (tap == null) return c.visitChildElements(visit);
    if (textsOf(c).toSet().containsAll(texts)) {
      best = tap;
      c.visitChildElements(visit);
    }
  }

  e.visitChildElements(visit);
  return (best, enabled);
}

/// Whether [e] wraps an input (then it is a form, not a button).
bool hasInput(Element e) {
  var found = false;
  void visit(Element c) {
    if (found) return;
    found = c.widget is EditableText || c.widget is RawChip;
    if (!found) c.visitChildElements(visit);
  }

  e.visitChildElements(visit);
  return found;
}

T? findBelow<T extends Widget>(Element e) {
  T? hit;
  void visit(Element c) {
    if (hit != null) return;
    final w = c.widget;
    if (w is T) {
      hit = w;
    } else {
      c.visitChildElements(visit);
    }
  }

  e.visitChildElements(visit);
  return hit;
}
