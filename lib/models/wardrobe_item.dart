enum WardrobeCategory {
  upper('upper', 'Parte superior'),
  lower('lower', 'Parte inferior'),
  footwear('footwear', 'Calzado'),
  onePiece('one_piece', 'Prenda de una pieza'),
  outerwear('outerwear', 'Abrigo'),
  accessory('accessory', 'Accesorio');

  const WardrobeCategory(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static WardrobeCategory parse(Object? value) {
    return WardrobeCategory.values.firstWhere(
      (category) => category.apiValue == value,
      orElse: () =>
          throw const FormatException('Categoria de prenda invalida.'),
    );
  }
}

enum ClothingGender {
  masculine('masculine', 'Masculino'),
  feminine('feminine', 'Femenino'),
  unisex('unisex', 'Unisex');

  const ClothingGender(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static ClothingGender parse(Object? value) {
    return ClothingGender.values.firstWhere(
      (gender) => gender.apiValue == value,
      orElse: () =>
          throw const FormatException('Clasificacion de genero invalida.'),
    );
  }
}

class WardrobeItem {
  const WardrobeItem({
    required this.id,
    required this.wardrobeId,
    required this.name,
    required this.category,
    required this.clothingGender,
    required this.sizeLabel,
    required this.imageObjectKey,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    this.sizeSystem,
  });

  final String id;
  final String wardrobeId;
  final String name;
  final WardrobeCategory category;
  final ClothingGender clothingGender;
  final String sizeLabel;
  final String? sizeSystem;
  final String imageObjectKey;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  factory WardrobeItem.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('La respuesta no incluye $key valido.');
      }
      return value;
    }

    DateTime date(String key) {
      final value = DateTime.tryParse(requiredString(key));
      if (value == null) {
        throw FormatException('La fecha $key no es valida.');
      }
      return value;
    }

    final sizeSystem = json['sizeSystem'];
    if (sizeSystem != null && sizeSystem is! String) {
      throw const FormatException('El sistema de talla no es valido.');
    }
    final version = json['version'];
    if (version is! int || version < 1) {
      throw const FormatException('La version de prenda no es valida.');
    }

    return WardrobeItem(
      id: requiredString('id'),
      wardrobeId: requiredString('wardrobeId'),
      name: requiredString('name'),
      category: WardrobeCategory.parse(json['category']),
      clothingGender: ClothingGender.parse(json['clothingGender']),
      sizeLabel: requiredString('sizeLabel'),
      sizeSystem: sizeSystem as String?,
      imageObjectKey: requiredString('imageObjectKey'),
      createdAt: date('createdAt'),
      updatedAt: date('updatedAt'),
      version: version,
    );
  }
}

class WardrobePage {
  const WardrobePage({required this.items, required this.nextCursor});

  final List<WardrobeItem> items;
  final String? nextCursor;

  factory WardrobePage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final cursor = json['nextCursor'];
    if (rawItems is! List ||
        (cursor != null && (cursor is! String || cursor.isEmpty))) {
      throw const FormatException('La pagina de prendas no es valida.');
    }
    return WardrobePage(
      items: rawItems.map((item) {
        if (item is! Map) {
          throw const FormatException('Una prenda no tiene un formato valido.');
        }
        return WardrobeItem.fromJson(Map<String, dynamic>.from(item));
      }).toList(growable: false),
      nextCursor: cursor as String?,
    );
  }
}

class WardrobeImageUrls {
  const WardrobeImageUrls({
    required this.imageUrl,
    required this.thumbnailUrl,
    required this.expiresIn,
  });

  final String imageUrl;
  final String thumbnailUrl;
  final int expiresIn;

  factory WardrobeImageUrls.fromJson(Map<String, dynamic> json) {
    final imageUrl = json['imageUrl'];
    final thumbnailUrl = json['thumbnailUrl'];
    final expiresIn = json['expiresIn'];
    if (imageUrl is! String ||
        thumbnailUrl is! String ||
        expiresIn is! int ||
        expiresIn < 1 ||
        !_isHttpsUrl(imageUrl) ||
        !_isHttpsUrl(thumbnailUrl)) {
      throw const FormatException('Las URLs de imagen no son validas.');
    }
    return WardrobeImageUrls(
      imageUrl: imageUrl,
      thumbnailUrl: thumbnailUrl,
      expiresIn: expiresIn,
    );
  }
}

bool _isHttpsUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
}
