import 'package:drumex/app_settings.dart';
import 'package:drumex/library/library.dart';
import 'package:flutter/material.dart';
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

  test('straight beams turn off sloped beams', () {
    final s = AppSettings();
    expect(s.notationStyle(Brightness.light).slopedBeams, isTrue);
    s.straightBeams = true;
    expect(s.notationStyle(Brightness.light).slopedBeams, isFalse);
  });
}
