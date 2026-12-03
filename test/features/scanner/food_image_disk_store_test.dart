import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:foodsave/features/scanner/services/food_image_disk_store.dart';

void main() {
  late Directory temporary;
  late FoodImageDiskStore store;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('foodsave_test_');

    store = FoodImageDiskStore(
      testDirectory: temporary,
      testScope: 'test-user',
    );
  });

  tearDown(() async {
    if (await temporary.exists()) {
      await temporary.delete(recursive: true);
    }
  });

  test('Lưu và đọc lại ảnh chính xác', () async {
    final image = Uint8List.fromList([1, 2, 3, 4]);

    await store.saveBaselineIfAbsent('food-1', image);

    expect(await store.baselineFor('food-1'), image);
    expect(await store.hasBaseline('food-1'), isTrue);
  });

  test('Ảnh vẫn còn sau khi tạo lại service', () async {
    final image = Uint8List.fromList([5, 6, 7]);

    await store.saveBaselineIfAbsent('food-2', image);

    final reopened = FoodImageDiskStore(
      testDirectory: temporary,
      testScope: 'test-user',
    );

    expect(await reopened.baselineFor('food-2'), image);
  });

  test('Không ghi đè ảnh gốc', () async {
    final first = Uint8List.fromList([1, 2]);
    final second = Uint8List.fromList([9, 9]);

    await store.saveBaselineIfAbsent('food-3', first);
    await store.saveBaselineIfAbsent('food-3', second);

    expect(await store.baselineFor('food-3'), first);
  });

  test('Xóa ảnh thành công', () async {
    await store.saveBaselineIfAbsent(
      'food-4',
      Uint8List.fromList([1]),
    );

    await store.deleteBaseline('food-4');

    expect(await store.hasBaseline('food-4'), isFalse);
    expect(await store.baselineFor('food-4'), isNull);
  });

  test('Không tìm thấy ảnh trả về null', () async {
    expect(await store.baselineFor('missing'), isNull);
  });

  test('Ảnh rỗng bị từ chối', () async {
    expect(
      () => store.saveBaselineIfAbsent(
        'food-5',
        Uint8List(0),
      ),
      throwsArgumentError,
    );
  });

  test('Hai tài khoản không dùng chung ảnh', () async {
    final other = FoodImageDiskStore(
      testDirectory: temporary,
      testScope: 'another-user',
    );

    await store.saveBaselineIfAbsent(
      'food-6',
      Uint8List.fromList([1, 2]),
    );

    expect(await other.baselineFor('food-6'), isNull);
  });
}
