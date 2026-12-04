import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/scan_result_model.dart';
import 'ai_repository.dart';

typedef AiTokenProvider = Future<String?> Function();

/// Gọi backend AI có xác thực Firebase.
/// Không lưu Gemini API key trong ứng dụng.
class HttpAiRepository implements IAiRepository {
  HttpAiRepository({
    required String endpoint,
    http.Client? client,
    AiTokenProvider? tokenProvider,
  })  : _endpoint = endpoint.trim(),
        _client = client ?? http.Client(),
        _ownsClient = client == null,
        _tokenProvider = tokenProvider ?? _firebaseToken;

  final String _endpoint;
  final http.Client _client;
  final bool _ownsClient;
  final AiTokenProvider _tokenProvider;

  static Future<String?> _firebaseToken() async {
    final user = FirebaseAuth.instance.currentUser;
    return user?.getIdToken();
  }

  @override
  Future<ScanResultModel> recognizeFood({
    required Uint8List imageBytes,
    required String mimeType,
    required ScanSource source,
  }) async {
    if (imageBytes.isEmpty || imageBytes.length > 10 * 1024 * 1024) {
      throw const AiAnalysisException(
        'Ảnh không hợp lệ hoặc vượt quá 10 MB.',
      );
    }

    if (!['image/jpeg', 'image/png', 'image/webp'].contains(mimeType)) {
      throw const AiAnalysisException(
        'Chỉ hỗ trợ ảnh JPEG, PNG hoặc WebP.',
      );
    }

    final uri = Uri.tryParse(_endpoint);

    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const AiAnalysisException(
        'Chưa cấu hình địa chỉ backend AI HTTPS.',
      );
    }

    final token = await _tokenProvider();

    if (token == null || token.isEmpty) {
      throw const AiAnalysisException(
        'Vui lòng đăng nhập Firebase để sử dụng AI.',
      );
    }

    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'imageBase64': base64Encode(imageBytes),
              'mimeType': mimeType,
              'source': source.name,
            }),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AiAnalysisException(
          'Phiên đăng nhập hoặc quyền truy cập AI không hợp lệ.',
        );
      }

      if (response.statusCode == 429) {
        throw const AiAnalysisException(
          'Đã vượt giới hạn lượt phân tích. Vui lòng thử lại sau.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AiAnalysisException(
          'Không thể phân tích ảnh (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Phản hồi không phải JSON object.');
      }

      final rawItems = decoded['items'];

      if (rawItems is! List || rawItems.length > 20) {
        throw const FormatException('Danh sách thực phẩm không hợp lệ.');
      }

      final items = rawItems
          .map((raw) {
            if (raw is! Map<String, dynamic>) {
              throw const FormatException('Dữ liệu thực phẩm sai cấu trúc.');
            }
            return ScanFoodItem.fromJson(raw);
          })
          .where((food) => food.name.trim().isNotEmpty)
          .toList();

      return ScanResultModel(
        id: 'ai_${DateTime.now().microsecondsSinceEpoch}',
        source: source,
        scannedAt: DateTime.now(),
        items: items,
      );
    } on AiAnalysisException {
      rethrow;
    } on FormatException {
      throw const AiAnalysisException(
        'AI trả về dữ liệu không hợp lệ.',
      );
    } catch (_) {
      throw const AiAnalysisException(
        'Không kết nối được backend AI. Kiểm tra mạng và thử lại.',
      );
    }
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
