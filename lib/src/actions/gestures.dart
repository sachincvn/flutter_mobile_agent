import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

var _pointer = 9000;

/// Drags a finger across [e] by [fraction] of its width (negative: to the left).
/// For widgets that expose no callback to call, such as Dismissible.
Future<String?> drag(Element e, double fraction) async {
  final box = e.renderObject;
  if (box is! RenderBox || !box.attached || !box.hasSize) return 'not on screen';
  const steps = 12;
  const frame = Duration(milliseconds: 16);
  final id = ++_pointer;
  final step = Offset(box.size.width * fraction / steps, 0);
  var at = box.localToGlobal(box.size.center(Offset.zero));
  final binding = GestureBinding.instance;
  binding.handlePointerEvent(PointerDownEvent(pointer: id, position: at));
  for (var i = 1; i <= steps; i++) {
    await Future<void>.delayed(frame);
    at += step;
    binding.handlePointerEvent(PointerMoveEvent(pointer: id, position: at, delta: step, timeStamp: frame * i));
  }
  binding.handlePointerEvent(PointerUpEvent(pointer: id, position: at, timeStamp: frame * (steps + 1)));
  return null;
}
