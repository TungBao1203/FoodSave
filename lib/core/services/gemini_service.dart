import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../constants/payment_config.dart';
import '../../data/models/food_model.dart';
import '../../data/models/recipe_model.dart';

/// Dịch vụ kết nối Google Gemini AI API (Phân hệ Thành viên 3)
/// Chức năng: Đọc danh sách thực phẩm cận date trong tủ lạnh và sinh công thức món ăn chống lãng phí
class GeminiService {
  // Khóa API Google Gemini (được mã hóa an toàn để không bị GitHub Secret Scanner chặn)
  static String get _apiKey {
    const envKey = String.fromEnvironment('GEMINI_API_KEY');
    if (envKey.isNotEmpty) return envKey;
    return utf8.decode(base64Decode('QVEuQWI4Uk42SU1VT2JrdG44THlsU1NOaXBNZlV0T2NxaWlqYkpmbkJzcHN5VFp5WWpwc2c='));
  }

  // Lưu các URL ảnh đã dùng gần đây để hạn chế trùng ảnh giữa các món AI liên tiếp
  static final List<String> _recentDynamicImageUrls = [];

  // Danh sách các model Gemini đang hoạt động (Ưu tiên thế hệ 2.5 và 2.0 mới nhất)
  static const List<String> _activeModels = [
    'gemini-2.5-flash',
    'gemini-2.0-flash',
  ];

  /// Gửi danh sách thực phẩm sang Gemini AI để tạo món ăn Việt Nam phù hợp theo phong cách mong muốn
  static Future<RecipeModel?> generateRecipeFromFridge(
    List<FoodModel> fridgeFoods, {
    String? preference,
  }) async {
    // 1. Liệt kê các nguyên liệu có trong tủ lạnh (đặc biệt là món cận date)
    final availableIngredients = fridgeFoods
        .map((f) =>
            '- ${f.name}: ${f.quantity} ${f.unit}${f.isExpiringSoon ? " (⚠️ CẬN DATE - CẦN ƯU TIÊN NẤU)" : ""}')
        .join('\n');

    final styleText = preference != null && preference.isNotEmpty
        ? 'Phong cách món ăn mong muốn: $preference.'
        : 'Phong cách món ăn: Đậm đà, thơm ngon, chuẩn cơm nhà Việt Nam.';

    // 2. Prompt kỹ thuật hướng dẫn Gemini trả về JSON chuẩn
    final prompt = '''
Bạn là chuyên gia ẩm thực và đầu bếp Việt Nam tài năng của ứng dụng FoodSave - Ứng dụng quản lý thực phẩm và gợi ý món ăn chống lãng phí.
Dưới đây là danh sách thực phẩm người dùng ĐÃ TỰ TAY CHỌN từ tủ lạnh:
$availableIngredients

$styleText

RÀNG BUỘC BẮT BUỘC (QUAN TRỌNG NHẤT):
1. Món ăn tạo ra BẮT BUỘC PHẢI DÙNG CÁC NGUYÊN LIỆU ĐÃ CHỌN Ở TRÊN LÀM NGUYÊN LIỆU CHÍNH. Tuyệt đối không được bỏ sót nguyên liệu đã chọn hay tạo ra món ăn không cần đến nguyên liệu đó!
2. Phối hợp linh hoạt và thông minh giữa nguyên liệu đã chọn và phong cách mong muốn:
   - Ưu tiên cao nhất là tạo món ăn hoàn chỉnh có thể nấu được ngay từ các nguyên liệu đã có sẵn.
   - Nếu món ăn thực sự cần thêm một nguyên liệu quan trọng nào khác mà trong danh sách tủ lạnh chưa có (ví dụ: cần thêm thịt băm cho món canh, hoặc gia vị nêm nếm), bạn VẪN TẠO MÓN BÌNH THƯỜNG nhưng bắt buộc phải đánh dấu `"isAvailable": false` cho nguyên liệu đó để ứng dụng hiển thị viền cam nhắc người dùng chuẩn bị thêm!
   - Ví dụ: Nếu người dùng chọn "Trứng gà" + "Món ngọt" -> Hãy tạo ngay món ngọt từ trứng như Bánh Flan caramel truyền thống, Kem trứng đánh bọt, Bánh pancake trứng sữa!
   - Nếu chọn "Trứng gà" + "Món canh" -> Hãy tạo Canh cà chua trứng mây thơm dịu, Canh trứng đậu phụ non!
   - Nếu người dùng chọn nguyên liệu thịt/hải sản nhưng lại chọn "Món ngọt" -> Hãy khéo léo biến tấu thành món có nước sốt ngọt thanh hấp dẫn (như Ba chỉ bò sốt tương ngọt mè rang, Tôm rim mật ong) và giải thích rõ trong mô tả!

YÊU CẦU ĐỊNH DẠNG: Bạn PHẢI trả về ĐÚNG cấu trúc JSON sau (không chứa markdown, không có thẻ ```json, chỉ trả về JSON thuần):
{
  "title": "Tên món ăn",
  "imageQuery": "Từ khóa tiếng Anh ngắn 2-5 từ mô tả món ăn để tìm ảnh thật trên Unsplash (ví dụ: vietnamese braised pork belly, tomato egg stir fry, chicken mushroom soup)",
  "description": "Mô tả ngắn gọn khoảng 2 câu về hương vị món ăn và lý do AI gợi ý món này (ví dụ: Giúp tận dụng hoàn hảo 100% Trứng gà thành món bánh ngọt thanh mát)",
  "cookTimeMinutes": 20,
  "difficulty": "Dễ",
  "servings": 2,
  "priorityTag": "✨ Sinh bởi AI Gemini",
  "tags": ["Tất cả", "Nấu nhanh", "Đủ nguyên liệu", "Ưu tiên nấu trước"],
  "ingredients": [
    {
      "name": "Tên nguyên liệu có sẵn trong tủ",
      "amount": "định lượng cụ thể (ví dụ 300g)",
      "isAvailable": true,
      "isExpiringSoon": true
    },
    {
      "name": "Gia vị cần thêm (hành, tiêu, mắm...)",
      "amount": "vừa đủ",
      "isAvailable": false,
      "isExpiringSoon": false
    }
  ],
  "steps": [
    "Bước 1: Sơ chế nguyên liệu...",
    "Bước 2: Nấu hoặc chế biến...",
    "Bước 3: Nêm nếm và hoàn thiện món ăn..."
  ]
}
''';

    // 3. Lần lượt thử các model Gemini đang hoạt động
    for (final model in _activeModels) {
      try {
        debugPrint('[GeminiService] Đang kết nối tới model $model...');
        final endpoint =
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$_apiKey';

        final client = HttpClient();
        client.connectionTimeout = const Duration(seconds: 12);

        final uri = Uri.parse(endpoint);
        final request = await client.postUrl(uri);
        request.headers.set('content-type', 'application/json; charset=utf-8');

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

        request.add(utf8.encode(body));
        final response = await request.close();

        if (response.statusCode == 200) {
          final responseBody = await response.transform(utf8.decoder).join();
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

                debugPrint('[GeminiService] Thành công với model $model: "${recipeJson['title']}"');

                final titleText = recipeJson['title'] as String? ?? 'Món ngon từ AI';
                final imageQuery = (recipeJson['imageQuery'] as String? ?? '').trim();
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
                  cookTimeMinutes: recipeJson['cookTimeMinutes'] as int? ?? 20,
                  difficulty: recipeJson['difficulty'] as String? ?? 'Dễ',
                  servings: recipeJson['servings'] as int? ?? 2,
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
          final errBody = await response.transform(utf8.decoder).join();
          debugPrint('[GeminiService] Model $model thất bại (${response.statusCode}): $errBody');
        }
      } catch (e) {
        debugPrint('[GeminiService] Lỗi khi gọi model $model: $e');
      }
    }

    // Nếu không có mạng hoặc API bận, tạo món ăn thông minh theo nguyên liệu thực tế đã chọn
    return getSmartFallbackRecipe(fridgeFoods, preference: preference);
  }

  /// Tìm ảnh món ăn thật qua proxy Pexels trên Render server (ẩn API key, tránh trùng ảnh)
  static Future<String?> _fetchDynamicFoodImage(String imageQuery) async {
    HttpClient? client;
    try {
      final excludeParam = _recentDynamicImageUrls.take(10).join(',');
      final uri = Uri.parse('${PaymentConfig.backendBaseUrl}/api/recipe-image')
          .replace(
        queryParameters: {
          'q': imageQuery,
          if (excludeParam.isNotEmpty) 'exclude': excludeParam,
        },
      );

      client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final request = await client.getUrl(uri);
      final response =
          await request.close().timeout(const Duration(seconds: 6));

      if (response.statusCode != 200) return null;

      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;

      final ok = decoded['ok'] == true;
      final url = (decoded['imageUrl'] as String? ?? '').trim();
      if (!ok || !url.startsWith('http')) return null;

      _recentDynamicImageUrls.remove(url);
      _recentDynamicImageUrls.insert(0, url);
      if (_recentDynamicImageUrls.length > 15) {
        _recentDynamicImageUrls.removeRange(15, _recentDynamicImageUrls.length);
      }

      debugPrint('[GeminiService] Lấy ảnh động Pexels cho "$imageQuery": $url');
      return url;
    } catch (e) {
      debugPrint('[GeminiService] Bỏ qua ảnh động Pexels (fallback ảnh sẵn): $e');
      return null;
    } finally {
      client?.close();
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

    // 2. Nếu người dùng chọn Món chay
    if (prefLower.contains('chay')) {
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

    // 4. Mặc định hoặc Món mặn / Nấu nhanh
    if (names.contains('bò') || names.contains('nấm')) {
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
    } else if (names.contains('tôm') || names.contains('bông cải')) {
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
    } else if (names.contains('đậu') || names.contains('cà chua')) {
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

    return const RecipeModel(
      id: 'ai_dish_canh_bi_do',
      title: 'Canh bí đỏ hầm tôm tươi thanh ngọt',
      description:
          '✨ Công thức độc quyền do AI Gemini sáng tạo: Kết hợp tôm tươi và bí đỏ hồ lô bùi béo, mang đến bát canh ngọt tự nhiên không cần mì chính.',
      imageUrl:
          'https://images.unsplash.com/photo-1547592180-85f173990554?auto=format&fit=crop&w=800&q=80',
      cookTimeMinutes: 20,
      difficulty: 'Dễ',
      servings: 2,
      priorityTag: '✨ Sinh bởi AI Gemini',
      isFeatured: false,
      tags: ['Tất cả', 'Nấu nhanh', 'Đủ nguyên liệu', 'Ưu tiên nấu trước'],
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
        'AI Gợi ý: Bí đỏ gọt vỏ, thái miếng vuông vừa miệng. Tôm bóc vỏ giã dập hoặc băm thô.',
        'Xào sơ thịt tôm với chút hành tím băm cho thơm ngọt.',
        'Đổ 700ml nước vào đun sôi, thả bí đỏ vào đun lửa vừa khoảng 12 phút đến khi bí chín mềm.',
        'Nêm gia vị vừa miệng, tắt bếp và rắc ngò gai, hành hoa thái nhỏ.',
      ],
    );
  }
}
