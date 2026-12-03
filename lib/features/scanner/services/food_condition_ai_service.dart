import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

typedef ConditionTokenProvider = Future<String?> Function();

class FoodComparisonResult {
  const FoodComparisonResult({
    required this.summary,
    required this.visibleChanges,
    required this.requiresHumanReview,
    required this.warning,
  });

  final String summary;
  final List<String> visibleChanges;
  final bool requiresHumanReview;
  final String warning;

  factory FoodComparisonResult.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'];
    final changes = json['visibleChanges'];

    if (summary is! String ||
        summary.trim().isEmpty ||
        changes is! List ||
        changes.any((item) => item is! String)) {
      throw const FormatException('Kết quả AI không hợp lệ.');
    }

    return FoodComparisonResult(
      summary: summary.trim(),
      visibleChanges: changes.cast<String>(),
      requiresHumanReview: json['requiresHumanReview'] == true,
      warning: json['warning'] is String
          ? json['warning'] as String
          : 'AI không thể xác định an toàn thực phẩm chỉ từ ảnh.',
    );
  }
}

class FoodConditionAiService {
  FoodConditionAiService({
    required String endpoint,
    http.Client? client,
    ConditionTokenProvider? tokenProvider,
  })  : _endpoint = endpoint,
        _client = client ?? http.Client(),
        _ownsClient = client == null,
        _tokenProvider = tokenProvider ?? _getFirebaseToken;

  final String _endpoint;
  final http.Client _client;
  final bool _ownsClient;
  final ConditionTokenProvider _tokenProvider;

  static Future<String?> _getFirebaseToken() async {
    return FirebaseAuth.instance.currentUser?.getIdToken();
  }

  Future<FoodComparisonResult> compare({
    required Uint8List before,
    required Uint8List after,
    String mimeType = 'image/jpeg',
    String? beforeMimeType,
    String? afterMimeType,
  }) async {
    const maxBytes = 10 * 1024 * 1024;

    if (before.isEmpty ||
        after.isEmpty ||
        before.length > maxBytes ||
        after.length > maxBytes) {
      throw const FormatException(
        'Hai ảnh phải hợp lệ và không vượt quá 10 MB mỗi ảnh.',
      );
    }

    final beforeType = beforeMimeType ?? mimeType;
    final afterType = afterMimeType ?? mimeType;

    const supported = ['image/jpeg', 'image/png', 'image/webp'];

    if (!supported.contains(beforeType) || !supported.contains(afterType)) {
      throw const FormatException('Định dạng ảnh không hỗ trợ.');
    }

    final baseUri = Uri.tryParse(_endpoint);

    if (baseUri == null ||
        baseUri.scheme != 'https' ||
        baseUri.host.isEmpty ||
        baseUri.path != '/recognize') {
      throw StateError('Chưa cấu hình endpoint AI hợp lệ.');
    }

    final compareUri = baseUri.replace(path: '/compare');
    final token = await _tokenProvider();

    if (token == null || token.isEmpty) {
      throw StateError('Vui lòng đăng nhập Firebase.');
    }

    try {
      final response = await _client
          .post(
            compareUri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'beforeImageBase64': base64Encode(before),
              'beforeMimeType': beforeType,
              'afterImageBase64': base64Encode(after),
              'afterMimeType': afterType,
            }),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw StateError('Phiên đăng nhập không hợp lệ.');
      }

      if (response.statusCode == 429) {
        throw StateError('Đã vượt giới hạn sử dụng AI.');
      }

      if (response.statusCode != 200) {
        throw StateError(
          'Không thể phân tích ảnh (HTTP ${response.statusCode}).',
        );
      }

      final data = jsonDecode(utf8.decode(response.bodyBytes));

      if (data is! Map<String, dynamic>) {
        throw const FormatException('Phản hồi không phải JSON object.');
      }

      return FoodComparisonResult.fromJson(data);
    } on FormatException {
      rethrow;
    } on StateError {
      rethrow;
    } catch (error) {
      throw StateError('Không kết nối được backend AI: $error');
    }
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
