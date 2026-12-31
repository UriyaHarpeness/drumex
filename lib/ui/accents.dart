import 'package:material_ui/material_ui.dart';

/// Colors with a meaning of their own, next to those of the theme. Readable as text on the
/// surfaces and containers of the theme.
class Accents {
  /// Where something happens: beats, grids, bars.
  final Color position;

  /// Amounts: tempos, counts, dynamics.
  final Color value;

  /// Taking notes away.
  final Color removal;

  /// Names of the user's own for changes.
  final Color term;

  const Accents._({required this.position, required this.value, required this.removal, required this.term});

  static const _light = Accents._(
    position: Color(0xFF00605F),
    value: Color(0xFF7A4500),
    removal: Color(0xFFA32A22),
    term: Color(0xFF3B6500),
  );
  static const _dark = Accents._(
    position: Color(0xFF5FDAD6),
    value: Color(0xFFFFBC6B),
    removal: Color(0xFFFFA298),
    term: Color(0xFFB2DB6E),
  );

  factory Accents.of(ColorScheme scheme) => scheme.brightness == Brightness.dark ? _dark : _light;

  /// Tell books apart, on light and dark backgrounds.
  static const _books = [
    Color(0xFF3F7DD8),
    Color(0xFFD0662B),
    Color(0xFF2E9461),
    Color(0xFFB455B0),
    Color(0xFFA68010),
    Color(0xFF1D93A3),
    Color(0xFFD1496B),
    Color(0xFF7D6BDB),
  ];

  /// The color of the book at [index] in the library.
  static Color book(int index) => _books[index % _books.length];
}
