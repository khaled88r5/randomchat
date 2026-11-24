/// Automated Word Filter / Anti-Abuse Shield
/// Masks offensive terms and abusive patterns with asterisks before sending.
class WordFilterService {
  static const List<String> _blockedWords = [
    'fuck',
    'shit',
    'bitch',
    'asshole',
    'bastard',
    'dick',
    'cunt',
    'pussy',
    'slut',
    'whore',
    'nigger',
    'faggot',
    'stfu',
    'wtf',
    'kill yourself',
    'kys',
  ];

  static String sanitize(String input) {
    if (input.trim().isEmpty) return input;
    String cleanText = input;

    for (final word in _blockedWords) {
      final pattern = RegExp('\\b${RegExp.escape(word)}\\b', caseSensitive: false);
      if (pattern.hasMatch(cleanText)) {
        final replacement = '*' * word.length;
        cleanText = cleanText.replaceAll(pattern, replacement);
      }
    }
    return cleanText;
  }
}
