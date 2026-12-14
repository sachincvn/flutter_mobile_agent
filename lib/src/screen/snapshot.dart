import '../copilot.dart';
import '../core/control.dart';
import '../data/page_data.dart';

const _maxOptions = 150;

/// The current screen as the copilot sees it, with an id per control.
class ScreenSnapshot {
  ScreenSnapshot(this.screen, this.controls, this.messages) {
    final seen = <String, int>{};
    for (final c in controls) {
      var id = c.kind == 'toggle' ? 'toggle:${norm(c.section)}/${norm(c.label)}' : '${c.kind}:${norm(c.label)}';
      if (seen.containsKey(id) && c.kind != 'toggle') id = '$id@${norm(c.section)}';
      final n = (seen[id] ?? 0) + 1;
      seen[id] = n;
      c.id = n == 1 ? id : '$id#$n';
    }
  }

  final String screen;
  final List<CopilotControl> controls;
  final List<String> messages;

  CopilotControl? byId(String id) {
    for (final c in controls) {
      if (c.id == id) return c;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'screen': screen,
        'routes': [...MusoCopilot.routes.keys, ...MusoCopilot.tabs.keys],
        'messages': messages,
        'data': [for (final l in PageData.current) l.summary],
        'elements': [
          for (final c in controls)
            {
              'id': c.id,
              'kind': c.kind,
              'label': c.label,
              'section': c.section,
              'value': c.value,
              'enabled': c.enabled,
              if (c.required) 'required': true,
              if (c.gestures.isNotEmpty) 'gestures': c.gestures.keys.toList(),
              if (c.kind == 'choice') ...{
                'options': c.options.take(_maxOptions).toList(),
                'multi': c.multi,
                'truncated': c.truncated || c.options.length > _maxOptions,
              },
            },
        ],
      };
}

/// Lower case, single spaces, no trailing `*` or `:` (naming rules §1).
String norm(String? s) =>
    (s ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[\s*:]+$'), '');
