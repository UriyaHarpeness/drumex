import 'dart:convert';

import 'library/user_library.dart';
import 'practice_log.dart';

/// What restoring a backup did.
class Restored {
  final MergedLibrary library;

  /// Exercises that got practice history.
  final int practiced;

  const Restored(this.library, this.practiced);

  bool get nothing => practiced == 0 && library.added == 0;
}

/// Everything kept only in the app, as one file: what was written in it, and the practice history.
abstract final class Backup {
  static const _format = 'drumex-backup';

  /// Raise when older versions of the app would misread the file.
  static const _version = 1;

  static String fileName(DateTime day) => 'drumex-backup-${SavedLesson.dayOf(day)}.json';

  static String write(UserLibrary user, PracticeLog log) =>
      jsonEncode({'format': _format, 'version': _version, 'library': user.toJson(), 'practice': log.toJson()});

  /// Adds what is in the backup [text] to [user] and [log]. Nothing already there is lost or changed, and
  /// restoring the same file again adds nothing.
  ///
  /// Throws a [FormatException] with a message to show, before anything is added, when [text] can't be used.
  static Restored restore(String text, UserLibrary user, PracticeLog log) {
    final (library, practice) = _read(text);
    return Restored(user.addAll(library), log.addAll(practice));
  }

  static (UserLibrary, PracticeLog) _read(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const FormatException('This is not a DrumEx backup.');
    }
    if (json is! Map<String, Object?> || json['format'] != _format) {
      throw const FormatException('This is not a DrumEx backup.');
    }
    if (json['version'] case final num version when version > _version) {
      throw const FormatException('This backup was made by a newer version of DrumEx. Update the app to restore it.');
    }
    try {
      return (
        UserLibrary.fromJson(json['library']! as Map<String, Object?>),
        PracticeLog.fromJson(json['practice']! as Map<String, Object?>),
      );
    } catch (_) {
      // Whatever is missing or of the wrong type.
      throw const FormatException('This backup is damaged.');
    }
  }
}
