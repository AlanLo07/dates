import 'dart:convert';

import 'package:dates/models/surprise_gift.dart';
import 'package:dates/services/authenticated_http_client.dart' as http;
import 'package:dates/services/surprise_gifts_service.dart';
import 'package:flutter_test/flutter_test.dart';

const giftId = '00000000-0000-4000-8000-000000000001';

Map<String, dynamic> giftResponse({
  bool opened = false,
  bool canOpen = false,
  int version = 1,
}) => {
  'id': giftId,
  'title': 'Una sorpresa',
  'date': '25-12-2026',
  'giftType': 'fisico',
  'hint': 'Una pista',
  'icon': 'card_giftcard',
  'abierta': opened,
  'bloqueado': !opened,
  'canOpen': opened || canOpen,
  'openedAt': opened ? '2026-12-25T06:00:00+00:00' : null,
  'version': version,
  'timeZone': 'America/Mexico_City',
  if (opened) ...{
    'description': 'Mensaje secreto',
    'imageUrl': '',
    'song': null,
    'giftUrl': 'https://example.com/regalo',
    'instructions': 'Busca la caja',
  },
};

class GiftRequest {
  final String method;
  final Uri uri;
  final Object? body;
  final Map<String, String>? headers;

  GiftRequest(this.method, this.uri, this.body, this.headers);

  Map<String, dynamic> get json => jsonDecode(body as String) as Map<String, dynamic>;
}

class GiftTestClient extends http.Client {
  final Future<http.Response> Function(GiftRequest) respond;
  final List<GiftRequest> requests = [];

  GiftTestClient(this.respond);

  Future<http.Response> _send(
    String method,
    Uri uri,
    Object? body,
    Map<String, String>? headers,
  ) {
    final request = GiftRequest(method, uri, body, headers);
    requests.add(request);
    return respond(request);
  }

  @override
  Future<http.Response> get(Uri url, {Map<String, String>? headers}) =>
      _send('GET', url, null, headers);

  @override
  Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _send('POST', url, body, headers);

  @override
  Future<http.Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _send('PUT', url, body, headers);

  @override
  Future<http.Response> patch(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _send('PATCH', url, body, headers);

  @override
  Future<http.Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _send('DELETE', url, body, headers);
}

http.Response giftHttp(Object? payload, [int status = 200]) =>
    http.Response(jsonEncode(payload), status);

void main() {
  test('contenido oculto no se convierte en campos vacios ni se revela por canOpen', () {
    final locked = SurpriseGift.fromJson({
      ...giftResponse(canOpen: true),
      'description': 'Un secreto que no debe entrar al estado',
    });
    expect(locked.bloqueado, isTrue);
    expect(locked.canOpen, isTrue);
    expect(locked.content, isNull);
    expect(
      const SurpriseGiftInput(hint: 'Otra pista').toJson(),
      {'hint': 'Otra pista'},
    );
    expect(
      const SurpriseGiftInput(imageUrl: '', replaceSong: true).toJson(),
      {'imageUrl': '', 'song': null},
    );
    expect(
      SurpriseGift.fromJson(giftResponse(opened: true)).content!.description,
      'Mensaje secreto',
    );
    expect(
      () => SurpriseGift.fromJson({...giftResponse(), 'bloqueado': false}),
      throwsFormatException,
    );
  });

  test('fechas de calendario y medianoche de Mexico no dependen del telefono', () {
    expect(parseGiftDate('29-02-2028'), DateTime.utc(2028, 2, 29));
    for (final invalid in ['31-02-2026', '1-12-2026', '2026-12-25', '01-01-0000']) {
      expect(() => parseGiftDate(invalid), throwsFormatException);
    }
    expect(
      giftMexicoToday(DateTime.parse('2026-12-25T05:59:59Z')),
      DateTime.utc(2026, 12, 24),
    );
    expect(
      giftMexicoToday(DateTime.parse('2026-12-25T06:00:00Z')),
      DateTime.utc(2026, 12, 25),
    );
    expect(
      formatGiftDate(DateTime(2026, 12, 25)),
      '25-12-2026',
    );
  });

  test('valida enlaces HTTPS y Spotify sin permitir credenciales ni esquemas inseguros', () {
    expect(validateGiftLink('https://example.com/regalo'), isNull);
    expect(validateGiftLink('spotify:track:123ABC', song: true), isNull);
    for (final link in [
      'http://example.com',
      'javascript:alert(1)',
      'data:image/png;base64,123',
      'https://user:pass@example.com',
      'https://example.com/una foto',
      'spotify:track:123ABC',
    ]) {
      expect(validateGiftLink(link), isNotNull);
    }
  });

  test('CRUD usa rutas canonicas y objetos directos sin reconstruir secretos', () async {
    final client = GiftTestClient((request) async {
      return switch (request.method) {
        'GET' => giftHttp(request.uri.path.endsWith(giftId)
            ? giftResponse()
            : [giftResponse()]),
        'POST' => giftHttp(giftResponse(), 201),
        'PUT' => giftHttp({...giftResponse(version: 2), 'hint': 'Nueva pista'}),
        'PATCH' => giftHttp(giftResponse(opened: true, version: 3)),
        'DELETE' => giftHttp({'message': 'Regalo eliminado', 'id': giftId}),
        _ => throw StateError('Metodo inesperado'),
      };
    });
    final service = SurpriseGiftsService(client: client);
    expect((await service.list()).single.content, isNull);
    expect((await service.get(giftId)).id, giftId);
    final created = await service.create(const SurpriseGiftInput(
      title: ' Sorpresa ',
      date: '25-12-2026',
      description: ' Solo se envia, no se reconstruye ',
    ));
    expect(created.content, isNull);
    expect(client.requests.last.json, {
      'title': 'Sorpresa',
      'date': '25-12-2026',
      'description': 'Solo se envia, no se reconstruye',
    });

    final updated = await service.update(
      giftId,
      const SurpriseGiftInput(hint: 'Nueva pista'),
      version: 1,
    );
    expect(updated.version, 2);
    expect(client.requests.last.json, {'hint': 'Nueva pista', 'version': 1});
    expect(updated.content, isNull);

    final opened = await service.open(giftId);
    expect(client.requests.last.method, 'PATCH');
    expect(client.requests.last.uri.path, '/regalos-sorpresa/$giftId/abrir');
    expect(client.requests.last.json, isEmpty);
    expect(opened.content!.description, 'Mensaje secreto');
    final repeated = await service.open(giftId);
    expect(repeated.version, opened.version);
    expect(repeated.openedAt, opened.openedAt);

    await service.remove(giftId);
    expect(client.requests.last.body, isNull);
    for (final request in client.requests) {
      expect(request.uri.path.contains('//'), isFalse);
      expect(request.uri.path.endsWith('/'), isFalse);
      expect(request.headers!['Content-Type'], contains('application/json'));
    }
  });

  test('errores HTTP mantienen status; red o JSON incorrecto no simulan exito', () async {
    for (final status in [400, 401, 403, 404, 409, 503]) {
      final service = SurpriseGiftsService(client: GiftTestClient((_) async =>
          giftHttp({'message': 'No disponible'}, status)));
      await expectLater(
        service.open(giftId),
        throwsA(isA<SurpriseGiftsApiException>()
            .having((e) => e.statusCode, 'status', status)
            .having((e) => e.message, 'message', 'No disponible')),
      );
    }
    final nonJsonError = SurpriseGiftsService(
      client: GiftTestClient((_) async => http.Response('Gateway error', 503)),
    );
    await expectLater(nonJsonError.list(), throwsA(
      isA<SurpriseGiftsApiException>().having((e) => e.statusCode, 'status', 503),
    ));
    for (final payload in [
      {'items': [giftResponse()]},
      [null],
    ]) {
      final service = SurpriseGiftsService(client: GiftTestClient((_) async =>
          giftHttp(payload)));
      await expectLater(service.list(), throwsFormatException);
    }
    final network = SurpriseGiftsService(client: GiftTestClient((_) async =>
        throw StateError('Conexion interrumpida')));
    await expectLater(network.list(), throwsStateError);
    final wrongDelete = SurpriseGiftsService(client: GiftTestClient((_) async =>
        http.Response('', 204)));
    await expectLater(wrongDelete.remove(giftId), throwsA(isA<SurpriseGiftsApiException>()));
  });

  test('listado vacio valido no se cachea y PUT no envia solo version', () async {
    final client = GiftTestClient((_) async => giftHttp([]));
    final service = SurpriseGiftsService(client: client);
    expect(await service.list(), isEmpty);
    expect(await service.list(), isEmpty);
    expect(client.requests.length, 2);
    await expectLater(
      service.update(giftId, const SurpriseGiftInput(), version: 1),
      throwsFormatException,
    );
    expect(client.requests.length, 2);
  });
}
