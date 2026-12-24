import 'package:drumex/app_settings.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/pattern.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bar layout follows the exercise until overridden', () {
    final s = AppSettings();
    const hint = BarLayout(even: true, perLine: 4);
    expect(s.barLayout(hint).perLine, 4);
    expect(s.barLayout(null).even, isFalse);
    expect(s.overridesBarLayout, isFalse);

    s.evenBars = false;
    s.barsPerLine = 2;
    expect(s.barLayout(hint).even, isFalse);
    expect(s.barLayout(hint).perLine, 2);
    expect(s.overridesBarLayout, isTrue);

    s.followExerciseLayout();
    expect(s.barLayout(hint).even, isTrue);
    expect(s.barLayout(hint).perLine, 4);
  });

  test('the drum staff follows the exercise until picked', () {
    final s = AppSettings();
    const two = BarLayout(staff: DrumStaff.twoLines);
    expect(s.drumStaffFor(null), DrumStaff.fiveLines);
    expect(s.drumStaffFor(two), DrumStaff.twoLines);
    s.drumStaff = DrumStaff.fiveLines;
    expect(s.drumStaffFor(two), DrumStaff.fiveLines);
    expect(s.overridesBarLayout, isTrue);
    s.followExerciseLayout();
    expect(s.drumStaffFor(two), DrumStaff.twoLines);
  });

  test('straight beams turn off sloped beams', () {
    final s = AppSettings();
    expect(s.notationStyle(Brightness.light).slopedBeams, isTrue);
    s.straightBeams = true;
    expect(s.notationStyle(Brightness.light).slopedBeams, isFalse);
  });
}
