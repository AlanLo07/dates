import 'package:intl/intl.dart';

import 'fecha.dart';
import 'recuerdos.dart';

enum AnniversaryEntryKind { memory, event }

class AnniversaryTimelineEntry {
  final DateTime date;
  final String title;
  final String description;
  final AnniversaryEntryKind kind;
  final List<String> imageUrls;

  const AnniversaryTimelineEntry({
    required this.date,
    required this.title,
    required this.description,
    required this.kind,
    this.imageUrls = const [],
  });

  static List<AnniversaryTimelineEntry> fromCalendar({
    required List<Recuerdo> recuerdos,
    required List<EventoImportante> eventos,
  }) {
    final format = DateFormat('dd-MM-yyyy');
    final entries = [
      for (final recuerdo in recuerdos)
        AnniversaryTimelineEntry(
          date: format.parseStrict(recuerdo.date),
          title: recuerdo.title,
          description: recuerdo.description,
          kind: AnniversaryEntryKind.memory,
          imageUrls: recuerdo.imageUrls,
        ),
      for (final evento in eventos)
        AnniversaryTimelineEntry(
          date: format.parseStrict(evento.date),
          title: evento.title,
          description: evento.description,
          kind: AnniversaryEntryKind.event,
        ),
    ];
    final indexed = entries.asMap().entries.toList()
      ..sort((a, b) {
        final byDate = a.value.date.compareTo(b.value.date);
        return byDate == 0 ? a.key.compareTo(b.key) : byDate;
      });
    return indexed.map((entry) => entry.value).toList(growable: false);
  }
}
