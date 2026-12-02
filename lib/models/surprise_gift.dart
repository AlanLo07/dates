enum SurpriseGiftType { fisico, digital, aplicacion }

final _giftIdPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

bool isGiftIdValid(String id) => _giftIdPattern.hasMatch(id);

DateTime parseGiftDate(String value) {
  if (!RegExp(r'^\d{2}-\d{2}-\d{4}$').hasMatch(value)) {
    throw const FormatException('La fecha debe usar dd-mm-yyyy.');
  }
  final parts = value.split('-').map(int.parse).toList();
  final date = DateTime.utc(parts[2], parts[1], parts[0]);
  if (parts[2] < 1 ||
      date.day != parts[0] || date.month != parts[1] || date.year != parts[2]) {
    throw const FormatException('Fecha de regalo invalida.');
  }
  return date;
}

String formatGiftDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.year.toString().padLeft(4, '0')}';

// Ciudad de Mexico usa UTC-6 sin horario de verano desde 2022.
DateTime giftMexicoToday(DateTime now) {
  final mexico = now.toUtc().subtract(const Duration(hours: 6));
  return DateTime.utc(mexico.year, mexico.month, mexico.day);
}

String? validateGiftLink(String value, {bool song = false}) {
  if (value.isEmpty) return null;
  if (value.runes.length > 2048 || RegExp(r'\s').hasMatch(value)) {
    return 'El enlace no debe tener espacios ni superar 2048 caracteres.';
  }
  if (song && RegExp(r'^spotify:track:[A-Za-z0-9]+$').hasMatch(value)) {
    return null;
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return song
        ? 'Usa HTTPS o spotify:track:ID, sin credenciales.'
        : 'Usa una URL HTTPS sin credenciales.';
  }
  return null;
}

String _text(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('Campo $key invalido.');
  return value;
}

bool _flag(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('Campo $key invalido.');
  return value;
}

Map<String, dynamic> giftJsonObject(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Se esperaba un objeto de regalo.');
  }
  return value;
}

class GiftSong {
  final String title;
  final String artista;
  final String link;

  const GiftSong({required this.title, this.artista = '', required this.link});

  factory GiftSong.fromJson(Map<String, dynamic> json) => GiftSong(
    title: _text(json, 'title'),
    artista: _text(json, 'artista'),
    link: _text(json, 'link'),
  );

  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'artista': artista.trim(),
    'link': link.trim(),
  };
}

class SurpriseGiftContent {
  final String description;
  final String imageUrl;
  final GiftSong? song;
  final String giftUrl;
  final String instructions;

  const SurpriseGiftContent({
    required this.description,
    required this.imageUrl,
    required this.song,
    required this.giftUrl,
    required this.instructions,
  });

  factory SurpriseGiftContent.fromJson(Map<String, dynamic> json) {
    if (!json.containsKey('song')) {
      throw const FormatException('Contenido de regalo incompleto.');
    }
    return SurpriseGiftContent(
      description: _text(json, 'description'),
      imageUrl: _text(json, 'imageUrl'),
      song: json['song'] == null
          ? null
          : GiftSong.fromJson(giftJsonObject(json['song'])),
      giftUrl: _text(json, 'giftUrl'),
      instructions: _text(json, 'instructions'),
    );
  }
}

class SurpriseGift {
  final String id;
  final String title;
  final String date;
  final SurpriseGiftType giftType;
  final String hint;
  final String icon;
  final bool bloqueado;
  final bool canOpen;
  final bool abierta;
  final int version;
  final String? openedAt;
  final SurpriseGiftContent? content;

  const SurpriseGift._({
    required this.id,
    required this.title,
    required this.date,
    required this.giftType,
    required this.hint,
    required this.icon,
    required this.bloqueado,
    required this.canOpen,
    required this.abierta,
    required this.version,
    required this.openedAt,
    required this.content,
  });

  factory SurpriseGift.fromJson(Map<String, dynamic> json) {
    final locked = _flag(json, 'bloqueado');
    final opened = _flag(json, 'abierta');
    final canOpen = _flag(json, 'canOpen');
    final openedAt = json['openedAt'];
    final version = json['version'];
    final date = _text(json, 'date');
    parseGiftDate(date);
    if (version is! int || version < 1 ||
        _text(json, 'timeZone') != 'America/Mexico_City' ||
        !json.containsKey('openedAt') ||
        (locked && (opened || openedAt != null)) ||
        (!locked && (!opened || !canOpen || openedAt is! String))) {
      throw const FormatException('Estado de regalo invalido.');
    }
    if (openedAt is String && DateTime.tryParse(openedAt) == null) {
      throw const FormatException('Fecha de apertura invalida.');
    }
    final type = _text(json, 'giftType');
    if (!SurpriseGiftType.values.any((value) => value.name == type)) {
      throw const FormatException('Tipo de regalo invalido.');
    }
    final id = _text(json, 'id');
    if (!isGiftIdValid(id)) {
      throw const FormatException('ID de regalo invalido.');
    }
    // El contenido de una respuesta bloqueada nunca entra al estado local.
    return SurpriseGift._(
      id: id,
      title: _text(json, 'title'),
      date: date,
      giftType: SurpriseGiftType.values.byName(type),
      hint: _text(json, 'hint'),
      icon: _text(json, 'icon'),
      bloqueado: locked,
      canOpen: canOpen,
      abierta: opened,
      version: version,
      openedAt: openedAt is String ? openedAt : null,
      content: locked ? null : SurpriseGiftContent.fromJson(json),
    );
  }
}

/// Los null omiten campos; replaceSong distingue omitir de eliminar la cancion.
class SurpriseGiftInput {
  final String? title;
  final String? date;
  final SurpriseGiftType? giftType;
  final String? hint;
  final String? icon;
  final String? description;
  final String? imageUrl;
  final GiftSong? song;
  final bool replaceSong;
  final String? giftUrl;
  final String? instructions;

  const SurpriseGiftInput({
    this.title,
    this.date,
    this.giftType,
    this.hint,
    this.icon,
    this.description,
    this.imageUrl,
    this.song,
    this.replaceSong = false,
    this.giftUrl,
    this.instructions,
  });

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title!.trim(),
    if (date != null) 'date': date!.trim(),
    if (giftType != null) 'giftType': giftType!.name,
    if (hint != null) 'hint': hint!.trim(),
    if (icon != null) 'icon': icon!.trim(),
    if (description != null) 'description': description!.trim(),
    if (imageUrl != null) 'imageUrl': imageUrl!.trim(),
    if (replaceSong || song != null) 'song': song?.toJson(),
    if (giftUrl != null) 'giftUrl': giftUrl!.trim(),
    if (instructions != null) 'instructions': instructions!.trim(),
  };
}
