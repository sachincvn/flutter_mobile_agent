import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/muso_copilot.dart';
import 'package:muso_copilot/src/actions/executor.dart';
import 'package:muso_copilot/src/screen/snapshot.dart';

CopilotControl control(String kind, String label, {String section = ''}) =>
    CopilotControl(kind: kind, label: label, act: (_) async => null)..section = section;

void main() {
  group('norm', () {
    test('lower-cases, collapses spaces, drops a trailing star or colon', () {
      expect(norm('  Lead   Name * '), 'lead name');
      expect(norm('Phone:'), 'phone');
      expect(norm(null), '');
    });
  });

  group('ScreenSnapshot ids', () {
    test('are kind:label, toggles carry their section', () {
      final snap = ScreenSnapshot('P', [control('text', 'Name'), control('toggle', 'Buy', section: 'Enquired for')], []);
      expect(snap.controls.map((c) => c.id), ['text:name', 'toggle:enquired for/buy']);
    });

    test('a repeated label is told apart by section, then by number', () {
      final snap = ScreenSnapshot('P', [
        control('text', 'Name', section: 'Owner'),
        control('text', 'Name', section: 'Tenant'),
        control('text', 'Name', section: 'Tenant'),
      ], []);
      expect(snap.controls.map((c) => c.id), ['text:name', 'text:name@tenant', 'text:name@tenant#2']);
      expect(snap.byId('text:name@tenant#2'), same(snap.controls[2]));
      expect(snap.byId('text:missing'), isNull);
    });
  });

  group('ScreenSnapshot.toJson', () {
    setUp(() => MusoCopilot.init(
          serverUrl: 'http://test',
          token: 't',
          navigatorKey: GlobalKey<NavigatorState>(),
          routes: {'AddLeadPage': (_) => const SizedBox()},
        ));

    test('sends required and gestures only when set, and the routes it may open', () {
      final name = control('text', 'Name')..required = true;
      final row = control('item', 'Rahul')..gestures['swipe_left'] = (_) async => null;
      final json = ScreenSnapshot('P', [name, row, control('button', 'Save')], ['phone: required']).toJson();
      final elements = json['elements'] as List;
      expect(json['routes'], ['AddLeadPage']);
      expect(json['messages'], ['phone: required']);
      expect(elements[0], containsPair('required', true));
      expect(elements[1], containsPair('gestures', ['swipe_left']));
      expect((elements[2] as Map).containsKey('required'), isFalse);
      expect((elements[2] as Map).containsKey('gestures'), isFalse);
    });

    test('cuts long option lists and marks them truncated', () {
      final many = CopilotControl(
          kind: 'choice', label: 'City', options: [for (var i = 0; i < 200; i++) 'c$i'], act: (_) async => null);
      final json = ScreenSnapshot('P', [many], []).toJson();
      final city = (json['elements'] as List).single as Map;
      expect((city['options'] as List).length, 150);
      expect(city['truncated'], isTrue);
    });
  });

  group('inPageOrder', () {
    test('sorts each run of sets by page order; presses and opens keep their place', () {
      final ordered = inPageOrder([
        {'op': 'set', 'id': 'c'},
        {'op': 'set', 'id': 'a'},
        {'op': 'press', 'id': 'save'},
        {'op': 'set', 'id': 'unknown'},
        {'op': 'set', 'id': 'b'},
      ], ['a', 'b', 'c', 'save']);
      expect(ordered.map((c) => (c as Map)['id']), ['a', 'c', 'save', 'b', 'unknown']);
    });
  });
}
