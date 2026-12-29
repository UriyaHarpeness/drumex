import 'dart:ui' show Brightness;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/painting.dart';

import '../engine/beaming.dart';
import '../engine/counting.dart';

enum StickingPosition { above, below }

/// How playback position is shown.
enum CursorMode {
  /// A line moving continuously with time.
  smooth,

  /// A line that jumps from note to note as each one is played (with a short glide).
  stepped,

  /// A box over the notes being played, spanning until the next onset.
  column,

  /// A box over the current beat.
  beat,

  /// No cursor; only the played notes are highlighted.
  none,
}

enum NotationLayoutMode {
  /// Systems wrap to the available width and stack vertically.
  page,

  /// One continuous horizontal system.
  continuous,
}

/// The colors of a notation theme.
class NotationColors {
  /// Notes, staff, text.
  final Color ink;
  final Color highlight;
  final Color cursor;
  final Color background;

  const NotationColors({required this.ink, required this.highlight, required this.cursor, required this.background});

  static const light = NotationColors(
    ink: Color(0xFF000000),
    highlight: Color(0xFF1E88E5),
    cursor: Color(0x661E88E5),
    background: Color(0xFFFFFFFF),
  );

  static const dark = NotationColors(
    ink: Color(0xFFE8E8E8),
    highlight: Color(0xFF64B5F6),
    cursor: Color(0x7064B5F6),
    background: Color(0xFF16181C),
  );

  static NotationColors of(Brightness brightness) => brightness == Brightness.dark ? dark : light;
}

/// Visual options. Sizes are in staff spaces unless noted otherwise.
class NotationStyle {
  /// Distance between two staff lines in logical pixels. Everything scales from it.
  final double staffSpace;

  final Color color;
  final Color highlightColor;
  final Color cursorColor;
  final Color? backgroundColor;

  /// Base style for text (sticking, counts, annotations, header). Sizes are derived from
  /// [staffSpace] unless the style sets a font size.
  final TextStyle textStyle;

  final CursorMode cursorMode;

  /// Glide time of the stepped cursor between notes (zero to jump instantly).
  final Duration cursorGlide;

  /// Color the notes being played with [highlightColor].
  final bool highlightPlayedNotes;

  final bool showHeader;
  final bool showTempo;
  final bool showLegend;
  final bool showSticking;
  final StickingPosition stickingPosition;
  final bool showCounts;
  final CountLabels countLabels;
  final CountDensity countDensity;
  final bool showMeasureNumbers;
  final bool showDynamics;

  /// Draw a whole-bar rest for a voice that has no content in a bar.
  final bool restsForEmptyVoices;

  final BeamOptions beaming;

  /// Allow sloped beams (otherwise beams are horizontal).
  final bool slopedBeams;

  /// Multiplier on the duration-based horizontal spacing.
  final double spacing;

  /// Vertical gap between systems.
  final double systemGap;

  /// Maximum number of bars per system in page mode.
  final int? maxMeasuresPerSystem;

  /// Give every bar the same width (in page mode, the same number of bars on every line), so
  /// barlines line up from line to line. The opening clef and time signature get a margin of
  /// their own on every line.
  final bool evenMeasures;

  /// With [evenMeasures], the number of bars on each line; 0 picks the most that fit. When the
  /// requested number does not fit, every line gets the largest smaller number that divides it
  /// (4 falls back to 2), so phrases stay whole.
  final int measuresPerSystem;

  /// Space notes by their duration alone (twice the time, twice the distance), so a cursor moves
  /// at an even speed. Notes still keep the room they need to not collide.
  final bool proportionalSpacing;

  /// Always stretch the last system to the full width.
  final bool justifyLastSystem;

  /// Stretch the last system to the full width once its natural width fills at least this
  /// fraction of the line. Shorter last systems keep the spacing of the system above.
  final double justifyLastSystemRatio;

  final EdgeInsets padding;

  const NotationStyle({
    this.staffSpace = 9,
    this.color = const Color(0xFF000000),
    this.highlightColor = const Color(0xFF1E88E5),
    this.cursorColor = const Color(0x661E88E5),
    this.backgroundColor,
    this.cursorMode = CursorMode.smooth,
    this.cursorGlide = const Duration(milliseconds: 70),
    this.highlightPlayedNotes = true,
    this.textStyle = const TextStyle(color: Color(0xFF000000)),
    this.showHeader = true,
    this.showTempo = true,
    this.showLegend = false,
    this.showSticking = true,
    this.stickingPosition = StickingPosition.above,
    this.showCounts = false,
    this.countLabels = const CountLabels(),
    this.countDensity = CountDensity.thinned,
    this.showMeasureNumbers = true,
    this.showDynamics = true,
    this.restsForEmptyVoices = false,
    this.beaming = const BeamOptions(),
    this.slopedBeams = true,
    this.spacing = 1.0,
    this.systemGap = 3,
    this.maxMeasuresPerSystem,
    this.evenMeasures = false,
    this.measuresPerSystem = 0,
    this.proportionalSpacing = false,
    this.justifyLastSystem = false,
    this.justifyLastSystemRatio = 0.7,
    this.padding = const EdgeInsets.all(16),
  });

  /// This style with the colors of [colors] (including the text color and background).
  NotationStyle withColors(NotationColors colors) => copyWith(
    color: colors.ink,
    highlightColor: colors.highlight,
    cursorColor: colors.cursor,
    backgroundColor: colors.background,
    textStyle: textStyle.copyWith(color: colors.ink),
  );

  NotationStyle copyWith({
    double? staffSpace,
    Color? color,
    Color? highlightColor,
    Color? cursorColor,
    Color? backgroundColor,
    CursorMode? cursorMode,
    Duration? cursorGlide,
    bool? highlightPlayedNotes,
    TextStyle? textStyle,
    bool? showHeader,
    bool? showTempo,
    bool? showLegend,
    bool? showSticking,
    StickingPosition? stickingPosition,
    bool? showCounts,
    CountLabels? countLabels,
    CountDensity? countDensity,
    bool? showMeasureNumbers,
    bool? showDynamics,
    bool? restsForEmptyVoices,
    BeamOptions? beaming,
    bool? slopedBeams,
    double? spacing,
    double? systemGap,
    int? maxMeasuresPerSystem,
    bool? evenMeasures,
    int? measuresPerSystem,
    bool? proportionalSpacing,
    bool? justifyLastSystem,
    double? justifyLastSystemRatio,
    EdgeInsets? padding,
  }) => NotationStyle(
    staffSpace: staffSpace ?? this.staffSpace,
    color: color ?? this.color,
    highlightColor: highlightColor ?? this.highlightColor,
    cursorColor: cursorColor ?? this.cursorColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    cursorMode: cursorMode ?? this.cursorMode,
    cursorGlide: cursorGlide ?? this.cursorGlide,
    highlightPlayedNotes: highlightPlayedNotes ?? this.highlightPlayedNotes,
    textStyle: textStyle ?? this.textStyle,
    showHeader: showHeader ?? this.showHeader,
    showTempo: showTempo ?? this.showTempo,
    showLegend: showLegend ?? this.showLegend,
    showSticking: showSticking ?? this.showSticking,
    stickingPosition: stickingPosition ?? this.stickingPosition,
    showCounts: showCounts ?? this.showCounts,
    countLabels: countLabels ?? this.countLabels,
    countDensity: countDensity ?? this.countDensity,
    showMeasureNumbers: showMeasureNumbers ?? this.showMeasureNumbers,
    showDynamics: showDynamics ?? this.showDynamics,
    restsForEmptyVoices: restsForEmptyVoices ?? this.restsForEmptyVoices,
    beaming: beaming ?? this.beaming,
    slopedBeams: slopedBeams ?? this.slopedBeams,
    spacing: spacing ?? this.spacing,
    systemGap: systemGap ?? this.systemGap,
    maxMeasuresPerSystem: maxMeasuresPerSystem ?? this.maxMeasuresPerSystem,
    evenMeasures: evenMeasures ?? this.evenMeasures,
    measuresPerSystem: measuresPerSystem ?? this.measuresPerSystem,
    proportionalSpacing: proportionalSpacing ?? this.proportionalSpacing,
    justifyLastSystem: justifyLastSystem ?? this.justifyLastSystem,
    justifyLastSystemRatio: justifyLastSystemRatio ?? this.justifyLastSystemRatio,
    padding: padding ?? this.padding,
  );

  List<Object?> get _all => [
    staffSpace,
    color,
    highlightColor,
    cursorColor,
    backgroundColor,
    cursorMode,
    cursorGlide,
    highlightPlayedNotes,
    textStyle,
    showHeader,
    showTempo,
    showLegend,
    showSticking,
    stickingPosition,
    showCounts,
    countLabels,
    countDensity,
    showMeasureNumbers,
    showDynamics,
    restsForEmptyVoices,
    beaming,
    slopedBeams,
    spacing,
    systemGap,
    maxMeasuresPerSystem,
    evenMeasures,
    measuresPerSystem,
    proportionalSpacing,
    justifyLastSystem,
    justifyLastSystemRatio,
    padding,
  ];

  /// Styles are often built anew on every frame; equal ones share their layout.
  @override
  bool operator ==(Object other) => identical(this, other) || other is NotationStyle && listEquals(other._all, _all);

  @override
  int get hashCode => Object.hashAll(_all);
}
