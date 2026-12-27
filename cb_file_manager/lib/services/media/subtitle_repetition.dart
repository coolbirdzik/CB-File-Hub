// Runaway ASR sometimes fills the entire context with the same sound.
// Leave ordinary hesitations and short, repeated words alone.
final _loop = RegExp(
  r'(.)\1{15,}|(.{2,5}?)\2{9,}|(.{6,32}?)\3{5,}',
  unicode: true,
  dotAll: true,
);

/// Returns the usable prefix on a decoding loop, or null for normal speech.
String? beforeSubtitleLoop(String text) {
  if (text.length < 16) return null;
  final match = _loop.firstMatch(text);
  if (match == null) return null;
  final prefix = text.substring(0, match.start).trim();
  // A sequence of alternating filler runs can begin before the first loop.
  if (prefix.runes.toSet().length <= 2 &&
      text.runes.take(match.end).toSet().length <= 2) {
    return '';
  }
  return prefix;
}
