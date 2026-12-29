import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../engine/beaming.dart';
import '../engine/counting.dart';
import '../engine/normalize.dart';
import '../engine/timeline.dart';
import '../model/elements.dart';
import '../model/fraction.dart';
import '../model/instrument.dart';
import '../model/score.dart';
import '../model/time_signature.dart';
import '../render/glyph.dart';
import '../render/glyphs.g.dart';
import 'commands.dart';
import 'result.dart';
import 'style.dart';
import 'text.dart';

/// Lays out a [Score] into positioned drawing commands.
class NotationLayouter {
  final Score score;
  final NotationStyle style;
  final TextMeasurer _text;

  NotationLayouter(this.score, this.style, {TextMeasurer? textMeasurer}) : _text = textMeasurer ?? TextMeasurer();

  NotationLayout layout({required double width, NotationLayoutMode mode = NotationLayoutMode.page}) =>
      _Layout(score, style, _text).run(width, mode);

  /// The notehead glyph for [shape] on a note of [base] length.
  static Glyph headGlyph(NoteheadShape shape, Fraction base) => _Layout._headGlyph(shape, base);
}

const _stemLength = 3.5;
const _graceScale = 0.62;
const _normalHeadWidth = 1.18;
const _beamLevelGap = 0.75;

double _ideal(Fraction d) => 2.0 * math.pow(d.toDouble() * 16, 0.55);

class _Head {
  final Note note;
  final int p;
  final Glyph glyph;

  /// Left edge relative to the column x, in staff spaces.
  double left = 0;
  bool displaced = false;

  _Head(this.note, this.p, this.glyph);

  double get right => left + glyph.width;
}

class _Geo {
  final NItem item;
  final List<_Head> heads;
  final bool stemUp;
  final bool hasStem;

  /// Stem centerline relative to the column x, in staff spaces.
  double stemX = 0;
  double shift = 0;
  double left = 0;
  double right = 0;
  double graceWidth = 0;

  // Rest data.
  Glyph? restGlyph;
  int restP = 0;

  _Geo(this.item, this.heads, this.stemUp, this.hasStem);

  bool get isRest => item.isRest;
}

class _Column {
  final Fraction local;
  final List<_Geo> geos = [];
  double leftExt = 0;
  double rightExt = 0;
  String? count;
  double countWidth = 0;
  final List<double> stickingWidths = [];
  late ColumnBox box;

  _Column(this.local);
}

class _MeasurePlan {
  final NormalizedMeasure nm;
  final Measure source;
  bool showTimeSig;
  final Map<Voice, List<BeamGroup>> beams = {};
  final Map<NItem, BeamGroup> beamOf = {};
  final List<_Column> columns = [];
  final Map<Voice, _Geo> measureRests = {};
  final Map<NItem, _Geo> geoOf = {};
  double leading = 1.0;
  double timeSigWidth = 0;
  MeasureBox? box;

  /// From each column to the next, and from the last one to the barline. Fitting a line tries many
  /// stretches, so these are worked out once.
  late final List<_Space> spaces;

  /// Counting grid per beat for thinned counts.
  List<int>? countGrids;

  _MeasurePlan(this.nm, this.source, this.showTimeSig);
}

/// A distance that grows with the stretch of its line, but never below [min].
class _Space {
  final double min;

  /// Per unit of stretch, and an amount always taken off.
  final double ideal;
  final double less;

  const _Space(this.min, this.ideal, [this.less = 0]);

  double at(double stretch) => math.max(min, ideal * stretch - less);
}

/// Drawn positions of an item, for ties and spanners.
class _Drawn {
  final int system;
  final _Geo geo;
  final double colX;

  /// Per instrument: (left, right, y) of the notehead.
  final Map<String, (double, double, double)> heads = {};

  double stemTop = 0;
  double stemBottom = 0;

  /// Outermost y on the stem side (after articulations), used by tuplets.
  double outer = 0;

  _Drawn(this.system, this.geo, this.colX);
}

class _Lanes {
  double stickingTop = 0;
  double dynamicsTop = 0;
  bool hasDynamics = false;
}

class _Layout {
  final Score score;
  final NotationStyle style;
  final TextMeasurer text;
  final double sp;

  final List<DrawCommand> _all = [];
  late List<DrawCommand> _cmds;
  final List<SystemBox> _systems = [];
  final List<ColumnBox> _columns = [];
  final Map<NItem, _Drawn> _drawn = {};
  final List<_Lanes> _lanes = [];
  final List<double> _systemOffsets = [];
  final List<double> _systemStaffLeft = [];
  final List<double> _systemStaffRight = [];

  _Layout(this.score, this.style, this.text) : sp = style.staffSpace;

  TextStyle _ts(double size, {FontWeight? weight, FontStyle? fontStyle}) => style.textStyle.copyWith(
    fontSize: size * sp,
    fontWeight: weight,
    fontStyle: fontStyle,
    color: style.textStyle.color ?? style.color,
  );

  late final TextStyle _stickingStyle = _ts(1.45, weight: FontWeight.w600);
  late final TextStyle _countStyle = _ts(1.25);
  late final TextStyle _annotationStyle = _ts(1.35, fontStyle: FontStyle.italic);
  late final TextStyle _measureNumberStyle = _ts(1.05, fontStyle: FontStyle.italic);
  late final TextStyle _graceStickingStyle = _ts(0.95, weight: FontWeight.w600);

  double _y(int p) => 2 * sp - p * sp / 2;

  /// Staff positions of the lines, top first.
  late final List<int> _lines = switch (score.staffLines) {
    2 => const [3, -3],
    1 => const [0],
    _ => const [4, 2, 0, -2, -4],
  };

  /// Top and bottom of barlines: the outer lines, or two spaces around a single line.
  late final double _staffTop = _y(_lines.length == 1 ? 2 : _lines.first);
  late final double _staffBottom = _y(_lines.length == 1 ? -2 : _lines.last);

  /// Labels ("R", "L") written before the clef, by staff position.
  late final Map<int, String> _staffLabels = {
    if (score.staffLines != 5)
      for (final d in score.kit.instruments.values)
        if (d.staffLabel != null && _usedInstruments.contains(d.id)) d.staffPosition: d.staffLabel!,
  };
  late final TextStyle _staffLabelStyle = _ts(1.3, weight: FontWeight.w600);
  late final double _labelWidth = _staffLabels.isEmpty
      ? 0
      : _staffLabels.values.map((l) => text.size(l, _staffLabelStyle).width).reduce(math.max) + 0.6 * sp;

  late final Set<String> _usedInstruments = () {
    final used = <String>{};
    void visit(VoiceElement e) {
      switch (e) {
        case NoteEvent():
          for (final n in e.notes) {
            used.add(n.instrument);
          }
        case Tuplet():
          e.children.forEach(visit);
        case Rest():
      }
    }

    for (final m in score.measures) {
      [...m.up, ...m.down, ...?m.combined].forEach(visit);
    }
    return used;
  }();

  // ---------------------------------------------------------------------------------------
  // Entry point.

  NotationLayout run(double width, NotationLayoutMode mode) {
    final normalized = Normalizer(score).run();
    final plans = <_MeasurePlan>[];
    TimeSignature? prevTs;
    for (final nm in normalized) {
      final show = prevTs == null || prevTs != nm.timeSignature;
      prevTs = nm.timeSignature;
      plans.add(_plan(nm, score.measures[nm.index], show));
    }

    final pad = style.padding;
    final available = math.max(width - pad.horizontal, 20 * sp);
    var header = _headerWidth();

    // Even bars: the opening time signature moves into a margin that every line keeps, so the
    // first bar is as wide as the others and barlines line up.
    TimeSignature? headerTimeSig;
    double headerTimeSigWidth = 0;
    double? evenWidth;
    final even = style.evenMeasures && plans.isNotEmpty;
    if (even && plans.first.showTimeSig) {
      final first = plans.first;
      headerTimeSig = first.nm.timeSignature;
      headerTimeSigWidth = first.timeSigWidth;
      header += (1.0 + first.timeSigWidth + 0.2) * sp;
      first.showTimeSig = false;
      first.leading = 1.0;
    }

    // Break into systems.
    final systems = <List<_MeasurePlan>>[];
    if (even) {
      final slot = plans.map((p) => _measureWidth(p, 1) * sp).reduce(math.max);
      var n = plans.length;
      if (mode != NotationLayoutMode.continuous) {
        final room = available - header;
        final fit = math.max(1, (room / slot).floor());
        final cap = math.min(fit, style.maxMeasuresPerSystem ?? fit);
        final want = style.measuresPerSystem;
        if (want > 0) {
          // Keep phrases whole: 4 per line falls back to 2, 6 to 3.
          n = want <= cap ? want : [for (var d = cap; d >= 1; d--) d].firstWhere((d) => want % d == 0);
        } else {
          n = plans.length <= cap ? plans.length : _evenCount(cap);
        }
        evenWidth = math.max(slot, room / n);
      } else {
        evenWidth = slot;
      }
      for (var i = 0; i < plans.length; i += n) {
        systems.add(plans.sublist(i, math.min(i + n, plans.length)));
      }
    } else if (mode == NotationLayoutMode.continuous) {
      systems.add(plans);
    } else {
      var current = <_MeasurePlan>[];
      var used = header;
      for (final p in plans) {
        final w = _measureWidth(p, 1) * sp;
        final max = style.maxMeasuresPerSystem;
        if (current.isNotEmpty && (used + w > available || (max != null && current.length >= max))) {
          systems.add(current);
          current = [];
          used = header;
        }
        current.add(p);
        used += w;
      }
      if (current.isNotEmpty) systems.add(current);
    }

    var y = pad.top;
    y = _drawHeader(y, pad.left, available);
    final headerBottom = y;

    var contentWidth = available;
    var columnId = 0;
    double? previousStretch;
    for (var s = 0; s < systems.length; s++) {
      final ms = systems[s];
      final natural = header + ms.fold<double>(0, (a, p) => a + _measureWidth(p, 1) * sp);
      double f = 1;
      if (evenWidth == null && mode == NotationLayoutMode.page && natural < available) {
        final full = _solveStretch(ms, available - header);
        final isLast = s == systems.length - 1;
        if (!isLast || style.justifyLastSystem || natural / available >= style.justifyLastSystemRatio) {
          f = full;
        } else if (previousStretch != null) {
          // A short last line keeps the spacing of the line above instead of looking cramped.
          f = math.min(previousStretch, full);
        }
      }
      previousStretch = f;
      _cmds = [];
      final lanes = _Lanes();
      _lanes.add(lanes);
      final x0 = pad.left;
      var x = x0 + header;
      final boxes = <MeasureBox>[];
      for (final p in ms) {
        for (final c in p.columns) {
          c.box = ColumnBox(columnId++, p.nm.index, c.local, p.nm.start + c.local);
          _columns.add(c.box);
        }
        final box = MeasureBox(p.nm.index, p.nm.start, p.nm.length, [
          for (final c in p.columns) c.box,
        ], p.nm.timeSignature)..system = s;
        for (final c in box.columns) {
          c.system = s;
        }
        p.box = box;
        x = _drawMeasure(
          s,
          p,
          box,
          x,
          evenWidth == null ? f : _solveStretch([p], evenWidth),
          width: evenWidth,
          isFirstInSystem: p == ms.first,
          isLastMeasure: p.nm.index == plans.length - 1,
        );
        boxes.add(box);
      }
      final x1 = x;
      _drawStaff(x0, x1);
      _drawClef(x0);
      if (s == 0 && headerTimeSig != null) {
        _drawTimeSig(headerTimeSig, x0 + _headerWidth() + 1.0 * sp, headerTimeSigWidth);
      }
      if (style.showMeasureNumbers && s > 0 && ms.first.source.label == null) {
        _textAt(
          '${ms.first.nm.index + 1}',
          x0 + _labelWidth,
          _staffTop - 1.0 * sp,
          _measureNumberStyle,
          baselineAt: true,
        );
      }
      contentWidth = math.max(contentWidth, x1 - pad.left);
      _systemStaffLeft.add(x0);
      _systemStaffRight.add(x1);

      // Lanes and spanners that depend on the system's extents.
      var bounds = _bounds(_cmds);
      bounds = bounds.expandToInclude(Rect.fromLTRB(x0, _staffTop - 0.5 * sp, x1, _staffBottom + 0.5 * sp));
      _drawLanes(s, ms, lanes, bounds);
      bounds = _bounds(_cmds).expandToInclude(bounds);

      final offset = y - bounds.top;
      _systemOffsets.add(offset);
      for (final c in _cmds) {
        _all.add(c.translate(Offset(0, offset)));
      }
      final rect = Rect.fromLTRB(x0, y, x1, y + bounds.height);
      _systems.add(SystemBox(rect, offset, sp, boxes));
      y = rect.bottom + style.systemGap * sp;
    }

    _drawTies();
    _drawHairpins(plans);

    final height = (_systems.isEmpty ? y : _systems.last.rect.bottom) + pad.bottom;
    return NotationLayout(
      size: Size(contentWidth + pad.horizontal, height),
      staffSpace: sp,
      commands: _all,
      systems: _systems,
      columns: _columns,
      timeline: ScoreTimeline(score),
      headerBottom: headerBottom,
    );
  }

  Rect _bounds(List<DrawCommand> cmds) {
    if (cmds.isEmpty) return Rect.zero;
    var r = cmds.first.bounds;
    for (final c in cmds) {
      r = r.expandToInclude(c.bounds);
    }
    return r;
  }

  /// The bar count per line when it is not given: a count that keeps phrases of 2, 4 or 8 bars
  /// together where possible.
  static int _evenCount(int cap) => const [16, 12, 8, 6, 4, 3, 2, 1].firstWhere((n) => n <= cap);

  double _headerWidth() => _labelWidth + (0.6 + Glyphs.unpitchedPercussionClef1.width + 0.4) * sp;

  double _solveStretch(List<_MeasurePlan> ms, double target) {
    double total(double f) => ms.fold<double>(0, (a, p) => a + _measureWidth(p, f) * sp);
    var lo = 1.0, hi = 2.0;
    while (total(hi) < target && hi < 64) {
      hi *= 2;
    }
    for (var i = 0; i < 40; i++) {
      final mid = (lo + hi) / 2;
      if (total(mid) < target) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  // ---------------------------------------------------------------------------------------
  // Planning (horizontal metrics in staff spaces).

  _MeasurePlan _plan(NormalizedMeasure nm, Measure source, bool showTimeSig) {
    final plan = _MeasurePlan(nm, source, showTimeSig);
    final hasNotes = {for (final v in Voice.values) v: nm.voices[v]!.any((i) => !i.isRest)};
    final hasAny = {for (final v in Voice.values) v: nm.voices[v]!.isNotEmpty};
    for (final v in Voice.values) {
      final groups = computeBeams(nm, nm.voices[v]!, source.beamGroups, style.beaming);
      plan.beams[v] = groups;
      for (final g in groups) {
        for (final i in g.items) {
          plan.beamOf[i] = g;
        }
      }
    }
    final other = {Voice.up: Voice.down, Voice.down: Voice.up};
    final byTime = <Fraction, _Column>{};
    for (final v in Voice.values) {
      var items = nm.voices[v]!;
      if (items.isEmpty && style.restsForEmptyVoices && hasAny[other[v]!]!) {
        items = [
          NItem(
            voice: v,
            measureIndex: nm.index,
            start: Fraction.zero,
            duration: nm.length,
            base: Fraction.one,
            dots: 0,
            notes: const [],
            visible: true,
            event: null,
            isFirstFragment: true,
            path: const [],
            measureRest: true,
          ),
        ];
      }
      final twoVoices = hasNotes[other[v]!]! || (hasAny[other[v]!]! && hasAny[v]!);
      for (final it in items) {
        final geo = _geometry(it, plan, twoVoices);
        plan.geoOf[it] = geo;
        if (it.measureRest) {
          plan.measureRests[v] = geo;
          continue;
        }
        byTime.putIfAbsent(it.start, () => _Column(it.start)).geos.add(geo);
      }
    }
    final times = byTime.keys.toList()..sort();
    if (style.showCounts && style.countDensity == CountDensity.thinned) {
      List<Fraction> onsets(Voice v) => [
        for (final t in times)
          if (byTime[t]!.geos.any((g) => !g.isRest && g.item.voice == v)) t,
      ];
      plan.countGrids = countGrids(nm.timeSignature, onsets(Voice.up), onsets(Voice.down), style.countLabels);
    }
    for (final t in times) {
      final c = byTime[t]!;
      _resolveVoiceCollision(c);
      c.leftExt = 0;
      c.rightExt = 0;
      for (final g in c.geos) {
        c.leftExt = math.max(c.leftExt, -(g.left + g.shift));
        c.rightExt = math.max(c.rightExt, g.right + g.shift);
      }
      _planLaneText(plan, c);
      plan.columns.add(c);
    }
    if (showTimeSig) {
      plan.timeSigWidth = _timeSigWidth(nm.timeSignature);
      plan.leading = 1.0 + plan.timeSigWidth + 1.2;
    }
    plan.spaces = [
      for (var i = 0; i + 1 < plan.columns.length; i++) _gap(plan.columns[i], plan.columns[i + 1]),
      if (plan.columns.isNotEmpty) _tail(plan),
    ];
    return plan;
  }

  void _resolveVoiceCollision(_Column c) {
    _Geo? up;
    _Geo? down;
    for (final g in c.geos) {
      if (g.isRest || g.heads.isEmpty) continue;
      if (g.item.voice == Voice.up) up = g;
      if (g.item.voice == Voice.down) down = g;
    }
    if (up == null || down == null) return;
    final upLow = up.heads.map((h) => h.p).reduce(math.min);
    final downHigh = down.heads.map((h) => h.p).reduce(math.max);
    if (upLow - downHigh <= 1) down.shift = _normalHeadWidth + 0.15;
  }

  static int _beatIndex(TimeSignature ts, Fraction local) {
    final starts = ts.beatStarts;
    var beat = 0;
    for (var i = 0; i < starts.length; i++) {
      if (starts[i] <= local) beat = i;
    }
    return beat;
  }

  void _planLaneText(_MeasurePlan plan, _Column c) {
    final notes = c.geos.where((g) => !g.isRest && g.item.isFirstFragment).toList();
    if (style.showCounts) {
      String? label;
      for (final g in c.geos) {
        if (g.isRest) continue;
        final override = g.item.isFirstFragment ? g.item.event?.count : null;
        if (override != null) label = override;
      }
      if (label == null && c.geos.any((g) => !g.isRest)) {
        final ts = plan.nm.timeSignature;
        label = switch (style.countDensity) {
          CountDensity.all => countFor(ts, c.local, style.countLabels),
          CountDensity.beats => countOnGrid(ts, c.local, 1, style.countLabels),
          CountDensity.thinned => countOnGrid(
            ts,
            c.local,
            plan.countGrids![_beatIndex(ts, c.local)],
            style.countLabels,
          ),
        };
      }
      if (label != null && label.isNotEmpty) {
        c.count = label;
        c.countWidth = text.size(label, _countStyle).width / sp;
      }
    }
    if (style.showSticking) {
      for (final g in notes) {
        final rows = g.item.event?.sticking ?? const [];
        for (var r = 0; r < rows.length; r++) {
          final w = text.size(rows[r], _stickingStyle).width / sp;
          while (c.stickingWidths.length <= r) {
            c.stickingWidths.add(0);
          }
          c.stickingWidths[r] = math.max(c.stickingWidths[r], w);
        }
      }
    }
  }

  Glyph _restGlyph(Fraction base) {
    if (base >= Fraction(2)) return Glyphs.restDoubleWhole;
    if (base >= Fraction.one) return Glyphs.restWhole;
    if (base >= Dur.half) return Glyphs.restHalf;
    if (base >= Dur.quarter) return Glyphs.restQuarter;
    if (base >= Dur.eighth) return Glyphs.rest8th;
    if (base >= Dur.sixteenth) return Glyphs.rest16th;
    if (base >= Dur.thirtySecond) return Glyphs.rest32nd;
    if (base >= Dur.sixtyFourth) return Glyphs.rest64th;
    return Glyphs.rest128th;
  }

  static Glyph _headGlyph(NoteheadShape shape, Fraction base) {
    final cls = base >= Fraction.one ? 2 : (base >= Dur.half ? 1 : 0);
    final set = switch (shape) {
      NoteheadShape.normal => const [Glyphs.noteheadBlack, Glyphs.noteheadHalf, Glyphs.noteheadWhole],
      NoteheadShape.x => const [Glyphs.noteheadXBlack, Glyphs.noteheadXHalf, Glyphs.noteheadXWhole],
      NoteheadShape.circleX => const [Glyphs.noteheadCircleX, Glyphs.noteheadCircleXHalf, Glyphs.noteheadCircleXWhole],
      NoteheadShape.diamond => const [
        Glyphs.noteheadDiamondBlack,
        Glyphs.noteheadDiamondHalf,
        Glyphs.noteheadDiamondWhole,
      ],
      NoteheadShape.triangleUp => const [
        Glyphs.noteheadTriangleUpBlack,
        Glyphs.noteheadTriangleUpHalf,
        Glyphs.noteheadTriangleUpWhole,
      ],
      NoteheadShape.triangleDown => const [
        Glyphs.noteheadTriangleDownBlack,
        Glyphs.noteheadTriangleDownHalf,
        Glyphs.noteheadTriangleDownWhole,
      ],
      NoteheadShape.slashed => const [
        Glyphs.noteheadSlashedBlack1,
        Glyphs.noteheadSlashedHalf1,
        Glyphs.noteheadSlashedWhole1,
      ],
      NoteheadShape.plus => const [Glyphs.noteheadPlusBlack, Glyphs.noteheadPlusHalf, Glyphs.noteheadPlusWhole],
      NoteheadShape.xOrnate => const [Glyphs.noteheadXOrnate, Glyphs.noteheadXOrnate, Glyphs.noteheadXOrnate],
      NoteheadShape.xOrnateEllipse => const [
        Glyphs.noteheadXOrnateEllipse,
        Glyphs.noteheadXOrnateEllipse,
        Glyphs.noteheadXOrnateEllipse,
      ],
      NoteheadShape.circled => const [
        Glyphs.noteheadCircledBlack,
        Glyphs.noteheadCircledHalf,
        Glyphs.noteheadCircledWhole,
      ],
      NoteheadShape.slash => const [
        Glyphs.noteheadSlashVerticalEnds,
        Glyphs.noteheadSlashWhiteHalf,
        Glyphs.noteheadSlashWhiteWhole,
      ],
    };
    return set[cls];
  }

  NoteheadShape _shapeFor(Note n, InstrumentDef def) {
    if (n.notehead != null) return n.notehead!;
    if (n.has(NoteModifier.crossStick)) return NoteheadShape.x;
    if (n.has(NoteModifier.rimshot)) return NoteheadShape.slashed;
    if (n.has(NoteModifier.bell)) return NoteheadShape.diamond;
    if (n.has(NoteModifier.edge)) return NoteheadShape.xOrnate;
    return def.notehead;
  }

  _Geo _geometry(NItem it, _MeasurePlan plan, bool twoVoices) {
    final up = it.voice == Voice.up;
    if (it.isRest) {
      final g = _Geo(it, const [], up, false);
      final glyph = it.measureRest ? Glyphs.restWhole : _restGlyph(it.base);
      g.restGlyph = glyph;
      final isWhole = glyph == Glyphs.restWhole || glyph == Glyphs.restDoubleWhole;
      final isHalf = glyph == Glyphs.restHalf;
      if (_lines.length == 2) {
        // Each hand's rests stay outside its own line, away from the other hand.
        final line = up ? _lines.first : _lines.last;
        g.restP = isWhole || isHalf ? line : line + (up ? 1 : -1);
      } else if (!twoVoices) {
        g.restP = isWhole ? 2 : 0;
      } else if (up) {
        g.restP = isWhole ? 4 : (isHalf ? 2 : 2);
      } else {
        g.restP = isWhole ? -2 : -4;
      }
      g.left = 0;
      g.right = it.visible ? glyph.width + (it.dots > 0 ? 0.3 + it.dots * 0.5 : 0) : 0.5;
      return g;
    }
    final heads = <_Head>[];
    for (final n in it.notes) {
      final def = score.kit[n.instrument];
      heads.add(_Head(n, def.staffPosition, _headGlyph(_shapeFor(n, def), it.base)));
    }
    final hasStem = it.base < Fraction.one;
    final g = _Geo(it, heads, up, hasStem);
    // Place heads around the stem; adjacent positions (seconds) go to the other side.
    if (!hasStem) {
      heads.sort((a, b) => a.p.compareTo(b.p));
      _Head? prev;
      for (final h in heads) {
        h.left = 0;
        if (prev != null && h.p - prev.p == 1 && !prev.displaced) {
          h.left = prev.glyph.width;
          h.displaced = true;
        }
        prev = h;
      }
    } else if (up) {
      g.stemX = _normalHeadWidth - EngravingDefaults.stemThickness / 2;
      heads.sort((a, b) => a.p.compareTo(b.p));
      _Head? prev;
      for (final h in heads) {
        h.left = _normalHeadWidth - h.glyph.width;
        if (prev != null && h.p - prev.p <= 1 && !prev.displaced) {
          h.left = _normalHeadWidth - EngravingDefaults.stemThickness;
          h.displaced = true;
        }
        prev = h;
      }
    } else {
      g.stemX = EngravingDefaults.stemThickness / 2;
      heads.sort((a, b) => b.p.compareTo(a.p));
      _Head? prev;
      for (final h in heads) {
        h.left = 0;
        if (prev != null && prev.p - h.p <= 1 && !prev.displaced) {
          h.left = -h.glyph.width + EngravingDefaults.stemThickness;
          h.displaced = true;
        }
        prev = h;
      }
    }
    var left = heads.map((h) => h.left).reduce(math.min);
    var right = heads.map((h) => h.right).reduce(math.max);
    if (heads.any((h) => h.note.has(NoteModifier.ghost) && it.isFirstFragment)) {
      left -= 0.55;
      right += 0.55;
    }
    if (it.dots > 0) right += 0.35 + it.dots * 0.55;
    if (it.isFirstFragment && heads.any((h) => h.note.has(NoteModifier.choke))) right += 0.8;
    final beamed = plan.beamOf.containsKey(it);
    if (hasStem && !beamed && it.flagCount > 0) {
      right = math.max(right, g.stemX + 1.1);
    }
    final grace = it.isFirstFragment ? it.event?.grace : null;
    if (grace != null) {
      g.graceWidth = _graceWidth(grace);
      left -= g.graceWidth;
    }
    g.left = left;
    g.right = right;
    return g;
  }

  double _graceWidth(GraceNotes grace) {
    final head = _normalHeadWidth * _graceScale;
    final spacing = head + 0.35;
    final flag = grace.count == 1 ? 0.75 : 0.0;
    return grace.count * spacing + flag + 0.25;
  }

  double _timeSigWidth(TimeSignature ts) {
    if (ts.symbol != TimeSignatureSymbol.numeric) return Glyphs.timeSigCommon.width;
    final top = _timeSigGlyphs(_numeratorText(ts));
    final bottom = _timeSigGlyphs('${ts.beatValue}');
    double w(List<Glyph> gs) => gs.fold(0, (a, g) => a + g.right);
    return math.max(w(top), w(bottom));
  }

  String _numeratorText(TimeSignature ts) =>
      ts.showGrouping && ts.grouping != null ? ts.grouping!.join('+') : '${ts.beats}';

  List<Glyph> _timeSigGlyphs(String s) => [
    for (final ch in s.split(''))
      ch == '+'
          ? Glyphs.timeSigPlus
          : const [
              Glyphs.timeSig0,
              Glyphs.timeSig1,
              Glyphs.timeSig2,
              Glyphs.timeSig3,
              Glyphs.timeSig4,
              Glyphs.timeSig5,
              Glyphs.timeSig6,
              Glyphs.timeSig7,
              Glyphs.timeSig8,
              Glyphs.timeSig9,
            ][int.parse(ch)],
  ];

  /// Width of a measure in staff spaces at stretch factor [f].
  double _measureWidth(_MeasurePlan p, double f) {
    final cols = p.columns;
    var w = p.leading;
    if (cols.isEmpty) return w + 8 * f * style.spacing;
    w += cols.first.leftExt;
    for (final space in p.spaces) {
      w += space.at(f);
    }
    if (p.measureRests.isNotEmpty) w = math.max(w, p.leading + 6 * f);
    return w;
  }

  _Space _gap(_Column a, _Column b) {
    var min = a.rightExt + b.leftExt + 0.45;
    if (a.count != null || b.count != null) min = math.max(min, (a.countWidth + b.countWidth) / 2 + 0.5);
    for (var r = 0; r < math.max(a.stickingWidths.length, b.stickingWidths.length); r++) {
      final wa = r < a.stickingWidths.length ? a.stickingWidths[r] : 0.0;
      final wb = r < b.stickingWidths.length ? b.stickingWidths[r] : 0.0;
      min = math.max(min, (wa + wb) / 2 + 0.4);
    }
    return _Space(min, _space(b.local - a.local) * style.spacing);
  }

  /// Ideal distance for a duration: grows slower than the duration, unless spacing is
  /// proportional.
  double _space(Fraction d) => style.proportionalSpacing ? 1.5 * d.toDouble() * 16 : _ideal(d);

  _Space _tail(_MeasurePlan p) {
    final last = p.columns.last;
    final ideal = _space(p.nm.length - last.local) * style.spacing;
    final min = math.max(last.rightExt + 1.0, last.countWidth / 2 + 0.6);
    // Proportional: the next bar's leading space counts toward the time after the last note.
    return style.proportionalSpacing ? _Space(min, ideal, 1.0) : _Space(min, ideal * 0.9);
  }

  // ---------------------------------------------------------------------------------------
  // Drawing primitives (system-local coordinates; staff top line at y = 0).

  void _glyph(Glyph g, double x, double y, {double scale = 1, int key = -1}) =>
      _cmds.add(GlyphCommand(g, x, y, sp * scale, key: key));

  void _line(double x1, double y1, double x2, double y2, double width, {int key = -1}) =>
      _cmds.add(LineCommand(Offset(x1, y1), Offset(x2, y2), width, key: key));

  /// Draws text; [x] is the anchor per [align]; [y] is the top unless [baselineAt].
  Size _textAt(
    String s,
    double x,
    double y,
    TextStyle st, {
    TextAlign align = TextAlign.left,
    bool baselineAt = false,
    int key = -1,
    List<DrawCommand>? into,
  }) {
    final size = text.size(s, st);
    final top = baselineAt ? y - text.baseline(s, st) : y;
    (into ?? _cmds).add(TextCommand(s, x, top, st, size, align: align, key: key));
    return size;
  }

  /// Draws [label] in a box whose left edge is [x] and top is [y]; returns its right edge
  /// plus a gap.
  double _boxedLabel(String label, double x, double y, {int key = -1}) {
    final st = _annotationStyle.copyWith(fontStyle: FontStyle.normal, fontWeight: FontWeight.bold);
    final size = text.size(label, st);
    final padX = 0.35 * sp;
    final padY = 0.1 * sp;
    final t = 0.12 * sp;
    final x1 = x + size.width + 2 * padX;
    final y0 = y - padY;
    final y1 = y + size.height + padY;
    _line(x, y0, x1, y0, t, key: key);
    _line(x, y1, x1, y1, t, key: key);
    _line(x, y0 - t / 2, x, y1 + t / 2, t, key: key);
    _line(x1, y0 - t / 2, x1, y1 + t / 2, t, key: key);
    _textAt(label, x + padX, y, st, key: key);
    return x1 + 0.6 * sp;
  }

  void _drawStaff(double x0, double x1) {
    final t = EngravingDefaults.staffLineThickness * sp;
    for (final p in _lines) {
      _line(x0 + _labelWidth, _y(p), x1, _y(p), t);
    }
  }

  /// The clef, after the line labels when there are any.
  void _drawClef(double x0) {
    for (final MapEntry(key: p, value: label) in _staffLabels.entries) {
      final size = text.size(label, _staffLabelStyle);
      _textAt(label, x0 + _labelWidth - 0.6 * sp - size.width, _y(p) - size.height / 2, _staffLabelStyle);
    }
    _glyph(Glyphs.unpitchedPercussionClef1, x0 + _labelWidth + 0.6 * sp, _y(0));
  }

  void _drawTimeSig(TimeSignature ts, double x, double width) {
    if (ts.symbol != TimeSignatureSymbol.numeric) {
      _glyph(ts.symbol == TimeSignatureSymbol.common ? Glyphs.timeSigCommon : Glyphs.timeSigCutCommon, x, _y(0));
      return;
    }
    void row(String s, int p) {
      final gs = _timeSigGlyphs(s);
      final w = gs.fold<double>(0, (a, g) => a + g.right);
      var cx = x + (width - w) / 2 * sp;
      for (final g in gs) {
        _glyph(g, cx, _y(p));
        cx += g.right * sp;
      }
    }

    row(_numeratorText(ts), 2);
    row('${ts.beatValue}', -2);
  }

  void _drawBarline(double x, BarlineType type) {
    final thin = EngravingDefaults.thinBarlineThickness * sp;
    final thick = EngravingDefaults.thickBarlineThickness * sp;
    final sep = EngravingDefaults.thinThickBarlineSeparation * sp;
    switch (type) {
      case BarlineType.none:
        return;
      case BarlineType.single:
        _line(x - thin / 2, _staffTop, x - thin / 2, _staffBottom, thin);
      case BarlineType.double:
        _line(x - thin / 2, _staffTop, x - thin / 2, _staffBottom, thin);
        _line(x - thin * 1.5 - sep, _staffTop, x - thin * 1.5 - sep, _staffBottom, thin);
      case BarlineType.end:
        _line(x - thick / 2, _staffTop, x - thick / 2, _staffBottom, thick);
        _line(x - thick - sep - thin / 2, _staffTop, x - thick - sep - thin / 2, _staffBottom, thin);
    }
  }

  // ---------------------------------------------------------------------------------------
  // Measures.

  double _drawMeasure(
    int system,
    _MeasurePlan p,
    MeasureBox box,
    double x,
    double f, {
    double? width,
    required bool isFirstInSystem,
    required bool isLastMeasure,
  }) {
    box.x0 = x;
    var cx = x + 1.0 * sp;
    if (p.showTimeSig) {
      _drawTimeSig(p.nm.timeSignature, cx, p.timeSigWidth);
      cx += (p.timeSigWidth + 1.2) * sp;
    }
    box.contentX0 = cx;
    final cols = p.columns;
    double end;
    if (cols.isEmpty) {
      end = x + _measureWidth(p, f) * sp;
    } else {
      var colX = cx + cols.first.leftExt * sp;
      for (var i = 0; i < cols.length; i++) {
        cols[i].box.x = colX;
        if (i + 1 < cols.length) colX += p.spaces[i].at(f) * sp;
      }
      end = colX + p.spaces.last.at(f) * sp;
      end = math.max(end, x + _measureWidth(p, f) * sp);
    }
    if (width != null) end = x + width;
    box.x1 = end;

    for (final c in cols) {
      for (final g in c.geos) {
        c.box.items.add(g.item);
        final it = g.item;
        c.box.events.add(
          EventRef(
            p.nm.index,
            it.voice,
            it.path,
            it.isRest ? null : it.event,
            writtenValue: it.base,
            dots: it.dots,
            tuplets: [for (var t = it.tuplet; t != null; t = t.parent) (t.source.actual, t.source.normal)].reversed
                .toList(),
            tiedFromPrevious: !it.isRest && !it.isFirstFragment,
          ),
        );
        _drawGeo(system, p, g, c.box.x + g.shift * sp, c.box.id);
      }
    }
    for (final entry in p.measureRests.entries) {
      final g = entry.value;
      final w = g.restGlyph!.width * sp;
      _glyph(g.restGlyph!, (box.contentX0 + end) / 2 - w / 2, _y(g.restP));
    }
    for (final v in Voice.values) {
      _drawStemsAndBeams(p, v);
    }
    for (final v in Voice.values) {
      _drawItemMarks(p, v);
      _drawTuplets(p, v);
    }
    final barline = p.source.barline ?? (isLastMeasure ? BarlineType.end : BarlineType.single);
    _drawBarline(end, barline);
    return end;
  }

  void _drawGeo(int system, _MeasurePlan p, _Geo g, double colX, int key) {
    final it = g.item;
    if (!it.visible) return;
    if (g.isRest) {
      final glyph = g.restGlyph!;
      final y = _y(g.restP);
      _glyph(glyph, colX, y);
      for (var d = 0; d < it.dots; d++) {
        final dp = g.restP.isEven ? g.restP + 1 : g.restP;
        _glyph(Glyphs.augmentationDot, colX + (glyph.width + 0.3 + d * 0.55) * sp, _y(dp));
      }
      _drawn[it] = _Drawn(system, g, colX)..outer = it.voice == Voice.up ? y - glyph.top * sp : y - glyph.bottom * sp;
      return;
    }
    final drawn = _Drawn(system, g, colX);
    _drawn[it] = drawn;
    final first = it.isFirstFragment;
    var maxRight = double.negativeInfinity;
    for (final h in g.heads) {
      final hx = colX + h.left * sp;
      final hy = _y(h.p);
      _glyph(h.glyph, hx, hy, key: key);
      drawn.heads[h.note.instrument] = (hx, hx + h.glyph.width * sp, hy);
      maxRight = math.max(maxRight, hx + h.glyph.width * sp);
      _ledgers(h.p, hx, hx + h.glyph.width * sp, key, 1);
      if (first && h.note.has(NoteModifier.ghost)) {
        _glyph(Glyphs.noteheadParenthesisLeft, hx - 0.5 * sp, hy, key: key);
        _glyph(Glyphs.noteheadParenthesisRight, hx + (h.glyph.width + 0.08) * sp, hy, key: key);
      }
      if (first && h.note.has(NoteModifier.choke)) {
        final gx = hx + (h.glyph.width + (h.note.has(NoteModifier.ghost) ? 0.6 : 0.15)) * sp;
        _glyph(Glyphs.pictChokeCymbal, gx, hy - 0.2 * sp, scale: 0.85, key: key);
      }
    }
    if (it.dots > 0) {
      final ghostPad = first && g.heads.any((h) => h.note.has(NoteModifier.ghost)) ? 0.5 * sp : 0.0;
      final ys = <int>{for (final h in g.heads) h.p.isEven ? h.p + 1 : h.p};
      for (final dp in ys) {
        for (var d = 0; d < it.dots; d++) {
          _glyph(Glyphs.augmentationDot, maxRight + ghostPad + (0.35 + d * 0.55) * sp, _y(dp), key: key);
        }
      }
    }
    final grace = first ? it.event?.grace : null;
    if (grace != null) _drawGrace(grace, g, colX, key);
  }

  void _ledgers(int p, double left, double right, int key, double scale) {
    final t = EngravingDefaults.legerLineThickness * sp * scale;
    final ext = EngravingDefaults.legerLineExtension * sp * scale;
    // Ledger lines extend a five-line staff; on fewer lines notes off the lines just float.
    if (_lines.length != 5) return;
    if (p >= 6) {
      for (var l = 6; l <= p; l += 2) {
        _line(left - ext, _y(l), right + ext, _y(l), t, key: key);
      }
    } else if (p <= -6) {
      for (var l = -6; l >= p; l -= 2) {
        _line(left - ext, _y(l), right + ext, _y(l), t, key: key);
      }
    }
  }

  void _drawGrace(GraceNotes grace, _Geo g, double colX, int key) {
    final s = _graceScale;
    final inst = grace.instrument ?? g.heads.first.note.instrument;
    final def = score.kit[inst];
    final glyph = _headGlyph(def.notehead, grace.value);
    final p = def.staffPosition;
    final hy = _y(p);
    final headW = _normalHeadWidth * s;
    final spacing = headW + 0.35;
    final mainLeft =
        g.heads.map((h) => h.left).reduce(math.min) - (g.heads.any((h) => h.note.has(NoteModifier.ghost)) ? 0.55 : 0);
    final startX = colX + (mainLeft - g.graceWidth) * sp;
    final stemT = EngravingDefaults.stemThickness * sp;
    final stemLen = 2.6 * sp;
    final topY = math.min(hy, _y(4)) - stemLen;
    final stemXs = <double>[];
    for (var i = 0; i < grace.count; i++) {
      final hx = startX + i * spacing * sp;
      _glyph(glyph, hx, hy, scale: s, key: key);
      _ledgers(p, hx, hx + headW * sp, key, s);
      final sx = hx + (headW - EngravingDefaults.stemThickness * s / 2) * sp;
      stemXs.add(sx);
      final anchor = glyph.anchor('stemUpSE')?.y ?? 0.168;
      _line(sx, hy - anchor * s * sp, sx, topY, stemT * s, key: key);
    }
    final levels = _flagCount(grace.value);
    if (grace.count == 1) {
      final flag = _flagGlyph(levels, true);
      final fx = stemXs.first - stemT * s / 2;
      _glyph(flag, fx, topY, scale: s, key: key);
      if (grace.slashed) {
        final sw = Glyphs.flag8thUp.anchor('graceNoteSlashSW')!;
        final ne = Glyphs.flag8thUp.anchor('graceNoteSlashNE')!;
        _line(
          fx + sw.x * s * sp,
          topY - sw.y * s * sp,
          fx + ne.x * s * sp,
          topY - ne.y * s * sp,
          stemT * s * 1.2,
          key: key,
        );
      }
    } else {
      final t = EngravingDefaults.beamThickness * s * sp;
      for (var l = 0; l < levels; l++) {
        final by = topY + l * _beamLevelGap * s * sp;
        final a = stemXs.first - stemT * s / 2;
        final b = stemXs.last + stemT * s / 2;
        _cmds.add(PolygonCommand([Offset(a, by), Offset(b, by), Offset(b, by + t), Offset(a, by + t)], key: key));
      }
      if (grace.slashed) {
        final sx = stemXs.first;
        _line(sx - 0.55 * sp, topY + 1.6 * sp, sx + 0.75 * sp, topY + 0.2 * sp, stemT * s * 1.2, key: key);
      }
    }
    final sticking = grace.sticking;
    if (style.showSticking && sticking != null) {
      for (var i = 0; i < grace.count && i < sticking.length; i++) {
        final hx = startX + i * spacing * sp + headW * sp / 2;
        _textAt(
          sticking[i],
          hx,
          topY - 0.25 * sp - text.size(sticking[i], _graceStickingStyle).height,
          _graceStickingStyle,
          align: TextAlign.center,
          key: key,
        );
      }
    }
    if (grace.slur) {
      final mainHead = g.heads.first;
      final x1 = startX + (grace.count - 1) * spacing * sp + headW * sp / 2;
      final x2 = colX + (mainHead.left + mainHead.glyph.width / 2) * sp;
      final y1 = hy + 0.5 * sp;
      final y2 = _y(mainHead.p) + 0.6 * sp;
      _cmds.add(_arc(x1, y1, x2, y2, 0.6 * sp, true, key: key));
    }
  }

  static int _flagCount(Fraction base) {
    var count = 0;
    var v = base;
    while (v <= Dur.eighth) {
      count++;
      v = v.scale(2);
    }
    return count;
  }

  static Glyph _flagGlyph(int levels, bool up) {
    const ups = [Glyphs.flag8thUp, Glyphs.flag16thUp, Glyphs.flag32ndUp, Glyphs.flag64thUp, Glyphs.flag128thUp];
    const downs = [
      Glyphs.flag8thDown,
      Glyphs.flag16thDown,
      Glyphs.flag32ndDown,
      Glyphs.flag64thDown,
      Glyphs.flag128thDown,
    ];
    final i = (levels - 1).clamp(0, 4);
    return up ? ups[i] : downs[i];
  }

  /// Stem attach point y of the head furthest from the stem end, and the y of the head
  /// nearest to it.
  (double attach, double extreme) _stemAnchors(_Geo g) {
    if (g.stemUp) {
      final low = g.heads.reduce((a, b) => a.p <= b.p ? a : b);
      final high = g.heads.reduce((a, b) => a.p >= b.p ? a : b);
      final a = low.glyph.anchor('stemUpSE')?.y ?? 0.168;
      return (_y(low.p) - a * sp, _y(high.p));
    } else {
      final high = g.heads.reduce((a, b) => a.p >= b.p ? a : b);
      final low = g.heads.reduce((a, b) => a.p <= b.p ? a : b);
      final a = high.glyph.anchor('stemDownNW')?.y ?? -0.168;
      return (_y(high.p) - a * sp, _y(low.p));
    }
  }

  double _extraStem(NItem it) {
    var extra = 0.0;
    if (it.flagCount > 2) extra += (it.flagCount - 2) * _beamLevelGap;
    if (it.event?.roll != null && it.flagCount > 0) extra += 0.5;
    return extra;
  }

  void _drawStemsAndBeams(_MeasurePlan p, Voice v) {
    final stemT = EngravingDefaults.stemThickness * sp;
    final groups = p.beams[v]!;
    final inBeam = <NItem>{};
    for (final group in groups) {
      final members = [
        for (final it in group.notes)
          if (_drawn[it] != null && p.geoOf[it]!.hasStem) it,
      ];
      if (members.length < 2) continue;
      inBeam.addAll(members);
      final up = v == Voice.up;
      final dir = up ? -1.0 : 1.0;
      final maxLevels = members.map((m) => m.flagCount).reduce(math.max);
      final xs = <double>[];
      final ideals = <double>[];
      for (final m in members) {
        final d = _drawn[m]!;
        final g = d.geo;
        xs.add(d.colX + g.stemX * sp);
        final (_, extreme) = _stemAnchors(g);
        final len = _stemLength + math.max(0, maxLevels - 2) * _beamLevelGap + (m.event?.roll != null ? 0.75 : 0);
        var ideal = extreme + dir * len * sp;
        // Stems reach at least the middle line.
        ideal = up ? math.min(ideal, _y(0)) : math.max(ideal, _y(0));
        ideals.add(ideal);
      }
      final dx = xs.last - xs.first;
      var slope = 0.0;
      if (style.slopedBeams && dx > 0) {
        slope = (ideals.last - ideals.first) / dx;
        final maxSlope = 1.0 * sp / dx;
        slope = slope.clamp(-maxSlope, maxSlope);
        // Flatten when an inner note is more extreme than both ends.
        for (var i = 1; i < ideals.length - 1; i++) {
          final beyond = up
              ? ideals[i] < math.min(ideals.first, ideals.last)
              : ideals[i] > math.max(ideals.first, ideals.last);
          if (beyond) slope = 0;
        }
      }
      double line(double x) => ideals.first + slope * (x - xs.first);
      var shift = 0.0;
      for (var i = 0; i < xs.length; i++) {
        final diff = ideals[i] - line(xs[i]);
        shift = up ? math.min(shift, diff) : math.max(shift, diff);
      }
      double beamY(double x) => line(x) + shift;

      for (var i = 0; i < members.length; i++) {
        final d = _drawn[members[i]]!;
        final (attach, _) = _stemAnchors(d.geo);
        final endY = beamY(xs[i]);
        _line(xs[i], attach, xs[i], endY, stemT, key: _keyOf(members[i]));
        d.stemTop = up ? endY : attach;
        d.stemBottom = up ? attach : endY;
        d.outer = endY;
      }
      final t = EngravingDefaults.beamThickness * sp;
      void beam(double x1, double x2, int level) {
        final off = -dir * (level - 1) * _beamLevelGap * sp;
        final y1 = beamY(x1) + off;
        final y2 = beamY(x2) + off;
        final th = -dir * t;
        _cmds.add(PolygonCommand([Offset(x1, y1), Offset(x2, y2), Offset(x2, y2 + th), Offset(x1, y1 + th)]));
      }

      beam(xs.first - stemT / 2, xs.last + stemT / 2, 1);
      for (var level = 2; level <= maxLevels; level++) {
        var i = 0;
        while (i < members.length) {
          if (members[i].flagCount < level) {
            i++;
            continue;
          }
          var j = i;
          while (j + 1 < members.length &&
              members[j + 1].flagCount >= level &&
              _adjacentInGroup(group, members[j], members[j + 1])) {
            j++;
          }
          if (j > i) {
            beam(xs[i] - stemT / 2, xs[j] + stemT / 2, level);
          } else {
            final hook = math.min(
              1.1 * sp,
              (i > 0 ? xs[i] - xs[i - 1] : (i + 1 < xs.length ? xs[i + 1] - xs[i] : sp)) * 0.5,
            );
            final right = _hookRight(members, i);
            if (right) {
              beam(xs[i] - stemT / 2, xs[i] + hook, level);
            } else {
              beam(xs[i] - hook, xs[i] + stemT / 2, level);
            }
          }
          i = j + 1;
        }
      }
    }
    // Unbeamed stems and flags.
    for (final it in p.nm.voices[v]!) {
      if (it.isRest || inBeam.contains(it)) continue;
      final d = _drawn[it];
      if (d == null) continue;
      final g = d.geo;
      final (attach, extreme) = _stemAnchors(g);
      if (!g.hasStem) {
        final top = g.heads.map((h) => _y(h.p)).reduce(math.min) - 0.5 * sp;
        final bottom = g.heads.map((h) => _y(h.p)).reduce(math.max) + 0.5 * sp;
        d.stemTop = top;
        d.stemBottom = bottom;
        d.outer = v == Voice.up ? top : bottom;
        continue;
      }
      final x = d.colX + g.stemX * sp;
      final up = g.stemUp;
      final len = (_stemLength + _extraStem(it)) * sp;
      var endY = up ? extreme - len : extreme + len;
      endY = up ? math.min(endY, _y(0)) : math.max(endY, _y(0));
      _line(x, attach, x, endY, stemT, key: _keyOf(it));
      d.stemTop = up ? endY : attach;
      d.stemBottom = up ? attach : endY;
      d.outer = endY;
      if (it.flagCount > 0) {
        final flag = _flagGlyph(it.flagCount, up);
        final anchor = flag.anchor(up ? 'stemUpNW' : 'stemDownSW');
        final ay = (anchor?.y ?? 0) * sp;
        _glyph(flag, x - stemT / 2, endY + ay, key: _keyOf(it));
        d.outer = up ? endY + ay - flag.top * sp : endY + ay - flag.bottom * sp;
      }
    }
  }

  bool _adjacentInGroup(BeamGroup group, NItem a, NItem b) {
    final ia = group.items.indexOf(a);
    final ib = group.items.indexOf(b);
    return ib == ia + 1;
  }

  bool _hookRight(List<NItem> members, int i) {
    if (i == 0) return true;
    if (i == members.length - 1) return false;
    final m = members[i];
    final pair = m.base.scale(2);
    final start = m.tuplet != null ? m.start - m.tuplet!.start : m.start;
    return start.mod(pair).isZero;
  }

  int _keyOf(NItem it) {
    for (final c in _columns.reversed) {
      if (c.measureIndex == it.measureIndex && c.localTime == it.start) return c.id;
      if (c.measureIndex < it.measureIndex) break;
    }
    return -1;
  }

  void _drawItemMarks(_MeasurePlan p, Voice v) {
    for (final it in p.nm.voices[v]!) {
      final d = _drawn[it];
      if (d == null || it.isRest) continue;
      final g = d.geo;
      final key = _keyOf(it);
      final up = v == Voice.up;
      final roll = it.event?.roll;
      if (roll != null) _drawRoll(roll, d, it, key);
      if (!it.isFirstFragment) continue;
      final ev = it.event;
      final headCenter = d.colX + (g.heads.first.left + g.heads.first.glyph.width / 2) * sp;
      var outer = up ? math.min(d.outer, d.stemTop) : math.max(d.outer, d.stemBottom);
      if (up) {
        outer = math.min(outer, -0.2 * sp);
      } else {
        outer = math.max(outer, 4.2 * sp);
      }
      void place(Glyph above, Glyph below, {double scale = 1}) {
        final gl = up ? above : below;
        final gap = 0.45 * sp;
        final w = gl.width * sp * scale;
        if (up) {
          final y = outer - gap - gl.bottom * sp * scale;
          _glyph(gl, headCenter - w / 2 - gl.left * sp * scale, y, scale: scale, key: key);
          outer = y - gl.top * sp * scale;
        } else {
          final y = outer + gap - gl.top * sp * scale;
          _glyph(gl, headCenter - w / 2 - gl.left * sp * scale, y, scale: scale, key: key);
          outer = y - gl.bottom * sp * scale;
        }
      }

      final arts = ev?.articulations ?? const {};
      if (arts.contains(Articulation.staccato)) place(Glyphs.articStaccatoAbove, Glyphs.articStaccatoBelow);
      if (arts.contains(Articulation.tenuto)) place(Glyphs.articTenutoAbove, Glyphs.articTenutoBelow);
      if (arts.contains(Articulation.accent)) place(Glyphs.articAccentAbove, Glyphs.articAccentBelow);
      if (arts.contains(Articulation.marcato)) place(Glyphs.articMarcatoAbove, Glyphs.articMarcatoBelow);
      final mods = {for (final h in g.heads) ...h.note.modifiers};
      if (mods.contains(NoteModifier.closed)) place(Glyphs.brassMuteClosed, Glyphs.brassMuteClosed, scale: 0.85);
      if (mods.contains(NoteModifier.halfOpen)) place(Glyphs.pictHalfOpen2, Glyphs.pictHalfOpen2, scale: 0.7);
      if (mods.contains(NoteModifier.open)) place(Glyphs.pictOpen, Glyphs.pictOpen, scale: 0.7);
      d.outer = outer;
    }
  }

  void _drawRoll(Roll roll, _Drawn d, NItem it, int key) {
    final g = d.geo;
    final glyph = roll.type == RollType.buzz
        ? Glyphs.buzzRoll
        : const [Glyphs.tremolo1, Glyphs.tremolo2, Glyphs.tremolo3, Glyphs.tremolo4][(roll.strokes - 1).clamp(0, 3)];
    if (!g.hasStem) {
      final hx = d.colX + (g.heads.first.left + g.heads.first.glyph.width / 2) * sp;
      final top = g.heads.map((h) => _y(h.p)).reduce(math.min);
      _glyph(glyph, hx, top - 1.4 * sp, key: key);
      return;
    }
    final x = d.colX + g.stemX * sp;
    final (_, extreme) = _stemAnchors(g);
    final cy = g.stemUp ? extreme - 1.75 * sp : extreme + 1.75 * sp;
    _glyph(glyph, x, cy, key: key);
  }

  void _drawTuplets(_MeasurePlan p, Voice v) {
    final up = v == Voice.up;
    final spans = <TupletSpan>[];
    void collect(TupletSpan s) {
      for (final c in s.children) {
        collect(c);
      }
      spans.add(s);
    }

    for (final s in p.nm.tuplets[v]!) {
      collect(s);
    }
    final outerOf = <TupletSpan, double>{};
    for (final span in spans) {
      final items = span.allItems.where((i) => i.visible && _drawn[i] != null).toList();
      if (items.isEmpty) continue;
      var extreme = up ? _staffTop : _staffBottom;
      for (final it in items) {
        final d = _drawn[it]!;
        extreme = up ? math.min(extreme, d.outer) : math.max(extreme, d.outer);
      }
      for (final c in span.children) {
        final o = outerOf[c];
        if (o != null) extreme = up ? math.min(extreme, o) : math.max(extreme, o);
      }
      final firstD = _drawn[items.first]!;
      final lastD = _drawn[items.last]!;
      final x0 = firstD.colX - 0.15 * sp;
      final lastW = lastD.geo.heads.isEmpty ? (lastD.geo.restGlyph?.width ?? 1) : _normalHeadWidth;
      final x1 = lastD.colX + (lastW + 0.15) * sp;
      final s = span.source;
      final numberText = switch (s.number) {
        TupletNumber.none => '',
        TupletNumber.number => '${s.actual}',
        TupletNumber.ratio => '${s.actual}:${s.normal}',
        TupletNumber.auto => _conventional(s.actual, s.normal) ? '${s.actual}' : '${s.actual}:${s.normal}',
      };
      final showBracket = switch (s.bracket) {
        TupletBracket.always => true,
        TupletBracket.never => false,
        TupletBracket.auto => !_isSingleBeam(p, span),
      };
      const numScale = 0.8;
      final numGlyphs = [
        for (final ch in numberText.split(''))
          if (ch.isNotEmpty)
            ch == ':'
                ? Glyphs.tupletColon
                : const [
                    Glyphs.tuplet0,
                    Glyphs.tuplet1,
                    Glyphs.tuplet2,
                    Glyphs.tuplet3,
                    Glyphs.tuplet4,
                    Glyphs.tuplet5,
                    Glyphs.tuplet6,
                    Glyphs.tuplet7,
                    Glyphs.tuplet8,
                    Glyphs.tuplet9,
                  ][int.parse(ch)],
      ];
      final numW = numGlyphs.fold<double>(0, (a, g) => a + g.right * numScale) * sp;
      final numH = 1.5 * numScale * sp;
      final gap = 0.6 * sp;
      final lineY = up ? extreme - gap - numH / 2 : extreme + gap + numH / 2;
      final mid = (x0 + x1) / 2;
      if (numGlyphs.isNotEmpty) {
        var nx = mid - numW / 2;
        for (final g in numGlyphs) {
          _glyph(g, nx, lineY + numH / 2, scale: numScale);
          nx += g.right * numScale * sp;
        }
      }
      if (showBracket) {
        final t = EngravingDefaults.tupletBracketThickness * sp;
        final hook = (up ? 1 : -1) * 0.6 * sp;
        final pad = numGlyphs.isEmpty ? 0.0 : numW / 2 + 0.3 * sp;
        _line(x0, lineY + hook, x0, lineY, t);
        _line(x0, lineY, mid - pad, lineY, t);
        _line(mid + pad, lineY, x1, lineY, t);
        _line(x1, lineY, x1, lineY + hook, t);
      }
      outerOf[span] = up ? lineY - numH / 2 : lineY + numH / 2;
    }
    // Propagate extents to items so lanes clear the brackets.
    for (final span in spans) {
      final o = outerOf[span];
      if (o == null) continue;
      for (final it in span.allItems) {
        final d = _drawn[it];
        if (d != null) d.outer = up ? math.min(d.outer, o) : math.max(d.outer, o);
      }
    }
  }

  static bool _conventional(int actual, int normal) {
    var pow2 = 1;
    while (pow2 * 2 < actual) {
      pow2 *= 2;
    }
    if (normal == pow2) return true;
    final isPow2 = actual > 0 && (actual & (actual - 1)) == 0;
    return isPow2 && normal * 2 == actual * 3;
  }

  bool _isSingleBeam(_MeasurePlan p, TupletSpan span) {
    final all = span.allItems.where((i) => i.visible).toList();
    if (all.isEmpty || all.first.isRest || all.last.isRest) return false;
    final group = p.beamOf[all.first];
    if (group == null) return false;
    final notes = all.where((i) => !i.isRest);
    if (!notes.every((i) => identical(p.beamOf[i], group))) return false;
    final spanItems = all.toSet();
    return group.items.every(spanItems.contains);
  }

  // ---------------------------------------------------------------------------------------
  // Lanes: sticking and annotations above, dynamics and counts below.

  void _drawLanes(int system, List<_MeasurePlan> ms, _Lanes lanes, Rect bounds) {
    final stickingAbove = style.stickingPosition == StickingPosition.above;
    final rowH = text.size('RL', _stickingStyle).height * 0.95;
    var maxRows = 0;
    for (final p in ms) {
      for (final c in p.columns) {
        maxRows = math.max(maxRows, c.stickingWidths.length);
      }
    }
    var top = bounds.top;
    var bottom = bounds.bottom;
    // Sticking.
    if (style.showSticking && maxRows > 0) {
      final baseY = stickingAbove ? top - 0.5 * sp - rowH * maxRows : bottom + 0.4 * sp;
      lanes.stickingTop = baseY;
      for (final p in ms) {
        for (final c in p.columns) {
          for (final g in c.geos) {
            if (g.isRest || !g.item.isFirstFragment) continue;
            final rows = g.item.event?.sticking ?? const [];
            final cx = c.box.x + g.shift * sp + _headCenter(g) * sp;
            for (var r = 0; r < rows.length; r++) {
              final rowIndex = stickingAbove ? maxRows - 1 - r : r;
              _textAt(rows[r], cx, baseY + rowIndex * rowH, _stickingStyle, align: TextAlign.center, key: c.box.id);
            }
          }
        }
      }
      if (stickingAbove) {
        top = baseY;
      } else {
        bottom = baseY + rowH * maxRows;
      }
    }
    // Annotations and tempo changes.
    final annH = text.size('Ag', _annotationStyle).height;
    var hasAnnotations = false;
    for (final p in ms) {
      final tempo = p.source.tempo;
      if ((tempo != null && p.nm.index > 0) || p.source.label != null) hasAnnotations = true;
      for (final c in p.columns) {
        if (c.geos.any((g) => g.item.isFirstFragment && g.item.event?.text != null)) hasAnnotations = true;
      }
    }
    if (hasAnnotations) {
      final y = top - 0.4 * sp - annH;
      for (final p in ms) {
        var x = p.box!.contentX0;
        final label = p.source.label;
        if (label != null) x = math.max(x, _boxedLabel(label, p.box!.x0, y, key: p.box!.columns.firstOrNull?.id ?? -1));
        final tempo = p.source.tempo;
        if (tempo != null && p.nm.index > 0) {
          _tempoMark(
            tempo,
            x,
            y + annH * 0.8,
            _annotationStyle.copyWith(fontStyle: FontStyle.normal, fontWeight: FontWeight.bold),
          );
        }
        for (final c in p.columns) {
          for (final g in c.geos) {
            final t = g.item.isFirstFragment ? g.item.event?.text : null;
            if (t == null) continue;
            _textAt(t, c.box.x + g.shift * sp, y, _annotationStyle, key: c.box.id);
          }
        }
      }
      top = ms.any((p) => p.source.label != null) ? y - 0.25 * sp : y;
    }
    // Dynamics and hairpins.
    var hasDynamics = false;
    if (style.showDynamics) {
      for (final p in ms) {
        for (final c in p.columns) {
          for (final g in c.geos) {
            final ev = g.item.isFirstFragment ? g.item.event : null;
            if (ev?.dynamic != null || ev?.hairpin != null) hasDynamics = true;
          }
        }
      }
    }
    if (hasDynamics) {
      lanes.hasDynamics = true;
      final dynTop = bottom + 0.7 * sp;
      lanes.dynamicsTop = dynTop;
      for (final p in ms) {
        for (final c in p.columns) {
          for (final g in c.geos) {
            final dyn = g.item.isFirstFragment ? g.item.event?.dynamic : null;
            if (dyn == null) continue;
            final glyph = _dynamicGlyph(dyn);
            final cx = c.box.x + g.shift * sp + _headCenter(g) * sp;
            final oc = glyph.anchor('opticalCenter')?.x ?? glyph.width / 2;
            _glyph(glyph, cx - oc * sp, dynTop + glyph.top * sp, key: c.box.id);
          }
        }
      }
      bottom = dynTop + 2.4 * sp;
    }
    // Counts.
    if (style.showCounts) {
      final y = bottom + 0.5 * sp;
      final labels = <(_Column, double, double)>[];
      int rank(String label) => int.tryParse(label) != null ? 2 : (label == '&' ? 1 : 0);
      for (final p in ms) {
        for (final c in p.columns) {
          final label = c.count;
          if (label == null) continue;
          final cx = c.box.x + _normalHeadWidth / 2 * sp;
          final half = c.countWidth * sp / 2 + 0.15 * sp;
          if (style.countDensity == CountDensity.thinned) {
            // Labels that would touch: keep the more important one.
            while (labels.isNotEmpty && labels.last.$3 > cx - half) {
              if (rank(labels.last.$1.count!) >= rank(label)) break;
              labels.removeLast();
            }
            if (labels.isNotEmpty && labels.last.$3 > cx - half) continue;
          }
          labels.add((c, cx, cx + half));
        }
      }
      for (final (c, cx, _) in labels) {
        _textAt(c.count!, cx, y, _countStyle, align: TextAlign.center, key: c.box.id);
      }
    }
  }

  double _headCenter(_Geo g) {
    if (g.heads.isEmpty) return (g.restGlyph?.width ?? 1) / 2;
    final h = g.heads.firstWhere((h) => !h.displaced, orElse: () => g.heads.first);
    return h.left + h.glyph.width / 2;
  }

  Glyph _dynamicGlyph(Dynamic d) => switch (d) {
    Dynamic.ppp => Glyphs.dynamicPPP,
    Dynamic.pp => Glyphs.dynamicPP,
    Dynamic.p => Glyphs.dynamicPiano,
    Dynamic.mp => Glyphs.dynamicMP,
    Dynamic.mf => Glyphs.dynamicMF,
    Dynamic.f => Glyphs.dynamicForte,
    Dynamic.ff => Glyphs.dynamicFF,
    Dynamic.fff => Glyphs.dynamicFFF,
    Dynamic.sf => Glyphs.dynamicSforzando1,
    Dynamic.sfz => Glyphs.dynamicSforzato,
    Dynamic.fp => Glyphs.dynamicFortePiano,
    Dynamic.rfz => Glyphs.dynamicRinforzando2,
    Dynamic.n => Glyphs.dynamicNiente,
  };

  // ---------------------------------------------------------------------------------------
  // Spanners drawn after systems are placed (absolute coordinates).

  PathCommand _arc(double x1, double y1, double x2, double y2, double height, bool down, {int key = -1}) {
    final dir = down ? 1.0 : -1.0;
    final mid = EngravingDefaults.tieMidpointThickness * sp;
    final h = dir * height;
    final c1 = Offset(x1 + (x2 - x1) * 0.25, y1 + h * 1.33);
    final c2 = Offset(x1 + (x2 - x1) * 0.75, y2 + h * 1.33);
    final c1i = Offset(c1.dx, c1.dy - dir * mid);
    final c2i = Offset(c2.dx, c2.dy - dir * mid);
    return PathCommand(Offset(x1, y1), [(c1, c2, Offset(x2, y2)), (c2i, c1i, Offset(x1, y1))], key: key);
  }

  void _drawTies() {
    final byVoice = <Voice, List<NItem>>{for (final v in Voice.values) v: []};
    final ordered = _drawn.keys.where((i) => !i.isRest).toList()
      ..sort((a, b) {
        final m = a.measureIndex.compareTo(b.measureIndex);
        return m != 0 ? m : a.start.compareTo(b.start);
      });
    for (final it in ordered) {
      byVoice[it.voice]!.add(it);
    }
    for (final list in byVoice.values) {
      for (var i = 0; i + 1 < list.length; i++) {
        final a = list[i];
        if (a.tiesForward.isEmpty) continue;
        final b = list[i + 1];
        final da = _drawn[a]!;
        final db = _drawn[b]!;
        final down = a.voice == Voice.up;
        for (final inst in a.tiesForward) {
          final ha = da.heads[inst];
          final hb = db.heads[inst];
          if (ha == null || hb == null) continue;
          final offA = _systemOffsets[da.system];
          final offB = _systemOffsets[db.system];
          final dy = (down ? 0.55 : -0.55) * sp;
          if (da.system == db.system) {
            final x1 = ha.$2 + 0.1 * sp;
            final x2 = hb.$1 - 0.1 * sp;
            final h = math.min(1.0 * sp, math.max(0.35 * sp, (x2 - x1) * 0.12));
            _all.add(_arc(x1, ha.$3 + offA + dy, x2, hb.$3 + offB + dy, h, down));
          } else {
            final xEnd = _systemStaffRight[da.system] - 0.2 * sp;
            _all.add(_arc(ha.$2 + 0.1 * sp, ha.$3 + offA + dy, xEnd, ha.$3 + offA + dy, 0.5 * sp, down));
            final xStart = _systemStaffLeft[db.system] + _headerWidth();
            _all.add(_arc(xStart, hb.$3 + offB + dy, hb.$1 - 0.1 * sp, hb.$3 + offB + dy, 0.5 * sp, down));
          }
        }
      }
    }
  }

  void _drawHairpins(List<_MeasurePlan> plans) {
    if (!style.showDynamics) return;
    final marks = <(NItem, HairpinMark)>[];
    for (final p in plans) {
      final items = [...p.nm.voices[Voice.up]!, ...p.nm.voices[Voice.down]!]
        ..sort((a, b) => a.start.compareTo(b.start));
      for (final it in items) {
        final h = it.isFirstFragment ? it.event?.hairpin : null;
        if (h != null && _drawn[it] != null) marks.add((it, h));
      }
    }
    (NItem, HairpinMark)? open;
    for (final m in marks) {
      if (open != null) {
        _hairpin(open.$1, m.$1, open.$2 == HairpinMark.crescendo);
        open = null;
      }
      if (m.$2 != HairpinMark.end) open = m;
    }
  }

  void _hairpin(NItem from, NItem to, bool crescendo) {
    final a = _drawn[from]!;
    final b = _drawn[to]!;
    final t = EngravingDefaults.hairpinThickness * sp;
    final open = 0.6 * sp;
    void segment(int system, double x1, double x2, double o1, double o2) {
      final lane = _lanes[system];
      if (!lane.hasDynamics) return;
      final cy = lane.dynamicsTop + 0.9 * sp + _systemOffsets[system];
      _all.add(LineCommand(Offset(x1, cy - o1), Offset(x2, cy - o2), t));
      _all.add(LineCommand(Offset(x1, cy + o1), Offset(x2, cy + o2), t));
    }

    final hasDyn = from.event?.dynamic != null;
    final x1 = a.colX + (hasDyn ? 2.2 : 0.2) * sp;
    final x2 = b.colX + (to.event?.dynamic != null ? -0.8 : 1.0) * sp;
    if (a.system == b.system) {
      segment(a.system, x1, x2, crescendo ? 0 : open, crescendo ? open : 0);
    } else {
      final end = _systemStaffRight[a.system] - 0.3 * sp;
      segment(a.system, x1, end, crescendo ? 0 : open, open / 2);
      final start = _systemStaffLeft[b.system] + _headerWidth();
      segment(b.system, start, x2, open / 2, crescendo ? open : 0);
    }
  }

  // ---------------------------------------------------------------------------------------
  // Header: title, tempo, swing, legend.

  double _drawHeader(double y, double x0, double width) {
    _cmds = [];
    final cx = x0 + width / 2;
    var cy = y;
    if (style.showHeader) {
      if (score.title != null) {
        final st = _ts(2.6, weight: FontWeight.bold);
        cy += _textAt(score.title!, cx, cy, st, align: TextAlign.center).height;
      }
      if (score.subtitle != null) {
        final st = _ts(1.7);
        cy += _textAt(score.subtitle!, cx, cy, st, align: TextAlign.center).height;
      }
      if (score.composer != null) {
        final st = _ts(1.35, fontStyle: FontStyle.italic);
        cy += _textAt(score.composer!, x0 + width, cy, st, align: TextAlign.right).height;
      }
      if (cy > y) cy += 0.8 * sp;
    }
    if (style.showTempo && (score.tempo != null || score.swing != SwingFeel.none)) {
      final st = _ts(1.45, weight: FontWeight.bold);
      final lineH = 3.2 * sp;
      final baseline = cy + lineH * 0.75;
      var x = x0;
      if (score.tempo != null) x = _tempoMark(score.tempo!, x, baseline, st);
      if (score.swing != SwingFeel.none) {
        _swingFigure(score.swing, x + (score.tempo != null ? 1.5 * sp : 0), baseline, st);
      }
      cy += lineH;
    }
    if (style.showLegend) cy = _drawLegend(cy + 0.5 * sp, x0, width);
    _all.addAll(_cmds);
    return cy + (cy > y ? 1.5 * sp : 0);
  }

  /// Draws "Text ♩ = 120" with its baseline at [baseline]; returns the end x.
  double _tempoMark(Tempo tempo, double x, double baseline, TextStyle st) {
    var cx = x;
    if (tempo.text != null) {
      _textAt(tempo.text!, cx, baseline, st, baselineAt: true);
      cx += text.size(tempo.text!, st).width + (tempo.showMetronome ? 0.8 * sp : 0);
    }
    if (tempo.showMetronome) {
      final (base, dots) = representable(tempo.beatUnit) ?? (Dur.quarter, 0);
      final glyph = base >= Fraction.one
          ? Glyphs.metNoteWhole
          : base >= Dur.half
          ? Glyphs.metNoteHalfUp
          : base >= Dur.quarter
          ? Glyphs.metNoteQuarterUp
          : base >= Dur.eighth
          ? Glyphs.metNote8thUp
          : Glyphs.metNote16thUp;
      const scale = 0.7;
      _glyph(glyph, cx, baseline, scale: scale);
      cx += glyph.right * scale * sp;
      for (var i = 0; i < dots; i++) {
        _glyph(Glyphs.metAugmentationDot, cx + 0.2 * sp, baseline, scale: scale);
        cx += 0.6 * sp;
      }
      final bpm = tempo.bpm == tempo.bpm.roundToDouble() ? tempo.bpm.toInt().toString() : tempo.bpm.toStringAsFixed(1);
      final s = ' = $bpm';
      _textAt(s, cx, baseline, st.copyWith(fontWeight: FontWeight.normal), baselineAt: true);
      cx += text.size(s, st).width;
    }
    return cx;
  }

  /// "♫ = ♩ ♪ (triplet)" swing indication.
  void _swingFigure(SwingFeel swing, double x, double baseline, TextStyle st) {
    const s = 0.6;
    final levels = swing == SwingFeel.sixteenth ? 2 : 1;
    final headW = _normalHeadWidth * s * sp;
    final stemT = EngravingDefaults.stemThickness * sp * s;
    final stemLen = 3.0 * sp * s;
    final hy = baseline - 0.3 * sp;
    var cx = x;
    _textAt('(', cx, baseline, st.copyWith(fontWeight: FontWeight.normal), baselineAt: true);
    cx += text.size('(', st).width + 0.2 * sp;

    void note(double hx, Glyph head) {
      _glyph(head, hx, hy, scale: s);
      final sx = hx + headW - stemT / 2;
      _line(sx, hy - 0.17 * sp * s, sx, hy - stemLen, stemT);
    }

    void beam(double xa, double xb, int lv) {
      final t = EngravingDefaults.beamThickness * sp * s;
      for (var l = 0; l < lv; l++) {
        final by = hy - stemLen + l * _beamLevelGap * sp * s;
        _cmds.add(PolygonCommand([Offset(xa, by), Offset(xb, by), Offset(xb, by + t), Offset(xa, by + t)]));
      }
    }

    final gapX = 1.6 * sp * s + headW;
    note(cx, Glyphs.noteheadBlack);
    note(cx + gapX, Glyphs.noteheadBlack);
    beam(cx + headW - stemT, cx + gapX + headW, levels);
    cx += gapX + headW + 0.5 * sp;
    const eq = ' = ';
    _textAt(eq, cx, baseline, st.copyWith(fontWeight: FontWeight.normal), baselineAt: true);
    cx += text.size(eq, st).width + 0.3 * sp;
    final tripStart = cx;
    note(cx, Glyphs.noteheadBlack);
    if (levels == 2) {
      // Eighth + sixteenth, beamed.
      note(cx + gapX, Glyphs.noteheadBlack);
      beam(cx + headW - stemT, cx + gapX + headW, 1);
      final t = EngravingDefaults.beamThickness * sp * s;
      final by = hy - stemLen + _beamLevelGap * sp * s;
      final xb = cx + gapX + headW;
      _cmds.add(
        PolygonCommand([
          Offset(xb - 0.9 * sp * s, by),
          Offset(xb, by),
          Offset(xb, by + t),
          Offset(xb - 0.9 * sp * s, by + t),
        ]),
      );
    } else {
      note(cx + gapX, Glyphs.noteheadBlack);
      _glyph(Glyphs.flag8thUp, cx + gapX + headW - stemT, hy - stemLen, scale: s);
    }
    final tripEnd = cx + gapX + headW + 0.6 * sp;
    final ty = hy - stemLen - 0.5 * sp;
    _glyph(Glyphs.tuplet3, (tripStart + tripEnd) / 2 - Glyphs.tuplet3.width * 0.5 * sp * 0.5, ty, scale: 0.5);
    cx = tripEnd + 0.2 * sp;
    _textAt(')', cx, baseline, st.copyWith(fontWeight: FontWeight.normal), baselineAt: true);
  }

  double _drawLegend(double y, double x0, double width) {
    final defs = [for (final id in _usedInstruments) score.kit[id]]
      ..sort((a, b) => b.staffPosition.compareTo(a.staffPosition));
    if (defs.isEmpty) return y;
    final nameStyle = _ts(1.0);
    final slot = defs.map((d) => text.size(d.name, nameStyle).width / sp).fold<double>(3.2, math.max) * 0.55 + 0.8;
    final perRow = math.max(1, ((width - _headerWidth() - sp) / (slot * sp)).floor());
    for (var start = 0; start < defs.length; start += perRow) {
      final row = defs.sublist(start, math.min(defs.length, start + perRow));
      if (start > 0) y += sp;
      y = _drawLegendRow(row, y, x0, slot, nameStyle);
    }
    return y;
  }

  /// One legend staff with a notehead and name per instrument; returns its bottom.
  double _drawLegendRow(List<InstrumentDef> defs, double y, double x0, double slot, TextStyle nameStyle) {
    final saved = _cmds;
    final local = <DrawCommand>[];
    _cmds = local;
    final x1 = x0 + _headerWidth() + defs.length * slot * sp + sp;
    _drawStaff(x0, x1);
    _drawClef(x0);
    _drawBarline(x1, BarlineType.single);
    var x = x0 + _headerWidth() + 0.5 * sp;
    final names = <(String, double)>[];
    for (var i = 0; i < defs.length; i++) {
      final d = defs[i];
      final glyph = _headGlyph(d.notehead, Dur.quarter);
      final hx = x + (slot * sp - glyph.width * sp) / 2;
      final hy = _y(d.staffPosition);
      _glyph(glyph, hx, hy);
      _ledgers(d.staffPosition, hx, hx + glyph.width * sp, -1, 1);
      final up = d.voice == Voice.up;
      final stemT = EngravingDefaults.stemThickness * sp;
      if (up) {
        final sx = hx + glyph.width * sp - stemT / 2;
        _line(sx, hy - 0.17 * sp, sx, math.min(hy - 3.0 * sp, _y(0)), stemT);
      } else {
        final sx = hx + stemT / 2;
        _line(sx, hy + 0.17 * sp, sx, math.max(hy + 3.0 * sp, _y(0)), stemT);
      }
      names.add((d.name, hx + glyph.width * sp / 2));
      x += slot * sp;
    }
    final namesY = math.max(_bounds(local).bottom, _staffBottom) + 0.6 * sp;
    for (var i = 0; i < names.length; i++) {
      final row = i.isEven ? 0 : 1;
      _textAt(names[i].$1, names[i].$2, namesY + row * 1.4 * sp, nameStyle, align: TextAlign.center);
    }
    final b = _bounds(local);
    final offset = y - b.top;
    _cmds = saved;
    for (final c in local) {
      _cmds.add(c.translate(Offset(0, offset)));
    }
    return y + b.height;
  }
}
