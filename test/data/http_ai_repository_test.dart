import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:foodsave/data/models/scan_result_model.dart';
import 'package:foodsave/data/repositories/http_ai_repository.dart';

void main() {
  const endpoint = 'https://example.com/recognize';

  HttpAiRepository create(
    MockClient client, {
    String? token = 'firebase-test-token',
  }) {
    return HttpAiRepository(
      endpoint: endpoint,
      client: client,
      tokenProvider: () async => token,
    );
  }

  final image = Uint8List.fromList([1, 2, 3]);

  test('Nhận diện thành công và chuyển dữ liệu', () async {
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer firebase-test-token');

      final body = jsonDecode(request.body);
      expect(body['mimeType'], 'image/jpeg');
      expect(body['source'], 'gallery');

      return http.Response(
        jsonEncode({
          'items': [
            {
              'name': 'Táo',
              'category': 'Trái cây',
              'quantity': 2,
              'unit': 'quả',
              'confidence': 0.92
            }
          ]
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final result = await create(client).recognizeFood(
      imageBytes: image,
      mimeType: 'image/jpeg',
      source: ScanSource.gallery,
    );

    expect(result.items, hasLength(1));
    expect(result.items.first.name, 'Táo');
    expect(result.items.first.quantity, 2);
  });

  test('Không có Firebase token thì từ chối', () async {
    final repo = create(
      MockClient((_) async => http.Response('{}', 200)),
      token: null,
    );

    expect(
      () => repo.recognizeFood(
        imageBytes: image,
        mimeType: 'image/jpeg',
        source: ScanSource.gallery,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('Backend báo 401 thì xử lý lỗi', () async {
    final repo = create(
      MockClient((_) async => http.Response('{}', 401)),
    );

    expect(
      () => repo.recognizeFood(
        imageBytes: image,
        mimeType: 'image/jpeg',
        source: ScanSource.gallery,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('JSON sai cấu trúc thì từ chối', () async {
    final repo = create(
      MockClient((_) async => http.Response('{"items": "invalid"}', 200)),
    );

    expect(
      () => repo.recognizeFood(
        imageBytes: image,
        mimeType: 'image/jpeg',
        source: ScanSource.gallery,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('Ảnh rỗng không được gửi', () async {
    final repo = create(
      MockClient((_) async => http.Response('{}', 200)),
    );

    expect(
      () => repo.recognizeFood(
        imageBytes: Uint8List(0),
        mimeType: 'image/jpeg',
        source: ScanSource.gallery,
      ),
      throwsA(isA<Exception>()),
    );
  });
}
