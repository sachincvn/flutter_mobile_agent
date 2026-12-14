final _devanagari = RegExp(r'[ऀ-ॿ]');

/// Whether [heard] is the copilot's own voice ([said]) coming back through the mic,
/// slightly misheard: fewer than 2 words, or half or more of them, not in [said].
/// Hinglish said in Latin letters may come back in Devanagari; only Latin words are
/// compared then.
bool isEcho(String heard, String said) {
  final spoken = _words(said).toSet();
  final words = _words(heard).where((w) => !_devanagari.hasMatch(w) || said.contains(_devanagari)).toList();
  final novel = words.where((w) => !spoken.contains(w)).length;
  return novel < 2 || novel * 2 <= words.length;
}

Iterable<String> _words(String t) =>
    t.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.length > 1);
