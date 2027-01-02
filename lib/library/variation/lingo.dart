part of '../variation.dart';

/// A name of one's own for changes that come up often, like "var 2".
class Term {
  final String name;

  /// The changes it stands for, optionally with [Lingo.blank] where the instrument goes.
  final String source;

  /// Where it is defined; [line] is that of the first change.
  final String file;
  final int line;

  const Term({required this.name, required this.source, this.file = '', this.line = 1});

  /// Whether this name is used with an instrument (`name on rd`), rather than on its own.
  bool get takesInstrument => source.contains(Lingo.blank);

  /// The changes it stands for, on [instrument] when it takes one.
  String on([String? instrument]) =>
      instrument == null ? source.trimRight() : source.trimRight().replaceAll(Lingo.blank, instrument);

  /// How it is written as a change, with [instrument] when it takes one.
  String usage([String instrument = 'sn']) => takesInstrument ? '$name on $instrument' : name;
}

/// The [Term] a line starts with, and where in the line its name is.
typedef TermUse = ({Term term, int start, int end});

/// The names defined in the `lingo:` of library files. They are used as a change of their own,
/// `var 2 on rd`, and replaced by what they stand for before anything is read, so the language itself
/// doesn't know them. No name starts with a word that starts a change, so the two can't be confused.
class Lingo {
  static const blank = '<inst>';

  /// By name, in lower case with single spaces.
  final Map<String, Term> _terms = {};

  Iterable<Term> get terms => _terms.values;

  bool get isEmpty => _terms.isEmpty;

  static final _word = RegExp(r'\S+');

  static String _key(String name) => [for (final m in _word.allMatches(name.toLowerCase())) m[0]!].join(' ');

  /// Why [term] can't be added, if it can't.
  String? problemWith(Term term) {
    final Term(:name, :source) = term;
    final key = _key(name);
    if (key.isEmpty) return 'a name is missing';
    if (key.contains(RegExp('[#,]'))) return 'the name "$name" can\'t have "#" or "," in it';
    final first = key.split(' ').first;
    if (variationVerbs.contains(first)) return 'the name "$name" can\'t start with "$first", which is a change itself';
    if (_terms[key] case final other?) return '"$name" is already defined in ${other.file}, line ${other.line}';
    return null;
  }

  /// Adds [term] with the names in it written out, so it never depends on another one. Only names that
  /// are already here can be in it, which leaves no way for two to use each other.
  void add(Term term) => _terms[_key(term.name)] = Term(
    name: term.name,
    source: _writtenOut(term.source, inTerm: true),
    file: term.file,
    line: term.line,
  );

  /// The longest name [line] starts with, whatever follows it.
  TermUse? useIn(String line) {
    if (isEmpty) return null;
    final words = _word.allMatches(line.split('#').first).toList();
    for (var n = words.length; n > 0; n--) {
      final term = _terms[_key([for (final w in words.take(n)) w[0]!].join(' '))];
      if (term != null) return (term: term, start: words.first.start, end: words[n - 1].end);
    }
    return null;
  }

  static final _on = RegExp(r'^\s+on\s+(.+?)\s*$', caseSensitive: false);

  static String _after(String line, TermUse use) => line.split('#').first.substring(use.end);

  /// The instrument [use] is on, as written in [line]; null when it isn't a known one. Only [inTerm],
  /// in what another name stands for, can it be the [blank].
  static String? _instrument(String line, TermUse use, {bool inTerm = false}) {
    final written = _on.firstMatch(_after(line, use))?[1];
    if (written == null) return null;
    return inTerm && written == blank || instrumentFor(_key(written)) != null ? written : null;
  }

  /// Every use in [text], as written and with what it stands for.
  List<({String use, Term term, String? instrument})> usesIn(String text) => [
    for (final line in text.split('\n'))
      if (useIn(line) case final use?)
        if (use.term.takesInstrument)
          if (_instrument(line, use) case final instrument?)
            (use: line.split('#').first.trim(), term: use.term, instrument: instrument)
          else
            ...const []
        else if (_after(line, use).trim().isEmpty)
          (use: line.split('#').first.trim(), term: use.term, instrument: null),
  ];

  /// [text] in the language itself.
  String writtenOut(String text) => _writtenOut(text);

  String _writtenOut(String text, {bool inTerm = false}) => [
    for (final line in text.split('\n'))
      switch (useIn(line)) {
        final use? when !use.term.takesInstrument => _after(line, use).trim().isEmpty ? use.term.on() : line,
        final use? => switch (_instrument(line, use, inTerm: inTerm)) {
          final instrument? => use.term.on(instrument),
          null => line,
        },
        null => line,
      },
  ].join('\n');

  /// The name [text] seems to misspell, when it isn't a change.
  ({String name, String typed})? _misspelledIn(String text) {
    if (variationVerbs.contains(text.toLowerCase().split(RegExp(r'\s')).first)) return null;
    final on = text.toLowerCase().lastIndexOf(' on ');
    final typed = (on < 0 ? text : text.substring(0, on)).trim();
    final name = suggest(typed, [for (final t in terms) t.name]);
    return name == null ? null : (name: name, typed: typed);
  }

  /// The change [use] makes in line number [number].
  static _Op _parse(TermUse use, String line, int number) {
    final (:term, :start, :end) = use;
    String? instrument;
    if (term.takesInstrument) {
      instrument = _instrument(line, use);
      if (instrument == null) {
        final code = line.split('#').first.trimRight();
        throw SourceError(
          '"${term.name}" needs an instrument after it, like "${term.name} on sn", and nothing else',
          line: number,
          column: start + 1,
          length: code.length - start,
        );
      }
    } else if (_after(line, use).trim().isNotEmpty) {
      final code = line.split('#').first.trimRight();
      throw SourceError(
        '"${term.name}" takes nothing after it',
        line: number,
        column: start + 1,
        length: code.length - start,
      );
    }
    String inTerm(String message) => 'in "${term.name}": $message';
    final List<_Op> ops;
    try {
      ops = Variation.parse(term.on(instrument))._ops;
    } on SourceError catch (e) {
      throw SourceError(inTerm(e.message), line: number, column: start + 1, length: end - start);
    }
    final only = ops.length == 1 ? ops.single : null;
    return _Op(
      number,
      (p, c) {
        try {
          return ops.fold(p, (p, op) => op.run(p, c));
        } on _ApplyError catch (e) {
          throw _ApplyError(inTerm(e.message), (start + 1, end - start));
        }
      },
      selection: only?.selection,
      adds: only?.adds,
      grid: only?.grid,
    );
  }
}
