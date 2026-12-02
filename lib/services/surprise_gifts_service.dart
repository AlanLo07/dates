import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/surprise_gift.dart';
import 'api_config.dart';
import 'auth_service.dart';
import 'authenticated_http_client.dart' as http;

class SurpriseGiftsApiException implements Exception {
  final String message;
  final int statusCode;

  const SurpriseGiftsApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}

String surpriseGiftErrorMessage(Object error) {
  if (error is SurpriseGiftsApiException) {
    return '${error.message} (HTTP ${error.statusCode})';
  }
  if (error is AuthException) return error.message;
  if (error is FormatException) {
    return 'La respuesta del servidor no coincide con el contrato de regalos.';
  }
  return 'No se pudo completar la solicitud. Revisa tu conexión e inténtalo de nuevo.';
}

class SurpriseGiftsService {
  final http.Client _client;

  SurpriseGiftsService({http.Client? client}) : _client = client ?? http.Client();

  static const _headers = {
    'Content-Type': 'application/json; charset=UTF-8',
  };

  Uri _uri([String path = '']) => Uri.parse(
    '${ApiConfig.baseUrl.replaceFirst(RegExp(r'/+$'), '')}'
    '${ApiConfig.surpriseGiftsPath}$path',
  );

  String _itemPath(String id) {
    if (!isGiftIdValid(id)) {
      throw const FormatException('ID de regalo invalido.');
    }
    return '/${Uri.encodeComponent(id)}';
  }

  Future<Object?> _request(
    Future<http.Response> Function() send,
    int success,
  ) async {
    try {
      final response = await send().timeout(const Duration(seconds: 15));
      Object? payload;
      try {
        payload = jsonDecode(response.body);
      } on FormatException {
        if (response.statusCode == success) rethrow;
        throw SurpriseGiftsApiException(
          'Error HTTP ${response.statusCode}.',
          response.statusCode,
        );
      }
      if (response.statusCode != success) {
        final message = payload is Map<String, dynamic>
            ? payload['error'] ?? payload['message']
            : null;
        throw SurpriseGiftsApiException(
          message is String ? message : 'Error HTTP ${response.statusCode}.',
          response.statusCode,
        );
      }
      return payload;
    } catch (error) {
      debugPrint(
        '[SurpriseGiftsService] Solicitud fallida: ${error.runtimeType}'
        '${error is SurpriseGiftsApiException ? ' HTTP ${error.statusCode}' : ''}',
      );
      rethrow;
    }
  }

  Future<List<SurpriseGift>> list() async {
    final payload = await _request(() => _client.get(_uri(), headers: _headers), 200);
    if (payload is! List) {
      throw const FormatException('Se esperaba un listado de regalos.');
    }
    return payload
        .map((item) => SurpriseGift.fromJson(giftJsonObject(item)))
        .toList(growable: false);
  }

  Future<SurpriseGift> get(String id) async => SurpriseGift.fromJson(
    giftJsonObject(
      await _request(
        () => _client.get(_uri(_itemPath(id)), headers: _headers),
        200,
      ),
    ),
  );

  Future<SurpriseGift> create(SurpriseGiftInput input) async =>
      SurpriseGift.fromJson(
        giftJsonObject(
          await _request(
            () => _client.post(
              _uri(),
              headers: _headers,
              body: jsonEncode(input.toJson()),
            ),
            201,
          ),
        ),
      );

  Future<SurpriseGift> update(
    String id,
    SurpriseGiftInput changes, {
    required int version,
  }) async {
    final fields = changes.toJson();
    if (fields.isEmpty || version < 1) {
      throw const FormatException('Indica cambios y una version valida.');
    }
    return SurpriseGift.fromJson(
      giftJsonObject(
        await _request(
          () => _client.put(
            _uri(_itemPath(id)),
            headers: _headers,
            body: jsonEncode({...fields, 'version': version}),
          ),
          200,
        ),
      ),
    );
  }

  Future<SurpriseGift> open(String id) async => SurpriseGift.fromJson(
    giftJsonObject(
      await _request(
        () => _client.patch(
          _uri('${_itemPath(id)}/abrir'),
          headers: _headers,
          body: '{}',
        ),
        200,
      ),
    ),
  );

  Future<void> remove(String id) async {
    final result = giftJsonObject(
      await _request(
        () => _client.delete(_uri(_itemPath(id)), headers: _headers),
        200,
      ),
    );
    if (result['id'] != id || result['message'] is! String) {
      throw const FormatException('Respuesta de eliminacion invalida.');
    }
  }
}
