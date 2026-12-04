import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../services/image_picker_service.dart';
import '../services/food_condition_ai_service.dart';

class FoodConditionScreen extends StatefulWidget {
  final ImagePickerService? imagePickerService;
  final Uint8List? initialBeforeImage;
  final Future<void> Function(
    Uint8List before,
    Uint8List after,
  )? onSaveCheck;

  final Future<void> Function(
    Uint8List before,
    Uint8List after,
    FoodComparisonResult result,
  )? onSaveComparison;

  final Future<void> Function(
    Uint8List before,
    Uint8List after,
    String note,
  )? onSaveManual;

  const FoodConditionScreen({
    super.key,
    this.imagePickerService,
    this.initialBeforeImage,
    this.onSaveCheck,
    this.onSaveComparison,
    this.onSaveManual,
  });

  @override
  State<FoodConditionScreen> createState() => _FoodConditionScreenState();
}

class _FoodConditionScreenState extends State<FoodConditionScreen> {
  late final ImagePickerService _picker;

  Uint8List? _beforeImage;
  Uint8List? _afterImage;

  bool _isPicking = false;
  bool _isSaving = false;
  bool _isComparing = false;
  FoodComparisonResult? _comparison;

  static const _endpoint = String.fromEnvironment(
    'FOODSAVE_AI_ENDPOINT',
    defaultValue: 'https://foodsave-w99s.onrender.com/recognize',
  );
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _picker = widget.imagePickerService ?? ImagePickerService();
    if (widget.initialBeforeImage != null) {
      _beforeImage = Uint8List.fromList(
        widget.initialBeforeImage!,
      );
    }
  }

  final TextEditingController _manualNoteController = TextEditingController();

  @override
  void dispose() {
    _manualNoteController.dispose();
    super.dispose();
  }

  Future<void> _chooseImage({
    required bool isBefore,
    required bool camera,
  }) async {
    if (_isPicking) return;

    setState(() {
      _isPicking = true;
      _errorMessage = null;
    });

    try {
      final file = camera
          ? await _picker.pickFromCamera()
          : await _picker.pickFromGallery();

      if (file == null) return;

      const maxBytes = 10 * 1024 * 1024;

      if (await file.length() > maxBytes) {
        throw const FormatException('Ảnh lớn hơn 10 MB.');
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw const FormatException('Ảnh không hợp lệ.');
      }

      if (!mounted) return;

      setState(() {
        _comparison = null;
        if (isBefore) {
          _beforeImage = bytes;
        } else {
          _afterImage = bytes;
        }
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Không thể đọc ảnh. Vui lòng chọn ảnh khác '
            '(tối đa 10 MB).';
      });
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
      }
    }
  }

  String? _detectMime(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }

    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }

    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }

    return null;
  }

  Future<void> _compareImages() async {
    final before = _beforeImage;
    final after = _afterImage;

    if (before == null ||
        after == null ||
        _isPicking ||
        _isSaving ||
        _isComparing) {
      return;
    }

    final beforeType = _detectMime(before);
    final afterType = _detectMime(after);

    if (beforeType == null || afterType == null) {
      setState(() {
        _errorMessage = 'Ảnh phải thuộc định dạng JPEG, PNG hoặc WebP.';
      });
      return;
    }

    if (_endpoint.isEmpty) {
      setState(() {
        _errorMessage = 'Chưa cấu hình backend AI.';
      });
      return;
    }

    setState(() {
      _isComparing = true;
      _comparison = null;
      _errorMessage = null;
    });

    final ai = FoodConditionAiService(endpoint: _endpoint);

    try {
      final result = await ai.compare(
        before: before,
        after: after,
        beforeMimeType: beforeType,
        afterMimeType: afterType,
      );

      if (!mounted) return;

      setState(() => _comparison = result);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Không thể so sánh ảnh: $error';
      });
    } finally {
      ai.dispose();

      if (mounted) {
        setState(() => _isComparing = false);
      }
    }
  }

  Future<void> _saveManualCheck() async {
    if (_isSaving ||
        _isPicking ||
        _isComparing ||
        _beforeImage == null ||
        _afterImage == null ||
        widget.onSaveManual == null) {
      return;
    }

    final note = _manualNoteController.text.trim();

    if (note.isEmpty) {
      setState(() {
        _errorMessage = 'Vui lòng nhập ghi chú kiểm tra.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await widget.onSaveManual!(
        _beforeImage!,
        _afterImage!,
        note,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Không thể lưu kiểm tra thủ công: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _saveCheck() async {
    if (_isSaving ||
        _isPicking ||
        _isComparing ||
        _beforeImage == null ||
        _afterImage == null ||
        _comparison == null ||
        (widget.onSaveComparison == null && widget.onSaveCheck == null)) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      if (widget.onSaveComparison != null) {
        await widget.onSaveComparison!(
          _beforeImage!,
          _afterImage!,
          _comparison!,
        );
      } else {
        await widget.onSaveCheck!(
          _beforeImage!,
          _afterImage!,
        );
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể lưu lần kiểm tra: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _imageCard({
    required bool isBefore,
    required String title,
    required Uint8List? bytes,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Container(
              height: 210,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              clipBehavior: Clip.antiAlias,
              child: bytes == null
                  ? const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.image_outlined, size: 48),
                        SizedBox(height: 8),
                        Text('Chưa chọn ảnh'),
                      ],
                    )
                  : Image.memory(
                      bytes,
                      key: Key(
                        isBefore
                            ? 'condition_before_image'
                            : 'condition_after_image',
                      ),
                      fit: BoxFit.contain,
                    ),
            ),
            const SizedBox(height: 12),
            if (!isBefore || widget.initialBeforeImage == null)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isPicking
                          ? null
                          : () => _chooseImage(
                                isBefore: isBefore,
                                camera: false,
                              ),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Thư viện'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isPicking
                          ? null
                          : () => _chooseImage(
                                isBefore: isBefore,
                                camera: true,
                              ),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Camera'),
                    ),
                  ),
                ],
              ),
            if (bytes != null &&
                (!isBefore || widget.initialBeforeImage == null))
              TextButton.icon(
                onPressed: _isPicking
                    ? null
                    : () {
                        setState(() {
                          _comparison = null;
                          if (isBefore) {
                            _beforeImage = null;
                          } else {
                            _afterImage = null;
                          }
                        });
                      },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Xóa ảnh'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _beforeImage != null && _afterImage != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kiểm tra tình trạng thực phẩm'),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'So sánh tình trạng thực phẩm',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Chọn hai ảnh của cùng một thực phẩm, '
                'chụp tại hai thời điểm khác nhau.',
              ),
              const SizedBox(height: 20),
              _imageCard(
                isBefore: true,
                title: '1. Ảnh ban đầu',
                bytes: _beforeImage,
              ),
              const SizedBox(height: 12),
              _imageCard(
                isBefore: false,
                title: '2. Ảnh hiện tại',
                bytes: _afterImage,
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('compare_food_button'),
                onPressed: ready && !_isPicking && !_isComparing && !_isSaving
                    ? _compareImages
                    : null,
                icon: const Icon(Icons.compare_outlined),
                label: Text(
                  _isComparing
                      ? 'Đang phân tích hai ảnh...'
                      : 'So sánh bằng AI',
                ),
              ),
              const SizedBox(height: 12),
              if (_comparison != null) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kết quả so sánh AI',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(_comparison!.summary),
                        const SizedBox(height: 8),
                        for (final change in _comparison!.visibleChanges)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text('• $change'),
                          ),
                        const SizedBox(height: 12),
                        Text(
                          _comparison!.warning,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (widget.onSaveManual != null) ...[
                const SizedBox(height: 16),
                Text(
                  'Ghi chú kiểm tra thủ công',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('manual_condition_note'),
                  controller: _manualNoteController,
                  maxLines: 3,
                  maxLength: 500,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Ví dụ: Bề mặt có vùng sẫm màu hơn lần trước.',
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const Key('save_manual_condition_button'),
                  onPressed: ready &&
                          !_isPicking &&
                          !_isSaving &&
                          !_isComparing &&
                          _manualNoteController.text.trim().isNotEmpty
                      ? _saveManualCheck
                      : null,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    _isSaving ? 'Đang lưu...' : 'Lưu kiểm tra thủ công',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ghi chú do người dùng cung cấp, không phải '
                  'nhận xét AI. Hình ảnh không đủ để xác nhận '
                  'thực phẩm an toàn để sử dụng.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
              if (widget.onSaveCheck != null ||
                  widget.onSaveComparison != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('condition_save_check_button'),
                  onPressed: ready &&
                          !_isPicking &&
                          !_isSaving &&
                          !_isComparing &&
                          _comparison != null
                      ? _saveCheck
                      : null,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    _isSaving ? 'Đang lưu...' : 'Lưu lần kiểm tra',
                  ),
                ),
              ],
              const Text(
                'Nhận xét AI chỉ mang tính tham khảo. '
                'Ảnh không thể xác định chắc chắn '
                'thực phẩm có an toàn để ăn hay không.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
