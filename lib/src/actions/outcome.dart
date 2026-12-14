/// What running the backend's commands did; sent back to it as an `event`.
class Outcome {
  final results = <Map<String, Object?>>[];

  /// Texts that appeared after a press (snackbars, field errors, dialogs), in order.
  final appeared = <String>[];

  bool pressedOrOpened = false;
  bool newFields = false;
  bool screenChanged = false;

  /// A loading indicator was still showing when waiting stopped.
  bool stillLoading = false;

  bool get failed => results.any((r) => r['ok'] == false);

  /// The backend needs to hear about this to answer well (it may also ask for it:
  /// a reply with `follow`).
  bool get worthReporting => failed || pressedOrOpened || newFields;

  Map<String, Object?> toJson() => {
        'results': results,
        if (appeared.isNotEmpty) 'appeared': appeared,
        if (screenChanged) 'screen_changed': true,
        if (stillLoading) 'still_loading': true,
      };
}
