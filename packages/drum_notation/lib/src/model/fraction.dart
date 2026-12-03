/// An exact rational number, used for every duration and position so that nested tuplets
/// never accumulate floating point error. Durations are expressed in whole notes
/// (a quarter note is `Fraction(1, 4)`).
class Fraction implements Comparable<Fraction> {
  final int numerator;
  final int denominator;

  static const zero = Fraction._(0, 1);
  static const one = Fraction._(1, 1);

  const Fraction._(this.numerator, this.denominator);

  factory Fraction(int numerator, [int denominator = 1]) {
    if (denominator == 0) {
      throw ArgumentError('Fraction denominator cannot be zero');
    }
    if (denominator < 0) {
      numerator = -numerator;
      denominator = -denominator;
    }
    final g = _gcd(numerator.abs(), denominator);
    return Fraction._(numerator ~/ g, denominator ~/ g);
  }

  /// Parses `[n, d]`, `"n/d"`, `"n"` or an integer.
  factory Fraction.fromJson(Object? json) {
    if (json is int) return Fraction(json);
    if (json is List && json.length == 2) {
      return Fraction((json[0] as num).toInt(), (json[1] as num).toInt());
    }
    if (json is String) {
      final parts = json.split('/');
      if (parts.length == 1) return Fraction(int.parse(parts[0].trim()));
      if (parts.length == 2) {
        return Fraction(int.parse(parts[0].trim()), int.parse(parts[1].trim()));
      }
    }
    throw FormatException('Invalid fraction: $json');
  }

  String toJson() => denominator == 1 ? '$numerator' : '$numerator/$denominator';

  static int _gcd(int a, int b) {
    while (b != 0) {
      final t = b;
      b = a % b;
      a = t;
    }
    return a == 0 ? 1 : a;
  }

  Fraction operator +(Fraction o) =>
      Fraction(numerator * o.denominator + o.numerator * denominator, denominator * o.denominator);

  Fraction operator -(Fraction o) =>
      Fraction(numerator * o.denominator - o.numerator * denominator, denominator * o.denominator);

  Fraction operator *(Fraction o) => Fraction(numerator * o.numerator, denominator * o.denominator);

  Fraction operator /(Fraction o) => Fraction(numerator * o.denominator, denominator * o.numerator);

  Fraction operator -() => Fraction._(-numerator, denominator);

  Fraction scale(int n) => Fraction(numerator * n, denominator);

  bool operator <(Fraction o) => compareTo(o) < 0;

  bool operator <=(Fraction o) => compareTo(o) <= 0;

  bool operator >(Fraction o) => compareTo(o) > 0;

  bool operator >=(Fraction o) => compareTo(o) >= 0;

  bool get isZero => numerator == 0;

  bool get isPositive => numerator > 0;

  bool get isNegative => numerator < 0;

  /// Whether this is `1 / 2^n` or `2^n`.
  bool get isPowerOfTwo => _isPow2(numerator) && _isPow2(denominator);

  static bool _isPow2(int v) => v > 0 && (v & (v - 1)) == 0;

  double toDouble() => numerator / denominator;

  /// Floor of this divided by [o], as an integer.
  int floorDiv(Fraction o) {
    final n = numerator * o.denominator;
    final d = denominator * o.numerator;
    return (n / d).floor();
  }

  /// Remainder of this modulo [o], always in `[0, o)` for positive [o].
  Fraction mod(Fraction o) => this - o.scale(floorDiv(o));

  static Fraction min(Fraction a, Fraction b) => a <= b ? a : b;

  static Fraction max(Fraction a, Fraction b) => a >= b ? a : b;

  @override
  int compareTo(Fraction o) => (numerator * o.denominator).compareTo(o.numerator * denominator);

  @override
  bool operator ==(Object other) =>
      other is Fraction && other.numerator == numerator && other.denominator == denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  @override
  String toString() => toJson();
}

/// Common note values, in whole notes.
abstract final class Dur {
  static final doubleWhole = Fraction(2);
  static final whole = Fraction(1);
  static final half = Fraction(1, 2);
  static final quarter = Fraction(1, 4);
  static final eighth = Fraction(1, 8);
  static final sixteenth = Fraction(1, 16);
  static final thirtySecond = Fraction(1, 32);
  static final sixtyFourth = Fraction(1, 64);

  static Fraction dotted(Fraction value, [int dots = 1]) {
    var total = value;
    var add = value;
    for (var i = 0; i < dots; i++) {
      add = add / Fraction(2);
      total = total + add;
    }
    return total;
  }
}
