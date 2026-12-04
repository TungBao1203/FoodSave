import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:foodsave/features/scanner/services/food_condition_ai_service.dart';

void main() {
  const endpoint =
      'https://foodsave-ai.baeselina-foodsave.workers.dev/recognize';

  final image = Uint8List.fromList([1, 2, 3]);

  FoodConditionAiService create(
    MockClient client, {
    String? token = 'test-token',
  }) {
    return FoodConditionAiService(
      endpoint: endpoint,
      client: client,
      tokenProvider: () async => token,
    );
  }

  test('So sánh ảnh thành công', () async {
    final service = create(
      MockClient((request) async {
        expect(request.url.path, '/compare');
        expect(
          request.headers['authorization'],
          'Bearer test-token',
        );

        final body = jsonDecode(request.body);
        expect(body['beforeImageBase64'], base64Encode(image));
        expect(body['afterImageBase64'], base64Encode(image));

        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'summary': 'Bề mặt chuyển màu.',
            'visibleChanges': ['Xuất hiện vùng sẫm màu'],
            'requiresHumanReview': true,
            'warning': 'Không xác định an toàn từ ảnh.',
          })),
          200,
          headers: {
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }),
    );

    final result = await service.compare(
      before: image,
      after: image,
    );

    expect(result.summary, 'Bề mặt chuyển màu.');
    expect(result.visibleChanges, hasLength(1));
    expect(result.requiresHumanReview, isTrue);
  });

  test('Từ chối khi thiếu ảnh', () async {
    final service = create(
      MockClient((_) async => http.Response('{}', 200)),
    );

    expect(
      () => service.compare(
        before: Uint8List(0),
        after: image,
      ),
      throwsFormatException,
    );
  });

  test('Từ chối khi chưa đăng nhập', () async {
    final service = create(
      MockClient((_) async => http.Response('{}', 200)),
      token: null,
    );

    expect(
      () => service.compare(before: image, after: image),
      throwsStateError,
    );
  });

  test('Xử lý lỗi HTTP 429', () async {
    final service = create(
      MockClient((_) async => http.Response('{}', 429)),
    );

    expect(
      () => service.compare(before: image, after: image),
      throwsStateError,
    );
  });

  test('Từ chối JSON sai cấu trúc', () async {
    final service = create(
      MockClient(
        (_) async => http.Response('{"summary":"abc"}', 200),
      ),
    );

    expect(
      () => service.compare(before: image, after: image),
      throwsFormatException,
    );
  });
}
