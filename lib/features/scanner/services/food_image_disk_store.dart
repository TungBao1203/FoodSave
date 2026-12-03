import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:path_provider/path_provider.dart';

/// Lưu ảnh gốc cục bộ trên thiết bị.
/// Không sử dụng Firebase Storage.
class FoodImageDiskStore {
  FoodImageDiskStore({
    Directory? testDirectory,
    String? testScope,
  })  : _testDirectory = testDirectory,
        _testScope = testScope;

  static final instance = FoodImageDiskStore();

  final Directory? _testDirectory;
  final String? _testScope;

  Future<Directory> _directory() async {
    final root = _testDirectory ?? await getApplicationSupportDirectory();

    final scope =
        _testScope ?? FirebaseAuth.instance.currentUser?.uid ?? 'guest';

    final safeScope = base64Url.encode(utf8.encode(scope)).replaceAll('=', '');

    final directory = Directory('${root.path}/foodsave_images/$safeScope');

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    return directory;
  }

  Future<File> _fileFor(String foodId) async {
    if (foodId.trim().isEmpty) {
      throw ArgumentError('Mã thực phẩm không hợp lệ.');
    }

    final directory = await _directory();

    final safeId = base64Url.encode(utf8.encode(foodId)).replaceAll('=', '');

    return File('${directory.path}/$safeId.bin');
  }

  Future<Uint8List?> baselineFor(String foodId) async {
    final file = await _fileFor(foodId);

    if (!await file.exists()) return null;

    return file.readAsBytes();
  }

  Future<bool> hasBaseline(String foodId) async {
    final file = await _fileFor(foodId);
    return file.exists();
  }

  Future<void> saveBaselineIfAbsent(
    String foodId,
    Uint8List imageBytes,
  ) async {
    if (imageBytes.isEmpty) {
      throw ArgumentError('Ảnh gốc không được rỗng.');
    }

    final file = await _fileFor(foodId);

    if (await file.exists()) return;

    final temporary = File('${file.path}.tmp');

    try {
      await temporary.writeAsBytes(
        imageBytes,
        flush: true,
      );
      if (!await file.exists()) {
        await temporary.rename(file.path);
      }
    } finally {
      if (await temporary.exists()) {
        await temporary.delete();
      }
    }
  }

  Future<Directory> _checkDirectory(
    String foodId,
    String checkId,
  ) async {
    if (foodId.trim().isEmpty || checkId.trim().isEmpty) {
      throw ArgumentError('Mã kiểm tra không hợp lệ.');
    }

    final root = await _directory();
    String safe(String value) =>
        base64Url.encode(utf8.encode(value)).replaceAll('=', '');

    final directory = Directory(
      '${root.path}/checks/${safe(foodId)}/${safe(checkId)}',
    );
    await directory.create(recursive: true);
    return directory;
  }

  Future<void> saveCheckImages(
    String foodId,
    String checkId,
    Uint8List before,
    Uint8List after,
  ) async {
    if (before.isEmpty || after.isEmpty) {
      throw ArgumentError('Cần đủ hai ảnh để lưu kiểm tra.');
    }

    final dir = await _checkDirectory(foodId, checkId);

    try {
      await File('${dir.path}/before.bin').writeAsBytes(before, flush: true);
      await File('${dir.path}/after.bin').writeAsBytes(after, flush: true);
    } catch (_) {
      await deleteCheckImages(foodId, checkId);
      rethrow;
    }
  }

  Future<Uint8List?> checkImage(
    String foodId,
    String checkId, {
    required bool before,
  }) async {
    final dir = await _checkDirectory(foodId, checkId);
    final name = before ? 'before.bin' : 'after.bin';
    final file = File('${dir.path}/$name');

    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  Future<void> deleteCheckImages(
    String foodId,
    String checkId,
  ) async {
    final dir = await _checkDirectory(foodId, checkId);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  Future<void> deleteBaseline(String foodId) async {
    final file = await _fileFor(foodId);

    if (await file.exists()) {
      await file.delete();
    }
  }
}
