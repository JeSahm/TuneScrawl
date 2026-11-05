import 'tune.dart';

/// Story 8: the free plan. A demo: the numbers here are placeholders, and
/// there is no way to pay. Only starting a new idea is ever limited; opening,
/// playing, editing, exporting, adding to an idea and recovering a draft are
/// always free.
class Plan {
  static const int freeIdeasPerMonth = 20;
  static const String plusName = 'TuneScrawl Plus';
  static const String plusPrice = r'$3 a month';

  /// New ideas started in [now]'s calendar month.
  static int usedThisMonth(List<Tune> tunes, DateTime now) =>
      tunes.where((t) => t.createdAt.year == now.year && t.createdAt.month == now.month).length;

  static bool canStartNew(List<Tune> tunes, DateTime now) => usedThisMonth(tunes, now) < freeIdeasPerMonth;

  /// e.g. "December 1", when the count starts again.
  static String resetsOn(DateTime now) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return '${months[now.month % 12]} 1';
  }
}
