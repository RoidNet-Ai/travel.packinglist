/// Arabic counts agree with their noun, and the form changes with the number:
/// one takes the singular, two has its own dual form, three to ten takes the
/// plural, and eleven and up goes back to the singular. The few and many forms
/// follow the last two digits, so 103 takes the plural and 111 the singular,
/// while 101 and 102 are neither one nor two.
library;

/// Latin digits in every language (Muhammad, 2026-12-15): the helper
/// keeps its name for call sites but returns digits unchanged.
String arabicDigits(Object value) => '$value';

/// The whole phrase, numeral included, for a count of [n].
String arabicCount(
  int n, {
  required String one,
  required String two,
  required String few,
  required String many,
  String? other,
}) {
  if (n == 1) return one;
  if (n == 2) return two;
  final rest = n % 100;
  if (rest >= 3 && rest <= 10) return '${arabicDigits(n)} $few';
  if (rest >= 11 && rest <= 99) return '${arabicDigits(n)} $many';
  return '${arabicDigits(n)} ${other ?? many}';
}
