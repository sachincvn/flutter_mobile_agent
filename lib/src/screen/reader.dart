import 'package:flutter/material.dart';

import '../copilot.dart';
import '../core/control.dart';
import 'controls/buttons.dart';
import 'controls/dialogs.dart';
import 'controls/fields.dart';
import 'snapshot.dart';
import 'tree.dart';

/// Reads the visible page and any dialog or sheet above it.
ScreenSnapshot discover() {
  final reader = _Reader();
  var screen = 'unknown';
  for (final route in MusoCopilot.observer.visible) {
    final ctx = route.subtreeContext;
    if (ctx is! Element) continue;
    reader.section = '';
    if (route is PopupRoute) reader.controls.clear();
    reader.walk(ctx);
    if (route is PageRoute && reader.page != null) screen = reader.page!;
  }
  return ScreenSnapshot(screen, reader.controls, reader.errors);
}

/// Every visible text, to spot what an action made appear (snackbars, errors).
Set<String> visibleTexts() {
  final out = <String>{};
  final nav = MusoCopilot.navigator?.context;
  if (nav is Element) collectTexts(nav, out, 1000);
  return out;
}

class _Reader {
  final controls = <CopilotControl>[];
  final errors = <String>[];
  String section = '';
  String _previousSection = '';
  String? page;

  Element? _at;
  String? _fieldError;
  bool _headingStarred = false;
  bool _inItem = false;

  void walk(Element e) {
    final w = e.widget;
    if (!isShown(w)) return;
    _at = e;
    if (MusoCopilot.isPage(w)) page = w.runtimeType.toString().split('<').first;

    if (e is StatefulElement && e.state is FormFieldState) return _formField(e, e.state as FormFieldState);
    if (w is ModalBarrier) return controls.clear();
    if (e is StatefulElement && e.state is ScrollableState) _moreBelow(e, e.state as ScrollableState);
    if (w is DatePickerDialog) return _add(dateDialogControl(e, w));
    if (w is TimePickerDialog) return _add(timeDialogControl(e, w));

    for (final adapter in MusoCopilot.adapters) {
      final found = adapter(w, section);
      if (found != null) return found.forEach(_add);
    }

    switch (w) {
      case TextField():
        return _textField(w, e);
      case RawChip():
        return _add(chipControl(w, e));
      case Checkbox() || Switch() || CheckboxListTile() || SwitchListTile():
        return _add(switchControl(e, section));
      case Radio() || RadioListTile():
        return _add(radioControl(e));
      case DropdownButton():
        return _add(dropdownControl(e, section));
      case Dismissible():
        return _dismissible(e, w);
      case FloatingActionButton(:final onPressed?):
        return _add(buttonControl(w.tooltip ?? a11yLabel(e) ?? 'floating action', onPressed));
      case FloatingActionButton():
        return;
      case IconButton(:final onPressed):
        final label = (w.tooltip ?? '').isNotEmpty ? w.tooltip : a11yLabel(e);
        if (onPressed != null && label != null) _add(buttonControl(label, onPressed));
        return;
      case ButtonStyleButton(:final onPressed):
        final texts = textsOf(e);
        if (texts.length == 1) _add(buttonControl(texts.first, onPressed ?? () {}, enabled: onPressed != null));
        return;
      case Text():
        return _heading(textOf(w));
    }

    if (w case GestureDetector(onTap: null, :final onHorizontalDragEnd?) when _coversPage(e)) _add(pageSwipe(onHorizontalDragEnd));
    final onTap = switch (w) {
      GestureDetector(:final onTap) || InkResponse(:final onTap) || ListTile(:final onTap) => onTap,
      _ => null,
    };
    if (onTap != null && !hasInput(e) && _tappable(e, w, onTap)) return;
    e.visitChildElements(walk);
  }

  /// Framework widgets swipe too (a row's Dismissible, a drawer's edge): only an area
  /// most of the screen wide and tall is a page.
  bool _coversPage(Element e) {
    final box = e.renderObject;
    final screen = MediaQuery.maybeSizeOf(e);
    if (box is! RenderBox || !box.hasSize || screen == null) return false;
    return box.size.width >= screen.width * 0.8 && box.size.height >= screen.height * 0.4;
  }

  void _formField(Element e, FormFieldState field) {
    final first = controls.length;
    final outerError = _fieldError;
    _fieldError = field.errorText;
    e.visitChildElements(walk);
    _fieldError = outerError;
    final error = field.errorText;
    if (field.hasError && error != null && error.isNotEmpty) {
      final label = controls.length > first ? controls[first].label : section;
      _error(label.isEmpty ? error : '$label: $error');
    }
  }

  void _textField(TextField w, Element e) {
    final error = w.decoration?.errorText;
    if (error != null && error.isNotEmpty) _error('${textFieldLabel(w, section)}: $error');
    _add(textFieldControl(w, e, section));
  }

  /// A tappable: a button when it holds one text (or an accessibility label), a list
  /// row when it holds several inside a list. Returns whether it was taken.
  bool _tappable(Element e, Widget w, VoidCallback onTap) {
    final texts = textsOf(e);
    final (tap, enabled) = innermostTap(e, onTap, texts);
    final longPress = longPressOf(w);
    if (texts.length == 1) {
      _add(buttonControl(texts.first, tap, enabled: enabled, longPress: longPress));
      return true;
    }
    if (texts.isEmpty) {
      final label = a11yLabel(e);
      if (label == null) return false;
      _add(buttonControl(label, tap, enabled: enabled, longPress: longPress));
      return true;
    }
    if (_inItem || e.findAncestorWidgetOfExactType<SliverList>() == null) return false;
    _add(listItemControl(e, texts, tap, longPress: longPress));
    _inItem = true;
    e.visitChildElements(walk);
    _inItem = false;
    return true;
  }

  void _dismissible(Element e, Dismissible w) {
    final first = controls.length;
    e.visitChildElements(walk);
    final row = controls.skip(first).where((c) => c.kind == 'item' || c.kind == 'button').firstOrNull;
    if (row != null) return addSwipes(e, w, row);
    final texts = textsOf(e);
    if (texts.isEmpty) return;
    final item = swipeOnlyItem(texts);
    addSwipes(e, w, item);
    _at = e;
    _add(item);
  }

  void _heading(String text) {
    if (text.length <= 40 && text != _fieldError && text.contains(RegExp(r'[\p{L}\p{N}]', unicode: true))) {
      if (_labelsLastToggle(text)) return;
      _previousSection = section;
      section = text;
      _headingStarred = text.endsWith('*');
    } else if (text == '*') {
      _headingStarred = true;
    }
  }

  /// A checkbox or radio's own label is not a heading, whether it comes after it
  /// ("[x] Email updates") or before it ("Pro ( )").
  bool _labelsLastToggle(String text) => controls.isNotEmpty && controls.last.kind == 'toggle' && controls.last.label == text;

  void _add(CopilotControl? c) {
    if (c == null) return;
    if (c.kind == 'toggle' && section == c.label) section = _previousSection;
    c.section = section;
    c.context = _at;
    if (c.kind == 'text' || c.kind == 'choice') {
      c.required = _headingStarred || c.label.trim().endsWith('*');
      _headingStarred = false;
    }
    controls.add(c);
  }

  /// A lazy list builds only the rows in view: say when more exist past them, or an
  /// option further down looks missing.
  void _moreBelow(Element e, ScrollableState s) {
    final p = s.position;
    if (p.axis != Axis.vertical || !p.hasContentDimensions || p.extentAfter < 1) return;
    if (findBelow<SliverMultiBoxAdaptorWidget>(e) == null) return;
    _error('${section.isEmpty ? 'a list' : section}: more rows below those shown; find one with its search box');
  }

  void _error(String line) {
    if (!errors.contains(line)) errors.add(line);
  }
}
