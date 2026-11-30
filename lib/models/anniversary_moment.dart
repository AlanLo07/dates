import 'package:intl/intl.dart';

import 'recuerdos.dart';

class AnniversaryMoment {
  final DateTime date;
  final String title;
  final String description;
  final String imageUrl;
  final String emoji;

  const AnniversaryMoment({
    required this.date,
    required this.title,
    required this.description,
    required this.imageUrl,
    required this.emoji,
  });

  static List<AnniversaryMoment> fromRecuerdos(List<Recuerdo> recuerdos) {
    final moments = <AnniversaryMoment>[];
    for (final recuerdo in recuerdos) {
      final date = DateFormat('dd-MM-yyyy').parseStrict(recuerdo.date);
      final photos = recuerdo.imageUrls;
      for (final photo in photos.isEmpty ? [''] : photos) {
        moments.add(
          AnniversaryMoment(
            date: date,
            title: recuerdo.title,
            description: recuerdo.description,
            imageUrl: photo,
            emoji: '\u2764\uFE0F',
          ),
        );
      }
    }
    // List.sort no garantiza el orden de las fotos de un mismo dia.
    final indexed = moments.asMap().entries.toList()
      ..sort((a, b) {
        final byDate = a.value.date.compareTo(b.value.date);
        return byDate == 0 ? a.key.compareTo(b.key) : byDate;
      });
    return indexed.map((entry) => entry.value).toList(growable: false);
  }
}
