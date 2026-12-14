import 'package:flutter/widgets.dart';

/// Where the copilot is about to act (global coordinates) and what it does there.
class PointerTarget {
  const PointerTarget(this.rect, this.note, {this.press = true});

  /// Waiting for the next step: the cursor stays where it is and its tag shows dots.
  static const thinking = PointerTarget(null, '', press: false);

  /// Null: stay where the cursor last was.
  final Rect? rect;

  /// A few words for the user: "Tapping Search", "Typing “Rahul”", or the copilot's answer.
  final String note;

  /// The cursor presses here; false when it only shows a note.
  final bool press;
}

/// Set by the executor while it acts; null when idle. The floater draws a cursor
/// there and gets out of the way.
final pointer = ValueNotifier<PointerTarget?>(null);
