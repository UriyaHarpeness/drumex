import 'fraction.dart';

enum TimeSignatureSymbol { numeric, common, cut }

/// A time signature, optionally with an explicit beat grouping for odd meters
/// (e.g. 7/8 as `[2, 2, 3]`, counted in units of the denominator).
class TimeSignature {
  final int beats;
  final int beatValue;

  /// Grouping of the bar in denominator units. Determines beats, beaming, counting and
  /// where long notes and rests are split. Must sum to [beats] when given.
  final List<int>? grouping;

  final TimeSignatureSymbol symbol;

  /// Draws the grouping as an additive signature (e.g. `2+2+3 / 8`).
  final bool showGrouping;

  const TimeSignature(
    this.beats,
    this.beatValue, {
    this.grouping,
    this.symbol = TimeSignatureSymbol.numeric,
    this.showGrouping = false,
  });

  static const fourFour = TimeSignature(4, 4);
  static const common = TimeSignature(4, 4, symbol: TimeSignatureSymbol.common);
  static const cut = TimeSignature(2, 2, symbol: TimeSignatureSymbol.cut);

  Fraction get measureLength => Fraction(beats, beatValue);

  bool get isCompound => beatValue >= 8 && beats % 3 == 0 && beats > 3;

  /// The beat groups in denominator units.
  List<int> get groups {
    final g = grouping;
    if (g != null) {
      if (g.fold<int>(0, (a, b) => a + b) != beats) {
        throw ArgumentError('Grouping $g does not sum to $beats');
      }
      return g;
    }
    if (isCompound) return List.filled(beats ~/ 3, 3);
    if (beatValue >= 8 && beats > 3) {
      // Odd meters like 5/8 or 7/8 default to groups of two with a trailing three.
      final groups = <int>[];
      var remaining = beats;
      while (remaining > 0) {
        if (remaining == 3 || remaining == 1) {
          groups.add(remaining);
          remaining = 0;
        } else {
          groups.add(2);
          remaining -= 2;
        }
      }
      if (groups.last == 1 && groups.length > 1) {
        groups.removeLast();
        groups[groups.length - 1] += 1;
      }
      return groups;
    }
    if (beatValue >= 8) return [beats];
    return List.filled(beats, 1);
  }

  /// Beat boundaries (start times) within the bar, excluding the bar end.
  List<Fraction> get beatStarts {
    final unit = Fraction(1, beatValue);
    final result = <Fraction>[];
    var t = Fraction.zero;
    for (final g in groups) {
      result.add(t);
      t = t + unit.scale(g);
    }
    return result;
  }

  /// The length of each beat (group).
  List<Fraction> get beatLengths => [for (final g in groups) Fraction(g, beatValue)];

  Map<String, Object?> toJson() => {
    'beats': beats,
    'beatValue': beatValue,
    if (grouping != null) 'grouping': grouping,
    if (symbol != TimeSignatureSymbol.numeric) 'symbol': symbol.name,
    if (showGrouping) 'showGrouping': true,
  };

  factory TimeSignature.fromJson(Object? json) {
    if (json is List) return TimeSignature(json[0] as int, json[1] as int);
    final m = json as Map<String, Object?>;
    return TimeSignature(
      m['beats'] as int,
      m['beatValue'] as int,
      grouping: (m['grouping'] as List?)?.cast<int>(),
      symbol: TimeSignatureSymbol.values.byName((m['symbol'] as String?) ?? 'numeric'),
      showGrouping: (m['showGrouping'] as bool?) ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TimeSignature &&
      other.beats == beats &&
      other.beatValue == beatValue &&
      _listEq(other.grouping, grouping) &&
      other.symbol == symbol &&
      other.showGrouping == showGrouping;

  @override
  int get hashCode => Object.hash(beats, beatValue, symbol, showGrouping, grouping?.join(','));

  @override
  String toString() => '$beats/$beatValue';
}

bool _listEq(List<int>? a, List<int>? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
