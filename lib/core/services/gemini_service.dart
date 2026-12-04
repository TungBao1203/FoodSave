import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/payment_config.dart';
import '../../data/models/food_model.dart';
import '../../data/models/recipe_model.dart';

/// Dịch vụ kết nối Google Gemini AI API (Phân hệ Thành viên 3)
/// Chức năng: Gửi danh sách thực phẩm tủ lạnh qua Render proxy (`POST /api/generate-recipe`)
/// để gọi Google Gemini AI thật (bảo mật GEMINI_API_KEY trên server, không gắn cứng trong app).
class GeminiService {
  // Khóa tùy chọn cho dev test trực tiếp bằng `--dart-define=GEMINI_API_KEY=...` (mặc định trống)
  static const String _localEnvApiKey = String.fromEnvironment('GEMINI_API_KEY');

  // Lưu các URL ảnh đã dùng gần đây để hạn chế trùng ảnh giữa các món AI liên tiếp
  static final List<String> _recentDynamicImageUrls = [];

  // Danh sách các model Gemini đang hoạt động (dùng khi dev truyền GEMINI_API_KEY cục bộ)
  static const List<String> _activeModels = [
    'gemini-2.5-flash',
    'gemini-2.0-flash',
  ];

  static void _rememberImageUrl(String url) {
    if (!url.startsWith('http')) return;
    _recentDynamicImageUrls.remove(url);
    _recentDynamicImageUrls.insert(0, url);
    if (_recentDynamicImageUrls.length > 15) {
      _recentDynamicImageUrls.removeRange(15, _recentDynamicImageUrls.length);
    }
  }

  /// 1. Gọi Google Gemini thật thông qua backend Render (`POST /api/generate-recipe`)
  static Future<RecipeModel?> _generateViaBackendProxy(
    List<FoodModel> fridgeFoods, {
    String? preference,
  }) async {
    try {
      final uri =
          Uri.parse('${PaymentConfig.backendBaseUrl}/api/generate-recipe');
      final payload = jsonEncode({
        'foods': fridgeFoods
            .map((f) => {
                  'name': f.name,
                  'quantity': f.quantity,
                  'unit': f.unit,
                  'category': f.category,
                  'isExpiringSoon': f.isExpiringSoon || f.daysUntilExpiry <= 2,
                })
            .toList(),
        'preference': preference ?? '',
        'excludeImageUrls': _recentDynamicImageUrls.take(10).toList(),
      });

      final response = await http
          .post(
            uri,
            headers: const {'content-type': 'application/json; charset=utf-8'},
            body: payload,
          )
          .timeout(const Duration(seconds: 35));

      if (response.statusCode != 200) {
        debugPrint(
          '[GeminiService] Render proxy trả HTTP ${response.statusCode}: ${utf8.decode(response.bodyBytes)}',
        );
        return null;
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
        return null;
      }
      final recipeJson = decoded['recipe'];
      if (recipeJson is! Map<String, dynamic>) return null;

      final titleText = (recipeJson['title'] as String? ?? '').trim();
      if (titleText.isEmpty) return null;

      final ingredientsList = (recipeJson['ingredients'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((item) => RecipeIngredient(
                name: item['name'] as String? ?? 'Nguyên liệu',
                amount: item['amount'] as String? ?? 'vừa đủ',
                isAvailable: item['isAvailable'] as bool? ?? true,
                isExpiringSoon: item['isExpiringSoon'] as bool? ?? false,
              ))
          .toList();

      final stepsList = (recipeJson['steps'] as List? ?? [])
          .map((s) => s.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList();

      final tagsList =
          (recipeJson['tags'] as List? ?? ['Tất cả', 'Nấu nhanh'])
              .map((t) => t.toString())
              .toList();

      final serverImageUrl = (recipeJson['imageUrl'] as String? ?? '').trim();
      String finalImageUrl;
      if (serverImageUrl.startsWith('http')) {
        _rememberImageUrl(serverImageUrl);
        finalImageUrl = serverImageUrl;
      } else {
        final imageQuery = (recipeJson['imageQuery'] as String? ?? '').trim();
        final fetched = imageQuery.isNotEmpty
            ? await _fetchDynamicFoodImage(imageQuery)
            : null;
        finalImageUrl = fetched ??
            _pickImageUrlForRecipe(
              titleText,
              ingredientsText: ingredientsList.map((e) => e.name).join(' '),
            );
      }

      debugPrint('[GeminiService] Thành công qua Render Gemini Live: "$titleText"');

      return RecipeModel(
        id: 'gemini_${DateTime.now().millisecondsSinceEpoch}',
        title: titleText,
        description: recipeJson['description'] as String? ??
            'Món ăn thơm ngon do AI Gemini sáng tạo từ tủ lạnh.',
        imageUrl: finalImageUrl,
        cookTimeMinutes: (recipeJson['cookTimeMinutes'] as num?)?.toInt() ?? 20,
        difficulty: recipeJson['difficulty'] as String? ?? 'Dễ',
        servings: (recipeJson['servings'] as num?)?.toInt() ?? 2,
        priorityTag:
            recipeJson['priorityTag'] as String? ?? '✨ Sinh bởi AI Gemini',
        isFeatured: false,
        tags: tagsList,
        ingredients: ingredientsList,
        steps: stepsList,
      );
    } catch (e) {
      debugPrint('[GeminiService] Lỗi gọi Render proxy /api/generate-recipe: $e');
      return null;
    }
  }

  /// Gửi danh sách thực phẩm sang Gemini AI để tạo món ăn Việt Nam phù hợp theo phong cách mong muốn
  static Future<RecipeModel?> generateRecipeFromFridge(
    List<FoodModel> fridgeFoods, {
    String? preference,
  }) async {
    // Ưu tiên 1: Gọi Gemini thật qua Render backend (bảo mật API key & ổn định khu vực)
    final proxyRecipe = await _generateViaBackendProxy(
      fridgeFoods,
      preference: preference,
    );
    if (proxyRecipe != null) return proxyRecipe;

    // Ưu tiên 2: Nếu dev có truyền --dart-define=GEMINI_API_KEY=... thì thử gọi trực tiếp
    if (_localEnvApiKey.isEmpty) {
      return getSmartFallbackRecipe(fridgeFoods, preference: preference);
    }

    // Liệt kê các nguyên liệu có trong tủ lạnh (đặc biệt là món cận date)
    final availableIngredients = fridgeFoods
        .map((f) =>
            '- ${f.name}: ${f.quantity} ${f.unit}${f.isExpiringSoon ? " (⚠️ CẬN DATE - CẦN ƯU TIÊN NẤU)" : ""}')
        .join('\n');

    final styleText = preference != null && preference.isNotEmpty
        ? 'Phong cách món ăn mong muốn: $preference.'
        : 'Phong cách món ăn: Đậm đà, thơm ngon, chuẩn cơm nhà Việt Nam.';

    // Prompt kỹ thuật hướng dẫn Gemini trả về JSON chuẩn
    final prompt = '''
Bạn là chuyên gia ẩm thực và đầu bếp Việt Nam tài năng của ứng dụng FoodSave - Ứng dụng quản lý thực phẩm và gợi ý món ăn chống lãng phí.
Dưới đây là danh sách thực phẩm người dùng ĐÃ TỰ TAY CHỌN từ tủ lạnh:
$availableIngredients

$styleText

RÀNG BUỘC BẮT BUỘC (QUAN TRỌNG NHẤT):
1. Món ăn tạo ra BẮT BUỘC PHẢI DÙNG CÁC NGUYÊN LIỆU ĐÃ CHỌN Ở TRÊN LÀM NGUYÊN LIỆU CHÍNH. Tuyệt đối không được bỏ sót nguyên liệu đã chọn hay tạo ra món ăn không cần đến nguyên liệu đó!
2. Nếu món ăn thực sự cần thêm gia vị hoặc nguyên liệu phụ chưa có trong danh sách tủ lạnh, đánh dấu `"isAvailable": false` cho nguyên liệu đó.

YÊU CẦU ĐỊNH DẠNG: Bạn PHẢI trả về ĐÚNG cấu trúc JSON sau (không chứa markdown, chỉ trả về JSON thuần):
{
  "title": "Tên món ăn",
  "imageQuery": "Từ khóa tiếng Anh ngắn 2-5 từ mô tả món ăn để tìm ảnh thật trên Unsplash",
  "description": "Mô tả ngắn gọn khoảng 2 câu về hương vị món ăn và lý do AI gợi ý món này",
  "cookTimeMinutes": 20,
  "difficulty": "Dễ",
  "servings": 2,
  "priorityTag": "✨ Sinh bởi AI Gemini",
  "tags": ["Tất cả", "Nấu nhanh", "Đủ nguyên liệu", "Ưu tiên nấu trước"],
  "ingredients": [
    {
      "name": "Tên nguyên liệu",
      "amount": "định lượng cụ thể",
      "isAvailable": true,
      "isExpiringSoon": true
    }
  ],
  "steps": [
    "Bước 1: Sơ chế nguyên liệu...",
    "Bước 2: Nấu hoặc chế biến..."
  ]
}
''';

    for (final model in _activeModels) {
      try {
        debugPrint('[GeminiService] Đang kết nối trực tiếp model $model...');
        final endpoint =
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent';

        final uri = Uri.parse(endpoint);
        final body = jsonEncode({
          "contents": [
            {
              "parts": [
                {"text": prompt}
              ]
            }
          ],
          "generationConfig": {
            "temperature": 0.7,
            "responseMimeType": "application/json"
          }
        });

        final response = await http
            .post(
              uri,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
                'x-goog-api-key': _localEnvApiKey,
              },
              body: body,
            )
            .timeout(const Duration(seconds: 15));

        if (response.statusCode == 200) {
          final responseBody = utf8.decode(response.bodyBytes);
          final data = jsonDecode(responseBody) as Map<String, dynamic>;

          final candidates = data['candidates'] as List?;
          if (candidates != null && candidates.isNotEmpty) {
            final content = candidates[0]['content'] as Map<String, dynamic>?;
            final parts = content?['parts'] as List?;
            if (parts != null && parts.isNotEmpty) {
              final rawJsonText = parts[0]['text'] as String?;
              if (rawJsonText != null) {
                final recipeJson =
                    jsonDecode(rawJsonText) as Map<String, dynamic>;

                final ingredientsList = (recipeJson['ingredients'] as List? ?? [])
                    .map((item) => RecipeIngredient(
                          name: item['name'] as String? ?? 'Nguyên liệu',
                          amount: item['amount'] as String? ?? 'vừa đủ',
                          isAvailable: item['isAvailable'] as bool? ?? true,
                          isExpiringSoon:
                              item['isExpiringSoon'] as bool? ?? false,
                        ))
                    .toList();

                final stepsList = (recipeJson['steps'] as List? ?? [])
                    .map((s) => s.toString())
                    .toList();

                final tagsList =
                    (recipeJson['tags'] as List? ?? ['Tất cả', 'Nấu nhanh'])
                        .map((t) => t.toString())
                        .toList();

                final titleText =
                    recipeJson['title'] as String? ?? 'Món ngon từ AI';
                final imageQuery =
                    (recipeJson['imageQuery'] as String? ?? '').trim();
                final dynamicImageUrl = imageQuery.isNotEmpty
                    ? await _fetchDynamicFoodImage(imageQuery)
                    : null;

                return RecipeModel(
                  id: 'gemini_${DateTime.now().millisecondsSinceEpoch}',
                  title: titleText,
                  description: recipeJson['description'] as String? ??
                      'Món ăn thơm ngon do AI Gemini sáng tạo từ tủ lạnh.',
                  imageUrl: dynamicImageUrl ??
                      _pickImageUrlForRecipe(
                        titleText,
                        ingredientsText:
                            ingredientsList.map((e) => e.name).join(' '),
                      ),
                  cookTimeMinutes:
                      (recipeJson['cookTimeMinutes'] as num?)?.toInt() ?? 20,
                  difficulty: recipeJson['difficulty'] as String? ?? 'Dễ',
                  servings: (recipeJson['servings'] as num?)?.toInt() ?? 2,
                  priorityTag: recipeJson['priorityTag'] as String? ??
                      '✨ Sinh bởi AI Gemini',
                  isFeatured: false,
                  tags: tagsList,
                  ingredients: ingredientsList,
                  steps: stepsList,
                );
              }
            }
          }
        } else {
          final errBody = utf8.decode(response.bodyBytes);
          debugPrint(
              '[GeminiService] Model $model thất bại (${response.statusCode}): $errBody');
        }
      } catch (e) {
        debugPrint('[GeminiService] Lỗi khi gọi model $model: $e');
      }
    }

    // Nếu không có mạng hoặc API bận, tạo món ăn động theo đúng nguyên liệu đã chọn
    return getSmartFallbackRecipe(fridgeFoods, preference: preference);
  }

  /// Tìm ảnh món ăn thật qua proxy Unsplash/Pexels trên Render server (ẩn API key, tránh trùng ảnh)
  static Future<String?> _fetchDynamicFoodImage(String imageQuery) async {
    try {
      final excludeParam = _recentDynamicImageUrls.take(10).join(',');
      final uri = Uri.parse('${PaymentConfig.backendBaseUrl}/api/recipe-image')
          .replace(
        queryParameters: {
          'q': imageQuery,
          if (excludeParam.isNotEmpty) 'exclude': excludeParam,
        },
      );

      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;

      final body = utf8.decode(response.bodyBytes);
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;

      final ok = decoded['ok'] == true;
      final url = (decoded['imageUrl'] as String? ?? '').trim();
      if (!ok || !url.startsWith('http')) return null;

      _rememberImageUrl(url);
      debugPrint('[GeminiService] Lấy ảnh động cho "$imageQuery": $url');
      return url;
    } catch (e) {
      debugPrint('[GeminiService] Bỏ qua ảnh động (fallback ảnh sẵn): $e');
      return null;
    }
  }

  /// Chọn hình ảnh ẩm thực phù hợp theo tên món & nguyên liệu (dùng bộ URL đã kiểm chứng)
  static String _pickImageUrlForRecipe(
    String title, {
    String ingredientsText = '',
  }) {
    final lower = title.toLowerCase();
    final combined = '$lower ${ingredientsText.toLowerCase()}';

    bool hasAny(String source, List<String> keywords) =>
        keywords.any(source.contains);

    // Ưu tiên khớp theo tên món trước để ảnh sát món ăn nhất
    if (hasAny(lower, ['mì', 'bún', 'phở', 'miến', 'hủ tiếu', 'nui', 'pasta', 'spaghetti'])) {
      return 'https://images.unsplash.com/photo-1612927601601-6638404737ce?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['canh', 'súp', 'cháo', 'lẩu', 'hầm', 'tiềm'])) {
      return 'https://images.unsplash.com/photo-1547592180-85f173990554?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['tôm', 'mực', 'cua', 'ghẹ', 'nghêu', 'sò', 'hải sản', 'bạch tuộc'])) {
      return 'https://images.unsplash.com/photo-1565680018434-b513d5e5fd47?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['cá ', 'cá lóc', 'cá hồi', 'cá thu', 'cá basa', 'cá diêu hồng', 'kho tộ'])) {
      return 'https://images.unsplash.com/photo-1534422298391-e4f8c172dddb?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['gà', 'vịt', 'cánh gà', 'ức gà', 'đùi gà', 'chicken'])) {
      return 'https://images.unsplash.com/photo-1604908176997-125f25cc6f3d?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['bò', 'sườn', 'bít tết', 'nướng', 'ba chỉ', 'thịt kho', 'beef', 'steak'])) {
      return 'https://images.unsplash.com/photo-1544025162-d76694265947?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['trứng', 'ốp la', 'bánh mì', 'sandwich', 'bánh', 'flan', 'pancake', 'ngọt', 'chè'])) {
      return 'https://images.unsplash.com/photo-1525351484163-7529414344d8?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['cơm chiên', 'cơm rang', 'cơm trộn', 'xào thập cẩm', 'cơm'])) {
      return 'https://images.unsplash.com/photo-1512058564366-18510be2db19?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['rau', 'cải', 'nấm', 'đậu hũ', 'đậu phụ', 'chay', 'bí', 'mướp', 'bông cải', 'su su'])) {
      return 'https://images.unsplash.com/photo-1540420773420-3366772f4999?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(lower, ['salad', 'gỏi', 'nộm', 'cuốn', 'trộn'])) {
      return 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?auto=format&fit=crop&w=800&q=80';
    }

    // Dự phòng: đối chiếu theo nguyên liệu chính khi tên món mang tính sáng tạo
    if (hasAny(combined, ['tôm', 'mực', 'hải sản'])) {
      return 'https://images.unsplash.com/photo-1565680018434-b513d5e5fd47?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(combined, ['cá'])) {
      return 'https://images.unsplash.com/photo-1534422298391-e4f8c172dddb?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(combined, ['gà'])) {
      return 'https://images.unsplash.com/photo-1604908176997-125f25cc6f3d?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(combined, ['bò', 'sườn', 'thịt heo', 'ba chỉ'])) {
      return 'https://images.unsplash.com/photo-1544025162-d76694265947?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(combined, ['trứng'])) {
      return 'https://images.unsplash.com/photo-1525351484163-7529414344d8?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(combined, ['mì', 'bún', 'phở'])) {
      return 'https://images.unsplash.com/photo-1612927601601-6638404737ce?auto=format&fit=crop&w=800&q=80';
    }
    if (hasAny(combined, ['rau', 'cải', 'nấm', 'đậu hũ'])) {
      return 'https://images.unsplash.com/photo-1540420773420-3366772f4999?auto=format&fit=crop&w=800&q=80';
    }

    return 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?auto=format&fit=crop&w=800&q=80';
  }

  /// Thuật toán tạo món ăn thông minh dự phòng linh hoạt theo đúng nguyên liệu và phong cách đã chọn
  static RecipeModel getSmartFallbackRecipe(
    List<FoodModel> foods, {
    String? preference,
  }) {
    final names = foods.map((f) => f.name.toLowerCase()).join(' ');
    final prefLower = (preference ?? '').toLowerCase();

    // 1. Nếu người dùng chọn Món ngọt
    if (prefLower.contains('ngọt')) {
      if (names.contains('trứng')) {
        return const RecipeModel(
          id: 'ai_dish_banh_flan_trung',
          title: 'Bánh Flan trứng sữa mềm mịn sốt caramel',
          description:
              '✨ Món ngọt từ trứng gà do AI sáng tạo: Tận dụng hoàn hảo trứng gà trong tủ lạnh hòa quyện cùng sữa tươi và sốt caramel óng ả, tạo nên món tráng miệng ngọt dịu, béo ngậy tan ngay đầu lưỡi.',
          imageUrl:
              'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?auto=format&fit=crop&w=800&q=80',
          cookTimeMinutes: 25,
          difficulty: 'Dễ',
          servings: 2,
          priorityTag: '✨ Món ngọt từ Trứng gà',
          isFeatured: false,
          tags: ['Tất cả', 'Món ngọt', 'Đủ nguyên liệu', 'Ưu tiên nấu trước'],
          ingredients: [
            RecipeIngredient(
              name: 'Trứng gà Ta (tủ lạnh có sẵn)',
              amount: '3 quả',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Sữa tươi không đường & sữa đặc',
              amount: '300 ml',
              isAvailable: true,
              isExpiringSoon: false,
            ),
            RecipeIngredient(
              name: 'Đường cát thắng caramel',
              amount: '50 g',
              isAvailable: true,
              isExpiringSoon: false,
            ),
            RecipeIngredient(
              name: 'Chiết xuất vani khử tanh',
              amount: '1 thìa cà phê',
              isAvailable: true,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Thắng sốt caramel: Đun 50g đường với 2 thìa nước đến khi ngả màu cánh gián hổ phách, nhanh tay tráng đều đáy khuôn flan.',
            'Pha sữa trứng: Đun ấm sữa tươi và sữa đặc (~50°C). Đánh tan nhẹ 3 quả trứng gà (không đánh bông bọt), rót từ từ sữa ấm vào khuấy tan cùng vani.',
            'Lọc mịn & rót khuôn: Lọc hỗn hợp trứng sữa qua rây 2 lần để bánh siêu mịn không bị rỗ, sau đó rót vào các khuôn caramel.',
            'Hấp cách thủy: Đậy kín mặt khuôn bằng giấy bạc, hấp cách thủy trên lửa nhỏ 20 phút. Để nguội rồi cho ngăn mát tủ lạnh 2 tiếng trước khi dùng.',
          ],
        );
      } else if (names.contains('bò')) {
        return const RecipeModel(
          id: 'ai_dish_bo_sot_ngot',
          title: 'Ba chỉ bò sốt tương ngọt mè rang',
          description:
              '✨ Món thịt biến tấu ngọt do AI sáng tạo: Sự kết hợp sáng tạo giữa thịt ba chỉ bò Mỹ áp chảo và nước sốt tương ngọt mật ong chuẩn phong cách Teriyaki thơm lừng.',
          imageUrl:
              'https://images.unsplash.com/photo-1544025162-d76694265947?auto=format&fit=crop&w=800&q=80',
          cookTimeMinutes: 15,
          difficulty: 'Dễ',
          servings: 2,
          priorityTag: '✨ Bò sốt tương ngọt',
          isFeatured: false,
          tags: ['Tất cả', 'Món ngọt', 'Nấu nhanh', 'Ưu tiên nấu trước'],
          ingredients: [
            RecipeIngredient(
              name: 'Thịt ba chỉ bò Mỹ (tủ lạnh có sẵn)',
              amount: '300 g',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Mật ong & nước tương ngọt',
              amount: '2 thìa canh',
              isAvailable: true,
              isExpiringSoon: false,
            ),
            RecipeIngredient(
              name: 'Mè rang thơm & hành hoa',
              amount: 'vừa đủ',
              isAvailable: true,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Sơ chế: Thịt ba chỉ bò thái lát vừa ăn, ướp với chút tiêu xay.',
            'Pha sốt ngọt: Trộn đều 2 thìa mật ong, 2 thìa nước tương, 1 thìa dầu hào và 1 thìa nước lọc.',
            'Áp chảo & rim sốt: Áp chảo thịt bò chín tái, rưới hỗn hợp sốt ngọt vào đảo nhanh tay trên lửa lớn 2 phút cho sốt keo lại óng ánh quanh miếng thịt.',
            'Hoàn thiện: Rắc mè rang vàng và hành hoa lên trên, ăn kèm cơm nóng hoặc bánh mì.',
          ],
        );
      }

      if (names.contains('bí đỏ')) {
        return const RecipeModel(
          id: 'ai_dish_che_bi_do',
          title: 'Chè bí đỏ nước cốt dừa thanh ngọt',
          description:
              '✨ Công thức món ngọt do AI sáng tạo: Tận dụng bí đỏ bùi béo trong tủ lạnh hòa quyện cùng nước cốt dừa, tạo nên món chè tráng miệng ngọt dịu thanh mát.',
          imageUrl:
              'https://images.unsplash.com/photo-1547592180-85f173990554?auto=format&fit=crop&w=800&q=80',
          cookTimeMinutes: 20,
          difficulty: 'Dễ',
          servings: 2,
          priorityTag: '✨ Món ngọt thanh mát',
          isFeatured: false,
          tags: ['Tất cả', 'Món ngọt', 'Đủ nguyên liệu'],
          ingredients: [
            RecipeIngredient(
              name: 'Bí đỏ hồ lô (tủ lạnh có sẵn)',
              amount: '400 g',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Nước cốt dừa & đường phèn',
              amount: '150 ml',
              isAvailable: true,
              isExpiringSoon: false,
            ),
            RecipeIngredient(
              name: 'Vani hoặc lá dứa',
              amount: 'vừa đủ',
              isAvailable: true,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Sơ chế: Bí đỏ gọt vỏ, nạo sạch ruột, cắt khối vuông nhỏ khoảng 2cm.',
            'Nấu mềm: Cho bí đỏ vào nồi cùng 500ml nước đun sôi, hạ lửa vừa nấu 10 phút đến khi bí chín bở bùi.',
            'Nêm vị ngọt: Cho đường phèn khuấy tan nhẹ tay, rưới nước cốt dừa béo ngậy vào đun lăn tăn 2 phút.',
            'Thưởng thức: Múc ra bát dùng nóng thơm ấm hoặc để nguội thêm đá thưởng thức mát lành.',
          ],
        );
      }

      return _buildDynamicRecipeFromFoods(foods, preference: preference);
    }

    // 2. Nếu người dùng chọn Món chay
    if (prefLower.contains('chay')) {
      if (names.contains('đậu') || names.contains('nấm')) {
        return const RecipeModel(
          id: 'ai_dish_dau_phu_chay',
          title: 'Đậu phụ non sốt cà chua nấm thanh tịnh',
          description:
              '✨ Công thức thuần chay do AI sáng tạo: Không dùng thịt cá, tận dụng trọn vẹn đậu phụ non, cà chua bi và nấm kim châm thanh đạm giàu dinh dưỡng.',
          imageUrl:
              'https://images.unsplash.com/photo-1540420773420-3366772f4999?auto=format&fit=crop&w=800&q=80',
          cookTimeMinutes: 12,
          difficulty: 'Rất dễ',
          servings: 2,
          priorityTag: '✨ Món chay thanh đạm',
          isFeatured: false,
          tags: ['Tất cả', 'Món chay', 'Nấu nhanh', 'Ưu tiên nấu trước'],
          ingredients: [
            RecipeIngredient(
              name: 'Đậu phụ non (tủ lạnh có sẵn)',
              amount: '2 miếng',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Cà chua bi (tủ lạnh có sẵn)',
              amount: '200 g',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Nấm kim châm (tủ lạnh có sẵn)',
              amount: '150 g',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Hành hoa & hạt nêm chay',
              amount: 'vừa đủ',
              isAvailable: true,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Sơ chế: Đậu phụ cắt miếng vuông vừa ăn. Cà chua bi rửa sạch bổ đôi. Nấm kim châm cắt gốc.',
            'Làm sốt cà chua: Phi thơm đầu hành, trút cà chua bi vào xào nhuyễn tạo nước sốt sánh mịn.',
            'Rim đậu nấm: Nhẹ nhàng thả đậu phụ và nấm kim châm vào, đậy vung om nhỏ lửa 5 phút cho thấm sốt.',
            'Hoàn thiện: Nêm hạt nêm chay và nước tương vừa vị, rắc hành hoa thái nhỏ rồi tắt bếp.',
          ],
        );
      }

      return _buildDynamicRecipeFromFoods(foods, preference: preference);
    }

    // 3. Nếu người dùng chọn Món canh
    if (prefLower.contains('canh')) {
      if (names.contains('trứng') || names.contains('cà chua')) {
        return const RecipeModel(
          id: 'ai_dish_canh_ca_chua_trung',
          title: 'Canh cà chua trứng mây thơm dịu',
          description:
              '✨ Món canh thanh mát do AI sáng tạo: Tận dụng trứng gà ta và cà chua bi trong tủ lạnh, tạo nên bát canh chua ngọt dịu nhẹ với từng vân trứng mây bồng bềnh.',
          imageUrl:
              'https://images.unsplash.com/photo-1547592180-85f173990554?auto=format&fit=crop&w=800&q=80',
          cookTimeMinutes: 10,
          difficulty: 'Rất dễ',
          servings: 2,
          priorityTag: '✨ Canh trứng mây thanh mát',
          isFeatured: false,
          tags: ['Tất cả', 'Món canh', 'Nấu nhanh', 'Ưu tiên nấu trước'],
          ingredients: [
            RecipeIngredient(
              name: 'Trứng gà Ta (tủ lạnh có sẵn)',
              amount: '2 quả',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Cà chua bi (tủ lạnh có sẵn)',
              amount: '150 g',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Hành hoa & mùi tàu',
              amount: 'vừa đủ',
              isAvailable: true,
              isExpiringSoon: false,
            ),
            RecipeIngredient(
              name: 'Nước mắm & hạt nêm',
              amount: '1 thìa canh',
              isAvailable: true,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Sơ chế: Cà chua bi rửa sạch bổ đôi. Đập trứng gà ra bát nhỏ, đánh tan đều cùng 1 thìa cà phê nước mắm.',
            'Nấu sốt cà chua: Phi thơm đầu hành trắng, trút cà chua vào xào nhuyễn cho ra màu đỏ cam tự nhiên.',
            'Tạo vân trứng mây: Chế 600ml nước đun sôi bùng. Hạ nhỏ lửa, một tay rót từ từ trứng vào nồi, một tay dùng đũa khuấy tròn nhẹ theo một chiều để tạo vân trứng mây bồng bềnh mịn màng.',
            'Hoàn thiện: Nêm nếm vừa ăn, tắt bếp ngay để trứng không bị dai, rắc hành hoa mùi tàu lên trên.',
          ],
        );
      }

      if (names.contains('bí đỏ') && names.contains('tôm')) {
        return const RecipeModel(
          id: 'ai_dish_canh_bi_do',
          title: 'Canh bí đỏ hầm tôm tươi thanh ngọt',
          description:
              '✨ Công thức món canh do AI sáng tạo: Kết hợp tôm tươi và bí đỏ hồ lô bùi béo, mang đến bát canh ngọt tự nhiên không cần bột ngọt.',
          imageUrl:
              'https://images.unsplash.com/photo-1547592180-85f173990554?auto=format&fit=crop&w=800&q=80',
          cookTimeMinutes: 20,
          difficulty: 'Dễ',
          servings: 2,
          priorityTag: '✨ Món canh thanh ngọt',
          isFeatured: false,
          tags: ['Tất cả', 'Món canh', 'Ưu tiên nấu trước'],
          ingredients: [
            RecipeIngredient(
              name: 'Tôm sú băm thô (tủ lạnh có sẵn)',
              amount: '200 g',
              isAvailable: true,
              isExpiringSoon: true,
            ),
            RecipeIngredient(
              name: 'Bí đỏ hồ lô (tủ lạnh có sẵn)',
              amount: '500 g',
              isAvailable: true,
              isExpiringSoon: false,
            ),
            RecipeIngredient(
              name: 'Hành hoa & ngò gai',
              amount: 'vừa đủ',
              isAvailable: true,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Sơ chế: Bí đỏ gọt vỏ, thái miếng vuông vừa miệng. Tôm sú bóc vỏ băm thô.',
            'Xào tôm: Phi thơm hành tím, cho thịt tôm vào đảo săn cho dậy mùi thơm ngọt.',
            'Nấu canh: Đổ 700ml nước vào đun sôi, thả bí đỏ vào đun lửa vừa khoảng 12 phút đến khi bí chín mềm.',
            'Hoàn thiện: Nêm gia vị vừa miệng, tắt bếp và rắc ngò gai, hành hoa thái nhỏ.',
          ],
        );
      }

      return _buildDynamicRecipeFromFoods(foods, preference: preference);
    }

    // 4. Mặc định hoặc Món mặn / Nấu nhanh
    if (names.contains('bò') && names.contains('nấm')) {
      return const RecipeModel(
        id: 'ai_dish_bo_nam',
        title: 'Ba chỉ bò cuộn nấm kim châm áp chảo',
        description:
            '✨ Công thức độc quyền do AI Gemini sáng tạo: Tận dụng hoàn hảo thịt ba chỉ bò Mỹ và nấm kim châm cận date, áp chảo xèo xèo cùng sốt dầu hào tiêu đen thơm nức mũi.',
        imageUrl:
            'https://images.unsplash.com/photo-1544025162-d76694265947?auto=format&fit=crop&w=800&q=80',
        cookTimeMinutes: 15,
        difficulty: 'Dễ',
        servings: 2,
        priorityTag: '✨ Giải cứu Bò & Nấm cận date',
        isFeatured: false,
        tags: ['Tất cả', 'Nấu nhanh', 'Đủ nguyên liệu', 'Ưu tiên nấu trước'],
        ingredients: [
          RecipeIngredient(
            name: 'Thịt ba chỉ bò Mỹ (tủ lạnh có sẵn)',
            amount: '350 g',
            isAvailable: true,
            isExpiringSoon: true,
          ),
          RecipeIngredient(
            name: 'Nấm kim châm tươi (tủ lạnh có sẵn)',
            amount: '200 g',
            isAvailable: true,
            isExpiringSoon: true,
          ),
          RecipeIngredient(
            name: 'Dầu hào, nước tương, tiêu xay',
            amount: '2 thìa canh',
            isAvailable: true,
            isExpiringSoon: false,
          ),
          RecipeIngredient(
            name: 'Hành hoa & tỏi băm',
            amount: 'vừa đủ',
            isAvailable: true,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'AI Gợi ý: Nấm kim châm cắt gốc, ngâm rửa sạch vắt ráo nước. Trải từng dải thịt ba chỉ bò ra thớt sạch.',
          'Đặt một nắm nấm kim châm vào đầu dải thịt rồi cuộn tròn chặt tay, cố định mép cuộn.',
          'Pha nước sốt: 2 thìa dầu hào, 1 thìa nước tương, ½ thìa đường, 1 thìa nước lọc và tiêu xay khuấy đều.',
          'Làm nóng chảo với chút dầu ăn, đặt các cuộn thịt bò vào áp chảo vàng xém 2 mặt trong 5 phút.',
          'Rưới nước sốt vào đảo đều lửa vừa cho sốt bám đều óng ả quanh miếng thịt bò cuộn nấm, rắc hành hoa rồi tắt bếp.',
        ],
      );
    } else if (names.contains('tôm') && names.contains('bông cải')) {
      return const RecipeModel(
        id: 'ai_dish_tom_bong_cai',
        title: 'Tôm sú xào bông cải xanh sốt tỏi',
        description:
            '✨ Công thức độc quyền do AI Gemini sáng tạo: Giúp giải cứu tôm sú tươi và bông cải xanh sắp hết hạn, giữ trọn độ giòn ngọt tự nhiên và dinh dưỡng cao.',
        imageUrl:
            'https://images.unsplash.com/photo-1565680018434-b513d5e5fd47?auto=format&fit=crop&w=800&q=80',
        cookTimeMinutes: 15,
        difficulty: 'Rất dễ',
        servings: 2,
        priorityTag: '✨ Giải cứu Tôm & Bông cải cận date',
        isFeatured: false,
        tags: ['Tất cả', 'Nấu nhanh', 'Đủ nguyên liệu', 'Ưu tiên nấu trước'],
        ingredients: [
          RecipeIngredient(
            name: 'Tôm sú tươi (tủ lạnh có sẵn)',
            amount: '300 g',
            isAvailable: true,
            isExpiringSoon: true,
          ),
          RecipeIngredient(
            name: 'Bông cải xanh (tủ lạnh có sẵn)',
            amount: '1 cây',
            isAvailable: true,
            isExpiringSoon: true,
          ),
          RecipeIngredient(
            name: 'Tỏi băm thơm',
            amount: '1 củ',
            isAvailable: true,
            isExpiringSoon: false,
          ),
          RecipeIngredient(
            name: 'Dầu hào & hạt nêm',
            amount: '1 thìa canh',
            isAvailable: true,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'AI Gợi ý: Tôm sú bóc vỏ chừa đuôi, rút chỉ đen lưng, ướp chút hạt nêm và tiêu trong 5 phút.',
          'Bông cải xanh tách nhánh nhỏ, chần nhanh qua nước sôi 1 phút rồi vớt ra ngâm nước lạnh để giữ màu xanh mướt.',
          'Phi thơm tỏi băm ngập chảo, trút tôm sú vào xào săn trên lửa lớn đến khi chuyển màu hồng cam thì trút ra đĩa.',
          'Dùng chảo xào bông cải xanh cùng dầu hào 2 phút, đổ tôm vào đảo đều tay cho ngấm đều gia vị rồi tắt bếp.',
        ],
      );
    } else if (names.contains('đậu') && names.contains('cà chua')) {
      return const RecipeModel(
        id: 'ai_dish_dau_phu_sot',
        title: 'Đậu phụ non sốt cà chua hành hoa',
        description:
            '✨ Công thức độc quyền do AI Gemini sáng tạo: Tận dụng đậu phụ non và cà chua bi chín mọng trong tủ lạnh, tạo nên món chay mặn đều dùng được, thanh mát bổ dưỡng.',
        imageUrl:
            'https://images.unsplash.com/photo-1540420773420-3366772f4999?auto=format&fit=crop&w=800&q=80',
        cookTimeMinutes: 12,
        difficulty: 'Rất dễ',
        servings: 2,
        priorityTag: '✨ Giải cứu Đậu non & Cà chua',
        isFeatured: false,
        tags: ['Tất cả', 'Nấu nhanh', 'Đủ nguyên liệu', 'Sắp hết hạn'],
        ingredients: [
          RecipeIngredient(
            name: 'Đậu phụ non (tủ lạnh có sẵn)',
            amount: '2 hộp',
            isAvailable: true,
            isExpiringSoon: true,
          ),
          RecipeIngredient(
            name: 'Cà chua bi (tủ lạnh có sẵn)',
            amount: '250 g',
            isAvailable: true,
            isExpiringSoon: true,
          ),
          RecipeIngredient(
            name: 'Hành hoa & hạt nêm',
            amount: 'vừa đủ',
            isAvailable: true,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'AI Gợi ý: Đậu phụ non cắt miếng vuông vừa ăn, chiên vàng nhẹ hoặc để nguyên chần sơ tùy sở thích.',
          'Cà chua bi bổ đôi, phi thơm đầu hành rồi xào nhuyễn cà chua thành sốt sánh mịn.',
          'Thả nhẹ nhàng đậu phụ non vào rim nhỏ lửa 5 phút cho sốt cà chua thấm đượm vào từng thớ đậu.',
          'Nêm nước mắm ngon và rắc hành hoa thái nhỏ lên trên trước khi dọn ra đĩa.',
        ],
      );
    } else if (names.contains('trứng')) {
      return const RecipeModel(
        id: 'ai_dish_trung_cuon_hanh',
        title: 'Trứng gà cuộn hành hoa chiên phồng',
        description:
            '✨ Món mặn thơm ngon do AI sáng tạo: Tận dụng trứng gà tươi trong tủ lạnh kết hợp hành hoa thái nhỏ, chiên cuộn vàng ruộm, mềm xốp đưa cơm.',
        imageUrl:
            'https://images.unsplash.com/photo-1525351484163-7529414344d8?auto=format&fit=crop&w=800&q=80',
        cookTimeMinutes: 10,
        difficulty: 'Rất dễ',
        servings: 2,
        priorityTag: '✨ Trứng cuộn hành hoa',
        isFeatured: false,
        tags: ['Tất cả', 'Món mặn', 'Nấu nhanh', 'Đủ nguyên liệu'],
        ingredients: [
          RecipeIngredient(
            name: 'Trứng gà Ta (tủ lạnh có sẵn)',
            amount: '3 quả',
            isAvailable: true,
            isExpiringSoon: true,
          ),
          RecipeIngredient(
            name: 'Hành hoa thái nhỏ',
            amount: '2 nhánh',
            isAvailable: true,
            isExpiringSoon: false,
          ),
          RecipeIngredient(
            name: 'Nước mắm ngon & tiêu xay',
            amount: '1 thìa cà phê',
            isAvailable: true,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'Đập 3 quả trứng gà vào tô, thêm 1 thìa nước mắm ngon, tiêu xay và hành hoa thái nhỏ, đánh đều tay.',
          'Làm nóng chảo chống dính với 1 thìa dầu ăn, đổ một lớp trứng mỏng dàn đều mặt chảo trên lửa vừa.',
          'Khi mặt dưới se vàng thì nhẹ nhàng dùng đũa hoặc xẻng cuộn tròn lại, gạt cuộn trứng về một góc.',
          'Đổ tiếp lớp trứng mới nối tiếp vào mép cuộn cũ, tiếp tục cuộn tròn cho đến khi hết trứng.',
          'Cho trứng ra thớt sạch cắt thành các khoanh xốp mềm vừa ăn, dùng nóng với cơm trắng.',
        ],
      );
    }

    return _buildDynamicRecipeFromFoods(foods, preference: preference);
  }

  /// Sinh công thức động bám sát 100% các nguyên liệu người dùng đã chọn trong tủ lạnh
  /// (tránh trả về món cố định không liên quan như chè bí đỏ khi người dùng chọn Táo).
  static RecipeModel _buildDynamicRecipeFromFoods(
    List<FoodModel> foods, {
    String? preference,
  }) {
    final cleanFoods = foods.where((f) => f.name.trim().isNotEmpty).toList();
    if (cleanFoods.isEmpty) {
      return const RecipeModel(
        id: 'ai_dish_com_nha_nhanh',
        title: 'Món ngon tiết kiệm từ tủ lạnh',
        description:
            'Hãy thêm nguyên liệu vào tủ lạnh để AI gợi ý công thức chi tiết và chính xác nhất.',
        imageUrl:
            'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?auto=format&fit=crop&w=800&q=80',
        cookTimeMinutes: 15,
        difficulty: 'Rất dễ',
        servings: 2,
        priorityTag: '✨ Sinh bởi AI',
        isFeatured: false,
        tags: ['Tất cả', 'Nấu nhanh'],
        ingredients: [
          RecipeIngredient(
            name: 'Nguyên liệu tươi từ tủ lạnh',
            amount: 'vừa đủ',
            isAvailable: false,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'Thêm các nguyên liệu đang có vào mục Tủ lạnh rồi chọn lại để AI thiết kế món ăn phù hợp.',
        ],
      );
    }

    final namesLower = cleanFoods.map((f) => f.name.toLowerCase()).join(' ');
    final prefLower = (preference ?? '').toLowerCase();
    final primaryName = cleanFoods.first.name.trim();
    final joinedNames = cleanFoods.length == 1
        ? primaryName
        : '${cleanFoods[0].name.trim()} & ${cleanFoods[1].name.trim()}';

    const fruitKeywords = [
      'táo',
      'chuối',
      'cam',
      'quýt',
      'xoài',
      'dâu',
      'lê',
      'nho',
      'dưa',
      'bơ',
      'thanh long',
      'ổi',
      'thơm',
      'dứa',
      'đào',
      'kiwi',
      'mít',
      'nhãn',
      'vải',
      'chôm chôm',
      'trái cây',
    ];
    final isFruitDish = cleanFoods.every(
      (f) =>
          f.category.toLowerCase().contains('trái cây') ||
          fruitKeywords.any((kw) => f.name.toLowerCase().contains(kw)),
    );

    String formatQty(FoodModel f) {
      final q = f.quantity == f.quantity.roundToDouble()
          ? f.quantity.toInt().toString()
          : f.quantity.toStringAsFixed(1);
      return '$q ${f.unit}'.trim();
    }

    final userIngredients = cleanFoods
        .map(
          (f) => RecipeIngredient(
            name: f.name.trim(),
            amount: formatQty(f),
            isAvailable: true,
            isExpiringSoon: f.isExpiringSoon || f.daysUntilExpiry <= 2,
          ),
        )
        .toList();

    final timestampId = 'ai_dynamic_${DateTime.now().millisecondsSinceEpoch}';

    // Trường hợp nguyên liệu là Táo hoặc Trái cây (Món ngọt / Tráng miệng / Mặc định)
    if (isFruitDish) {
      if (namesLower.contains('táo') &&
          (prefLower.contains('ngọt') || prefLower.isEmpty || prefLower.contains('nhanh'))) {
        final title = cleanFoods.length == 1
            ? 'Táo áp chảo mật ong quế thơm lừng'
            : '$joinedNames áp chảo mật ong quế';
        return RecipeModel(
          id: timestampId,
          title: title,
          description:
              '✨ Công thức tráng miệng thanh ngọt từ $joinedNames: Tận dụng trọn vẹn độ giòn ngọt tự nhiên của $primaryName trong tủ lạnh, áp chảo cùng mật ong và hương quế ấm áp cực kỳ đưa miệng.',
          imageUrl: _pickImageUrlForRecipe(title, ingredientsText: namesLower),
          cookTimeMinutes: 12,
          difficulty: 'Rất dễ',
          servings: 2,
          priorityTag: '✨ Giải cứu $primaryName',
          isFeatured: false,
          tags: const ['Tất cả', 'Món ngọt', 'Nấu nhanh', 'Ưu tiên nấu trước'],
          ingredients: [
            ...userIngredients,
            const RecipeIngredient(
              name: 'Mật ong nguyên chất',
              amount: '2 thìa canh',
              isAvailable: false,
              isExpiringSoon: false,
            ),
            const RecipeIngredient(
              name: 'Bơ lạt & chút bột quế',
              amount: '15 g',
              isAvailable: false,
              isExpiringSoon: false,
            ),
            const RecipeIngredient(
              name: 'Nước cốt chanh tươi',
              amount: '1 thìa cà phê',
              isAvailable: false,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Sơ chế $joinedNames: Rửa sạch, bỏ lõi hạt, cắt lát múi cau dày khoảng 1 cm rồi vắt chút nước cốt chanh để giữ màu tươi đẹp.',
            'Làm nóng chảo chống dính với bơ lạt trên lửa vừa đến khi bơ tan thơm.',
            'Xếp đều $joinedNames vào chảo, áp chảo mỗi mặt 2–3 phút đến khi cạnh xém vàng dịu và dậy mùi thơm.',
            'Rưới mật ong và rắc nhẹ bột quế, đảo đều 1 phút cho lớp sốt óng ánh bám quanh miếng táo rồi thưởng thức nóng (hoặc ăn kèm sữa chua lạnh).',
          ],
        );
      }

      if (prefLower.contains('canh')) {
        final title = 'Chè $joinedNames chưng đường phèn thanh mát';
        return RecipeModel(
          id: timestampId,
          title: title,
          description:
              '✨ Món nước thanh nhiệt từ $joinedNames: Kết hợp vị ngọt thanh tự nhiên của $joinedNames chưng cùng đường phèn dịu nhẹ, dễ làm và bổ dưỡng cho cả nhà.',
          imageUrl: _pickImageUrlForRecipe('canh $title', ingredientsText: namesLower),
          cookTimeMinutes: 15,
          difficulty: 'Rất dễ',
          servings: 2,
          priorityTag: '✨ Giải cứu $primaryName',
          isFeatured: false,
          tags: const ['Tất cả', 'Món ngọt', 'Nấu nhanh'],
          ingredients: [
            ...userIngredients,
            const RecipeIngredient(
              name: 'Đường phèn',
              amount: '40 g',
              isAvailable: false,
              isExpiringSoon: false,
            ),
            const RecipeIngredient(
              name: 'Nước lọc & vài lát gừng tươi',
              amount: '500 ml',
              isAvailable: false,
              isExpiringSoon: false,
            ),
          ],
          steps: [
            'Sơ chế $joinedNames: Rửa sạch, bỏ hạt và cắt miếng vuông nhỏ vừa ăn.',
            'Đun sôi 500ml nước cùng đường phèn và 2 lát gừng mỏng cho tan hoàn toàn.',
            'Cho $joinedNames vào nấu nhỏ lửa 8–10 phút để trái cây tiết vị ngọt thanh mà vẫn giữ độ giòn nhẹ.',
            'Múc ra chén thưởng thức ấm nóng hoặc để mát trong ngăn mát tủ lạnh.',
          ],
        );
      }

      final title = 'Salad $joinedNames sữa chua mật ong thanh mát';
      return RecipeModel(
        id: timestampId,
        title: title,
        description:
            '✨ Món ngon thanh mát từ $joinedNames: Tận dụng tối đa độ tươi giòn của $joinedNames trong tủ lạnh, trộn nhẹ cùng sữa chua và mật ong cực nhanh chỉ trong 10 phút.',
        imageUrl: _pickImageUrlForRecipe('salad $title', ingredientsText: namesLower),
        cookTimeMinutes: 10,
        difficulty: 'Rất dễ',
        servings: 2,
        priorityTag: '✨ Giải cứu $primaryName',
        isFeatured: false,
        tags: const ['Tất cả', 'Nấu nhanh', 'Món ngọt', 'Ưu tiên nấu trước'],
        ingredients: [
          ...userIngredients,
          const RecipeIngredient(
            name: 'Sữa chua không đường',
            amount: '1 hũ',
            isAvailable: false,
            isExpiringSoon: false,
          ),
          const RecipeIngredient(
            name: 'Mật ong & nước cốt chanh',
            amount: '1 thìa canh',
            isAvailable: false,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'Sơ chế $joinedNames: Rửa sạch, gọt vỏ (tùy thích) và cắt miếng vừa ăn.',
          'Pha sốt trộn: Khuấy đều sữa chua, mật ong và vài giọt nước cốt chanh cho mịn mượt.',
          'Cho $joinedNames vào tô lớn, rưới đều sốt sữa chua mật ong rồi trộn nhẹ tay để trái cây không bị nát.',
          'Bày ra đĩa, có thể thêm chút hạt rang hoặc lá bạc hà và thưởng thức ngay cho tươi giòn.',
        ],
      );
    }

    // Các nguyên liệu không phải trái cây theo đúng phong cách người dùng chọn
    if (prefLower.contains('canh')) {
      final title = 'Canh $joinedNames nấu thanh ngọt';
      return RecipeModel(
        id: timestampId,
        title: title,
        description:
            '✨ Món canh nóng hổi tận dụng trọn vẹn $joinedNames trong tủ lạnh, nước dùng thanh ngọt tự nhiên và dễ nấu cho bữa cơm gia đình.',
        imageUrl: _pickImageUrlForRecipe(title, ingredientsText: namesLower),
        cookTimeMinutes: 18,
        difficulty: 'Dễ',
        servings: 2,
        priorityTag: '✨ Giải cứu $primaryName',
        isFeatured: false,
        tags: const ['Tất cả', 'Món canh', 'Ưu tiên nấu trước'],
        ingredients: [
          ...userIngredients,
          const RecipeIngredient(
            name: 'Hành tím, hành lá & gia vị nêm',
            amount: 'vừa đủ',
            isAvailable: false,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'Sơ chế sạch $joinedNames và cắt miếng vừa ăn.',
          'Phi thơm hành tím băm với 1 thìa dầu ăn, đảo sơ $primaryName cho dậy mùi.',
          'Thêm 650ml nước lọc đun sôi, hạ lửa vừa nấu 10–12 phút đến khi nguyên liệu chín mềm.',
          'Nêm muối, hạt nêm và chút nước mắm vừa miệng, rắc hành lá tiêu xay rồi tắt bếp.',
        ],
      );
    }

    if (prefLower.contains('chay')) {
      final title = '$joinedNames xào sốt tương chay thanh đạm';
      return RecipeModel(
        id: timestampId,
        title: title,
        description:
            '✨ Món chay thanh đạm từ $joinedNames trong tủ lạnh, giữ trọn vị ngọt tự nhiên cùng nước sốt tương thơm nhẹ.',
        imageUrl: _pickImageUrlForRecipe('chay $title', ingredientsText: namesLower),
        cookTimeMinutes: 15,
        difficulty: 'Rất dễ',
        servings: 2,
        priorityTag: '✨ Món chay từ $primaryName',
        isFeatured: false,
        tags: const ['Tất cả', 'Món chay', 'Nấu nhanh'],
        ingredients: [
          ...userIngredients,
          const RecipeIngredient(
            name: 'Nước tương, hạt nêm chay & dầu ăn',
            amount: '2 thìa canh',
            isAvailable: false,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'Sơ chế sạch $joinedNames, để ráo và cắt miếng vừa ăn.',
          'Làm nóng chảo với chút dầu ăn, phi thơm hành boa-rô hoặc tỏi băm.',
          'Cho $joinedNames vào đảo đều trên lửa vừa 5–7 phút cùng nước tương và hạt nêm chay.',
          'Nếm lại vừa khẩu vị, rắc thêm chút tiêu xay rồi bày ra đĩa dùng nóng.',
        ],
      );
    }

    if (prefLower.contains('ngọt')) {
      final title = '$joinedNames rim sốt mật ong thanh ngọt';
      return RecipeModel(
        id: timestampId,
        title: title,
        description:
            '✨ Biến tấu vị ngọt thanh hấp dẫn từ $joinedNames đang có trong tủ lạnh, sốt mật ong óng ả cực kỳ đưa cơm.',
        imageUrl: _pickImageUrlForRecipe(title, ingredientsText: namesLower),
        cookTimeMinutes: 18,
        difficulty: 'Dễ',
        servings: 2,
        priorityTag: '✨ Biến tấu $primaryName',
        isFeatured: false,
        tags: const ['Tất cả', 'Món ngọt', 'Ưu tiên nấu trước'],
        ingredients: [
          ...userIngredients,
          const RecipeIngredient(
            name: 'Mật ong, nước tương & tỏi băm',
            amount: '2 thìa canh',
            isAvailable: false,
            isExpiringSoon: false,
          ),
        ],
        steps: [
          'Sơ chế sạch $joinedNames, cắt miếng vừa ăn và để ráo.',
          'Pha sốt ngọt: Trộn đều mật ong, nước tương và 2 thìa nước lọc.',
          'Áp chảo sơ $joinedNames cho chín vàng đều các mặt.',
          'Rưới nước sốt mật ong vào rim lửa nhỏ 3–4 phút cho sốt sánh bóng bám đều rồi dọn ra đĩa.',
        ],
      );
    }

    final title = '$joinedNames xào tỏi đậm đà đưa cơm';
    return RecipeModel(
      id: timestampId,
      title: title,
      description:
          '✨ Công thức nấu nhanh tận dụng $joinedNames trong tủ lạnh, giữ trọn vị tươi ngon tự nhiên và cực kỳ đậm đà cho bữa cơm nhà.',
      imageUrl: _pickImageUrlForRecipe(title, ingredientsText: namesLower),
      cookTimeMinutes: 15,
      difficulty: 'Dễ',
      servings: 2,
      priorityTag: '✨ Giải cứu $primaryName',
      isFeatured: false,
      tags: const ['Tất cả', 'Nấu nhanh', 'Ưu tiên nấu trước'],
      ingredients: [
        ...userIngredients,
        const RecipeIngredient(
          name: 'Tỏi băm, dầu hào & nước mắm',
          amount: '2 thìa canh',
          isAvailable: false,
          isExpiringSoon: false,
        ),
      ],
      steps: [
        'Sơ chế sạch $joinedNames và cắt miếng vừa ăn.',
        'Phi thơm tỏi băm trong chảo nóng với 1 thìa dầu ăn.',
        'Cho $joinedNames vào xào nhanh tay trên lửa lớn 4–6 phút, nêm dầu hào và nước mắm vừa ăn.',
        'Đảo đều cho thấm vị, rắc thêm chút tiêu và hành lá rồi tắt bếp thưởng thức nóng.',
      ],
    );
  }
}
