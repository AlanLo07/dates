import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dates/models/wardrobe_item.dart';
import 'package:dates/services/authenticated_http_client.dart' as http;
import 'package:dates/services/wardrobe_service.dart';
import 'package:dates/utils/wardrobe_outfit_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as package_http;

class WardrobeRequest {
  const WardrobeRequest(this.method, this.uri, this.body, this.headers);

  final String method;
  final Uri uri;
  final Object? body;
  final Map<String, String>? headers;

  Map<String, dynamic> get json =>
      jsonDecode(body as String) as Map<String, dynamic>;
}

class WardrobeTestClient extends http.Client {
  WardrobeTestClient(this.respond);

  final Future<http.Response> Function(WardrobeRequest) respond;
  final requests = <WardrobeRequest>[];

  Future<http.Response> _send(
    String method,
    Uri uri,
    Object? body,
    Map<String, String>? headers,
  ) {
    final request = WardrobeRequest(method, uri, body, headers);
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

class WardrobeS3Client extends package_http.Client {
  WardrobeS3Client(this.statusCode);

  final int statusCode;
  Uri? uploadedUri;
  Map<String, String>? uploadedHeaders;
  Object? uploadedBody;

  @override
  Future<package_http.StreamedResponse> send(
    package_http.BaseRequest request,
  ) async => package_http.StreamedResponse(
    const Stream<List<int>>.empty(),
    statusCode,
  );

  @override
  Future<package_http.Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) async {
    uploadedUri = url;
    uploadedHeaders = headers;
    uploadedBody = body;
    return package_http.Response('', statusCode);
  }
}

const String itemId = '40bb7fbf-33a5-44dc-9b11-f703c344b5f3';
const String uploadId = '9c14a050-94c9-4cbd-a4f1-68d1449122b7';

Map<String, dynamic> itemJson({
  String id = itemId,
  String category = 'upper',
  String gender = 'unisex',
  int version = 1,
}) => {
  'id': id,
  'wardrobeId': 'COUPLE#server-id',
  'name': 'Camisa',
  'category': category,
  'clothingGender': gender,
  'sizeLabel': 'M',
  'sizeSystem': 'EU',
  'imageObjectKey': 'wardrobes/private/images/$id.jpg',
  'createdAt': '2026-12-15T16:00:00Z',
  'updatedAt': '2026-12-15T16:00:00Z',
  'version': version,
};

http.Response jsonResponse(Object? value, [int status = 200]) =>
    http.Response(jsonEncode(value), status);

void main() {
  test('decodes prendas estrictamente and keeps size system nullable', () {
    final item = WardrobeItem.fromJson(itemJson());
    expect(item.category, WardrobeCategory.upper);
    expect(item.clothingGender, ClothingGender.unisex);
    expect(item.version, 1);
    expect(
      WardrobePage.fromJson({'items': [], 'nextCursor': null}).items,
      isEmpty,
    );
    expect(
      () => WardrobeItem.fromJson({...itemJson(), 'version': 0}),
      throwsFormatException,
    );
    expect(
      () => WardrobePage.fromJson({'items': [], 'nextCursor': 4}),
      throwsFormatException,
    );
  });

  test('generates only one of the two allowed outfit compositions', () {
    final items = [
      WardrobeItem.fromJson(itemJson()),
      WardrobeItem.fromJson(itemJson(id: 'lower', category: 'lower')),
      WardrobeItem.fromJson(itemJson(id: 'shoes', category: 'footwear')),
      WardrobeItem.fromJson(itemJson(id: 'dress', category: 'one_piece')),
      WardrobeItem.fromJson(itemJson(id: 'coat', category: 'outerwear')),
      WardrobeItem.fromJson(itemJson(id: 'bag', category: 'accessory')),
    ];

    final separates = generateWardrobeOutfit(
      items: items,
      composition: OutfitComposition.separates,
      includeOuterwear: true,
      includeAccessories: true,
      random: Random(1),
    );
    expect(separates.isComplete, isTrue);
    expect(
      separates.items.map((item) => item.category).toSet(),
      containsAll({
        WardrobeCategory.upper,
        WardrobeCategory.lower,
        WardrobeCategory.footwear,
        WardrobeCategory.outerwear,
        WardrobeCategory.accessory,
      }),
    );
    expect(
      separates.items.any(
        (item) => item.category == WardrobeCategory.onePiece,
      ),
      isFalse,
    );

    final onePiece = generateWardrobeOutfit(
      items: items,
      composition: OutfitComposition.onePiece,
      random: Random(2),
    );
    expect(onePiece.isComplete, isTrue);
    expect(
      onePiece.items.map((item) => item.category).toSet(),
      {WardrobeCategory.onePiece, WardrobeCategory.footwear},
    );
  });

  test('reports missing required categories instead of incomplete success', () {
    final result = generateWardrobeOutfit(
      items: [WardrobeItem.fromJson(itemJson())],
      composition: OutfitComposition.separates,
    );
    expect(result.isComplete, isFalse);
    expect(
      result.missingCategories,
      [WardrobeCategory.lower, WardrobeCategory.footwear],
    );
  });

  test(
    'sends combined filters and quoted If-Match with idempotency key',
    () async {
      final client = WardrobeTestClient((request) async {
        if (request.method == 'GET') {
          return jsonResponse({'items': [], 'nextCursor': null});
        }
        return jsonResponse(itemJson(version: 2));
      });
      final service = WardrobeService(
        client: client,
        baseUrl: 'https://wardrobe.example.com',
      );
      await service.list(
        clothingGenders: [ClothingGender.masculine, ClothingGender.feminine],
        categories: [WardrobeCategory.upper, WardrobeCategory.lower],
      );
      await service.update(
        id: itemId,
        version: 1,
        name: 'Camisa',
        category: WardrobeCategory.upper,
        clothingGender: ClothingGender.unisex,
        sizeLabel: 'M',
        sizeSystem: 'EU',
        idempotencyKey: 'update-key',
      );

      expect(
        client.requests.first.uri.queryParameters['clothingGender'],
        'masculine,feminine',
      );
      expect(
        client.requests.first.uri.queryParameters['category'],
        'upper,lower',
      );
      expect(client.requests[1].headers!['If-Match'], '"1"');
      expect(client.requests[1].headers!['Idempotency-Key'], 'update-key');
      expect(client.requests[1].json['wardrobeId'], isNull);
      expect(client.requests[1].json['imageObjectKey'], isNull);
      expect(client.requests[1].json['sizeSystem'], 'EU');
    },
  );

  test(
    'uploads with only signed headers, confirms, and returns upload id',
    () async {
      final apiClient = WardrobeTestClient((request) async {
        if (request.uri.path.endsWith('/imagenes/subidas')) {
          expect(request.json['contentType'], 'image/jpeg');
          expect(request.json['sizeBytes'], 4);
          expect(request.headers!.containsKey('Idempotency-Key'), isTrue);
          return jsonResponse(
            {
              'id': uploadId,
              'uploadUrl': 'https://bucket.s3.amazonaws.com/staging/signed',
              'method': 'PUT',
              'headers': {
                'Content-Type': 'image/jpeg',
                'If-None-Match': '*',
              },
              'expiresIn': 300,
            },
            201,
          );
        }
        expect(
          request.uri.path,
          endsWith('/imagenes/subidas/$uploadId/confirmar'),
        );
        expect(request.json, isEmpty);
        return jsonResponse({'id': uploadId, 'status': 'CONFIRMED'});
      });
      final s3Client = WardrobeS3Client(200);
      final service = WardrobeService(
        client: apiClient,
        uploadClient: s3Client,
        baseUrl: 'https://wardrobe.example.com',
      );

      final imageBytes = Uint8List.fromList([0xff, 0xd8, 0xff, 0x00]);
      final confirmedId = await service.uploadAndConfirmImage(
        bytes: imageBytes,
        contentType: 'image/jpeg',
      );

      expect(confirmedId, uploadId);
      expect(s3Client.uploadedUri!.host, 'bucket.s3.amazonaws.com');
      expect(s3Client.uploadedHeaders, {
        'Content-Type': 'image/jpeg',
        'If-None-Match': '*',
      });
      expect(s3Client.uploadedHeaders!.containsKey('Authorization'), isFalse);
      expect(s3Client.uploadedBody, imageBytes);
      expect(apiClient.requests, hasLength(2));
    },
  );

  test(
    'rejects unsupported image signatures and over-limit image bytes',
    () async {
      final service = WardrobeService(
        client: WardrobeTestClient((_) async => jsonResponse({})),
        uploadClient: WardrobeS3Client(200),
        baseUrl: 'https://wardrobe.example.com',
      );
      await expectLater(
        service.uploadAndConfirmImage(
          bytes: Uint8List.fromList([1, 2, 3]),
          contentType: 'image/jpeg',
        ),
        throwsFormatException,
      );
      final tooLarge = Uint8List(WardrobeService.maxImageBytes + 1)
        ..[0] = 0xff
        ..[1] = 0xd8
        ..[2] = 0xff;
      await expectLater(
        service.uploadAndConfirmImage(
          bytes: tooLarge,
          contentType: 'image/jpeg',
        ),
        throwsFormatException,
      );
      expect(
        detectWardrobeImageType(Uint8List.fromList([0xff, 0xd8, 0xff])),
        'image/jpeg',
      );
      expect(
        detectWardrobeImageType(
          Uint8List.fromList([
            0x89,
            0x50,
            0x4e,
            0x47,
            0x0d,
            0x0a,
            0x1a,
            0x0a,
          ]),
        ),
        'image/png',
      );
    },
  );
}

