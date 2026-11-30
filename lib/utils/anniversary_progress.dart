final relationshipStartDate = DateTime(2023, 12, 18);

class AnniversaryProgress {
  final DateTime start;
  final DateTime today;

  AnniversaryProgress({required DateTime startDate, required DateTime now})
    : start = DateTime.utc(startDate.year, startDate.month, startDate.day),
      today = DateTime.utc(now.year, now.month, now.day);

  // Mantiene el dia original; el 31 se celebra el ultimo dia de meses cortos.
  DateTime _milestone(int months) {
    final first = DateTime.utc(start.year, start.month + months);
    final lastDay = DateTime.utc(first.year, first.month + 1, 0).day;
    return DateTime.utc(
      first.year,
      first.month,
      start.day > lastDay ? lastDay : start.day,
    );
  }

  int get daysTogether => today.isBefore(start) ? 0 : today.difference(start).inDays;

  int get completedMonths {
    if (today.isBefore(start)) return 0;
    final months = (today.year - start.year) * 12 + today.month - start.month;
    return today.isBefore(_milestone(months)) ? months - 1 : months;
  }

  int get years => completedMonths ~/ 12;
  int get months => completedMonths % 12;
  bool get isMonthlyAnniversary =>
      completedMonths > 0 && today == _milestone(completedMonths);
  bool get isAnnualAnniversary => isMonthlyAnniversary && months == 0;

  DateTime get nextMilestone =>
      today.isBefore(start) ? start : _milestone(completedMonths + 1);

  int get daysToNextMilestone => nextMilestone.difference(today).inDays;

  String get label {
    if (today.isBefore(start)) return 'Nuestra historia está por comenzar';
    if (completedMonths == 0) {
      return '$daysTogether ${daysTogether == 1 ? 'día' : 'días'} juntos';
    }
    final parts = <String>[
      if (years > 0) '$years ${years == 1 ? 'año' : 'años'}',
      if (months > 0) '$months ${months == 1 ? 'mes' : 'meses'}',
    ];
    return '${parts.join(' y ')} juntos';
  }
}
