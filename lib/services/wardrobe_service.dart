import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as raw_http;

import '../models/wardrobe_item.dart';
import 'api_config.dart';
import 'authenticated_http_client.dart' as http;

class WardrobeApiException implements Exception {
  const WardrobeApiException(this.message, this.statusCode);

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

class WardrobeConfigurationException implements Exception {
  const WardrobeConfigurationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WardrobeService {
  WardrobeService({
    http.Client? client,
    raw_http.Client? uploadClient,
    String? baseUrl,
  }) : _client = client ?? http.Client(),
       _uploadClient = uploadClient ?? raw_http.Client(),
       _baseUrl = (baseUrl ?? ApiConfig.wardrobeBaseUrl).trim();

  static const _jsonHeaders = {
    'Content-Type': 'application/json; charset=UTF-8',
  };
  static const maxImageBytes = 5 * 1024 * 1024;
  static const _maxPageSize = 100;

  final http.Client _client;
  final raw_http.Client _uploadClient;
  final String _baseUrl;

  Uri _uri(String path, [Map<String, String>? query]) {
    if (_baseUrl.isEmpty) {
      throw const WardrobeConfigurationException(
        'Configura WARDROBE_API_BASE_URL con la URL de WardrobeApi.',
      );
    }
    final normalized = _baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$normalized/armario$path');
    final isLocalHost = uri?.host == 'localhost' || uri?.host == '127.0.0.1';
    if (uri == null ||
        uri.host.isEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' && !isLocalHost)) {
      throw const WardrobeConfigurationException(
        'WARDROBE_API_BASE_URL debe ser una URL HTTPS valida.',
      );
    }
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _request({
    required Future<http.Response> Function() send,
    required Set<int> successCodes,
  }) async {
    final response = await send().timeout(const Duration(seconds: 20));
    dynamic payload;
    try {
      payload = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
    } on FormatException {
      if (successCodes.contains(response.statusCode)) {
        throw const FormatException('WardrobeApi devolvio JSON invalido.');
      }
      throw WardrobeApiException(
        'No se pudo completar la solicitud (HTTP ${response.statusCode}).',
        response.statusCode,
      );
    }

    if (!successCodes.contains(response.statusCode)) {
      final message = payload is Map ? payload['error'] : null;
      throw WardrobeApiException(
        message is String && message.trim().isNotEmpty
            ? message
            : 'No se pudo completar la solicitud (HTTP ${response.statusCode}).',
        response.statusCode,
      );
    }
    if (payload is! Map) {
      throw const FormatException('WardrobeApi devolvio una respuesta invalida.');
    }
    return Map<String, dynamic>.from(payload);
  }

  Future<WardrobePage> list({
    List<ClothingGender> clothingGenders = const [],
    List<WardrobeCategory> categories = const [],
    int limit = 20,
    String? cursor,
  }) async {
    if (limit < 1 || limit > _maxPageSize) {
      throw const FormatException('El limite de pagina debe estar entre 1 y 100.');
    }
    final query = <String, String>{'limit': '$limit'};
    if (clothingGenders.isNotEmpty) {
      query['clothingGender'] = clothingGenders
          .map((gender) => gender.apiValue)
          .join(',');
    }
    if (categories.isNotEmpty) {
      query['category'] = categories.map((item) => item.apiValue).join(',');
    }
    if (cursor != null) query['cursor'] = cursor;

    final data = await _request(
      send: () => _client.get(_uri('/prendas', query)),
      successCodes: {200},
    );
    return WardrobePage.fromJson(data);
  }

  Future<WardrobeItem> get(String id) async {
    final data = await _request(
      send: () => _client.get(_uri('/prendas/${Uri.encodeComponent(id)}')),
      successCodes: {200},
    );
    return WardrobeItem.fromJson(data);
  }

  Future<WardrobeItem> create({
    required String name,
    required WardrobeCategory category,
    required ClothingGender clothingGender,
    required String sizeLabel,
    String? sizeSystem,
    required String imageUploadId,
    String? idempotencyKey,
  }) async {
    final body = _itemBody(
      name: name,
      category: category,
      clothingGender: clothingGender,
      sizeLabel: sizeLabel,
      sizeSystem: sizeSystem,
      imageUploadId: imageUploadId,
    );
    final data = await _request(
      send: () => _client.post(
        _uri('/prendas'),
        headers: {
          ..._jsonHeaders,
          'Idempotency-Key': idempotencyKey ?? newIdempotencyKey(),
        },
        body: jsonEncode(body),
      ),
      successCodes: {201},
    );
    return WardrobeItem.fromJson(data);
  }

  Future<WardrobeItem> update({
    required String id,
    required int version,
    required String name,
    required WardrobeCategory category,
    required ClothingGender clothingGender,
    required String sizeLabel,
    String? sizeSystem,
    String? imageUploadId,
    String? idempotencyKey,
  }) async {
    if (version < 1) throw const FormatException('Version de prenda invalida.');
    final body = _itemBody(
      name: name,
      category: category,
      clothingGender: clothingGender,
      sizeLabel: sizeLabel,
      sizeSystem: sizeSystem,
      imageUploadId: imageUploadId,
    );
    final data = await _request(
      send: () => _client.patch(
        _uri('/prendas/${Uri.encodeComponent(id)}'),
        headers: {
          ..._jsonHeaders,
          'Idempotency-Key': idempotencyKey ?? newIdempotencyKey(),
          'If-Match': '"$version"',
        },
        body: jsonEncode(body),
      ),
      successCodes: {200},
    );
    return WardrobeItem.fromJson(data);
  }

  Future<void> delete({
    required WardrobeItem item,
    String? idempotencyKey,
  }) async {
    final data = await _request(
      send: () => _client.delete(
        _uri('/prendas/${Uri.encodeComponent(item.id)}'),
        headers: {
          'Idempotency-Key': idempotencyKey ?? newIdempotencyKey(),
          'If-Match': '"${item.version}"',
        },
      ),
      successCodes: {200},
    );
    if (data['id'] != item.id || data['message'] is! String) {
      throw const FormatException('La confirmacion de eliminacion no es valida.');
    }
  }

  Future<WardrobeImageUrls> getImageUrls(String itemId) async {
    final data = await _request(
      send: () => _client.get(
        _uri('/prendas/${Uri.encodeComponent(itemId)}/imagen'),
      ),
      successCodes: {200},
    );
    return WardrobeImageUrls.fromJson(data);
  }

  Future<String> uploadAndConfirmImage({
    required Uint8List bytes,
    required String contentType,
  }) async {
    final detectedType = detectWardrobeImageType(bytes);
    if (bytes.isEmpty ||
        bytes.length > maxImageBytes ||
        detectedType == null ||
        detectedType != contentType) {
      throw const FormatException(
        'La imagen debe ser JPEG, PNG o WebP y no superar 5 MiB.',
      );
    }

    final permission = await _request(
      send: () => _client.post(
        _uri('/imagenes/subidas'),
        headers: {
          ..._jsonHeaders,
          'Idempotency-Key': newIdempotencyKey(),
        },
        body: jsonEncode({
          'contentType': contentType,
          'sizeBytes': bytes.length,
        }),
      ),
      successCodes: {201},
    );
    final uploadId = permission['id'];
    final uploadUrl = permission['uploadUrl'];
    final method = permission['method'];
    final rawHeaders = permission['headers'];
    if (uploadId is! String ||
        uploadId.isEmpty ||
        uploadUrl is! String ||
        Uri.tryParse(uploadUrl)?.scheme != 'https' ||
        method != 'PUT' ||
        rawHeaders is! Map) {
      throw const FormatException('El permiso de subida no es valido.');
    }
    final headers = Map<String, String>.from(
      rawHeaders.map((key, value) => MapEntry(key.toString(), value.toString())),
    );
    if (headers.length != 2 ||
        headers['Content-Type'] != contentType ||
        headers['If-None-Match'] != '*') {
      throw const FormatException(
        'Los headers del permiso de subida no son validos.',
      );
    }

    final uploadResponse = await _uploadClient
        .put(Uri.parse(uploadUrl), headers: headers, body: bytes)
        .timeout(const Duration(seconds: 60));
    if (uploadResponse.statusCode != 200 && uploadResponse.statusCode != 204) {
      throw const WardrobeApiException(
        'No se pudo subir la imagen a S3.',
        502,
      );
    }

    final confirmation = await _request(
      send: () => _client.post(
        _uri('/imagenes/subidas/${Uri.encodeComponent(uploadId)}/confirmar'),
        headers: {
          ..._jsonHeaders,
          'Idempotency-Key': newIdempotencyKey(),
        },
        body: '{}',
      ),
      successCodes: {200},
    );
    if (confirmation['id'] != uploadId ||
        confirmation['status'] != 'CONFIRMED') {
      throw const FormatException('El servidor no confirmo la imagen.');
    }
    return uploadId;
  }

  Map<String, dynamic> _itemBody({
    required String name,
    required WardrobeCategory category,
    required ClothingGender clothingGender,
    required String sizeLabel,
    String? sizeSystem,
    String? imageUploadId,
  }) => {
    'name': name.trim(),
    'category': category.apiValue,
    'clothingGender': clothingGender.apiValue,
    'sizeLabel': sizeLabel.trim(),
    'sizeSystem': sizeSystem == null || sizeSystem.trim().isEmpty
        ? null
        : sizeSystem.trim(),
    if (imageUploadId != null) 'imageUploadId': imageUploadId,
  };

  static String newIdempotencyKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

String? detectWardrobeImageType(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

String wardrobeErrorMessage(Object error) {
  if (error is WardrobeApiException) return error.message;
  if (error is WardrobeConfigurationException) return error.message;
  if (error is FormatException) return error.message;
  return 'No se pudo completar la solicitud. Revisa tu conexión e inténtalo de nuevo.';
}
