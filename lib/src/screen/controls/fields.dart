import 'package:flutter/material.dart';

import '../../copilot.dart';
import '../../core/control.dart';
import '../snapshot.dart';
import '../tree.dart';
import 'buttons.dart';

/// A text field; a read-only one that opens a picker on tap is a button.
CopilotControl? textFieldControl(TextField w, Element e, String section) {
  final controller = w.controller ?? findBelow<EditableText>(e)?.controller;
  if (controller == null) return null;
  final label = textFieldLabel(w, section);
  if (w.readOnly && w.onTap != null) return buttonControl(label, w.onTap!, enabled: w.enabled ?? true);
  return CopilotControl(
    kind: 'text',
    label: label,
    value: controller.text,
    enabled: (w.enabled ?? true) && !w.readOnly,
    act: (value) async {
      final text = value?.toString() ?? '';
      controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
      w.onChanged?.call(controller.text);
      return null;
    },
  );
}

String textFieldLabel(TextField w, String section) =>
    w.decoration?.labelText ?? (section.isNotEmpty ? section : (w.decoration?.hintText ?? 'text'));

CopilotControl? chipControl(RawChip w, Element e) {
  final texts = textsOf(e);
  if (texts.isEmpty) return null;
  final selected = w.onSelected != null ? w.selected : MusoCopilot.chipSelected?.call(w);
  return CopilotControl(
    kind: 'toggle',
    label: texts.first,
    value: selected,
    enabled: w.isEnabled && (w.onSelected != null || w.onPressed != null),
    act: (value) async {
      final want = value == true;
      if (selected == want) return null;
      if (w.onSelected != null) {
        w.onSelected!(want);
      } else {
        w.onPressed?.call();
      }
      return null;
    },
  );
}

/// Checkbox, Switch and their list tiles.
CopilotControl? switchControl(Element e, String section) {
  final w = e.widget;
  final (bool? value, ValueChanged<bool?>? onChanged, bool tile) = switch (w) {
    Checkbox() => (w.value, w.onChanged, false),
    CheckboxListTile() => (w.value, w.onChanged, true),
    Switch(:final onChanged?) => (w.value, (bool? v) => onChanged(v ?? false), false),
    Switch() => (w.value, null, false),
    SwitchListTile(:final onChanged?) => (w.value, (bool? v) => onChanged(v ?? false), true),
    SwitchListTile() => (w.value, null, true),
    _ => (null, null, false),
  };
  final label = (tile ? textsOf(e).firstOrNull : textNear(e)) ?? section;
  if (label.isEmpty) return null;
  return CopilotControl(
    kind: 'toggle',
    label: label,
    value: value,
    enabled: onChanged != null,
    act: (v) async {
      final want = v == true;
      if ((value ?? false) != want) onChanged?.call(want);
      return null;
    },
  );
}

/// A radio button, alone, in a list tile or in a RadioGroup. Turning it on picks it.
/// Read through `dynamic`: its callbacks are typed by the app's value type.
CopilotControl radioControl(Element e) {
  final dynamic r = e.widget;
  dynamic group;
  e.visitAncestorElements((a) {
    final isGroup = a.widget.runtimeType.toString().startsWith('RadioGroup<');
    if (isGroup) group = a.widget;
    return !isGroup;
  });
  final Object? value = r.value;
  final Object? groupValue = r.groupValue ?? group?.groupValue;
  final Function? onChanged = r.onChanged ?? group?.onChanged;
  final label = (e.widget is RadioListTile ? textsOf(e).firstOrNull : textNear(e)) ?? '$value';
  return CopilotControl(
    kind: 'toggle',
    label: label,
    value: groupValue == value,
    enabled: onChanged != null && _enabled(r),
    act: (v) async {
      if (v == true && groupValue != value) onChanged?.call(value);
      return null;
    },
  );
}

/// A DropdownButton (also inside DropdownButtonFormField): a choice of its items.
CopilotControl dropdownControl(Element e, String section) {
  final dynamic d = e.widget;
  final List<dynamic> items = d.items ?? const [];
  final names = [for (final dynamic i in items) plainText(i.child as Widget) ?? '${i.value}'];
  final values = [for (final dynamic i in items) i.value];
  final Function? onChanged = d.onChanged;
  final selected = values.indexOf(d.value);
  final decoration = (findBelow<InputDecorator>(e) ?? e.findAncestorWidgetOfExactType<InputDecorator>())?.decoration;
  final hint = d.hint is Widget ? plainText(d.hint as Widget) : null;
  return CopilotControl(
    kind: 'choice',
    label: decoration?.labelText ?? (section.isNotEmpty ? section : (decoration?.hintText ?? hint ?? 'dropdown')),
    value: selected < 0 ? null : names[selected],
    options: names,
    enabled: onChanged != null,
    act: (v) async {
      final i = names.indexWhere((n) => norm(n) == norm('$v'));
      if (i < 0) return '$v is not an option';
      onChanged?.call(values[i]);
      return null;
    },
  );
}

bool _enabled(dynamic radio) {
  try {
    return radio.enabled != false;
  } on NoSuchMethodError {
    return true;
  }
}
