import 'package:flauncher/models/watch_next_program.dart';

/// Minutes of runtime at or above which a title counts as a film rather than an episode.
const int kFilmMinutes = 70;

/// Reorders the Continue row for the time of day. Films come first in the evening and short
/// episodes first in the morning. Recently used apps (no runtime) are never pushed back, and
/// the order inside each group stays newest-first. [programs] must already be newest-first.
List<WatchNextProgram> rankForTimeOfDay(List<WatchNextProgram> programs, DateTime now) {
  final h = now.hour;
  final bool evening = h >= 18 || h < 3;
  final bool morning = h >= 5 && h < 12;
  if (!evening && !morning) return programs;

  bool preferred(WatchNextProgram p) {
    if (p.duration <= 0) return true; // recent apps and entries without a runtime
    final minutes = p.duration / 60000.0;
    return evening ? minutes >= kFilmMinutes : minutes < kFilmMinutes;
  }

  return [
    ...programs.where(preferred),
    ...programs.where((p) => !preferred(p)),
  ];
}
