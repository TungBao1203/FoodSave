import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../data/models/food_condition_check.dart';
import '../../scanner/services/food_image_disk_store.dart';

class FoodConditionDetailScreen extends StatefulWidget {
  final FoodConditionCheck check;

  const FoodConditionDetailScreen({
    super.key,
    required this.check,
  });

  @override
  State<FoodConditionDetailScreen> createState() =>
      _FoodConditionDetailScreenState();
}

class _FoodConditionDetailScreenState extends State<FoodConditionDetailScreen> {
  late final Future<List<Uint8List?>> _images;

  @override
  void initState() {
    super.initState();

    final store = FoodImageDiskStore.instance;
    final check = widget.check;

    _images = Future.wait([
      store.checkImage(check.foodId, check.id, before: true),
      store.checkImage(check.foodId, check.id, before: false),
    ]);
  }

  Widget _imageCard(String title, Uint8List? bytes) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (bytes == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Ảnh không được lưu trong lần kiểm tra này.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              Image.memory(
                bytes,
                height: 230,
                fit: BoxFit.contain,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final check = widget.check;
    final date = check.checkedAt.toLocal();
    final dateText = '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';

    final isManual = check.id.startsWith('manual_') ||
        (check.resultSummary ?? '').startsWith('Kiểm tra thủ công:');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết lần kiểm tra'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          Text(
            isManual ? 'Kiểm tra thủ công' : 'Kết quả kiểm tra',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text('Thời gian: $dateText'),
          const SizedBox(height: 16),
          FutureBuilder<List<Uint8List?>>(
            future: _images,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                if (snapshot.hasError) {
                  return const Text('Không thể đọc ảnh đã lưu.');
                }
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final images = snapshot.data!;

              return Column(
                children: [
                  _imageCard('Ảnh ban đầu', images[0]),
                  _imageCard('Ảnh tại lần kiểm tra', images[1]),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Text(
            'Ghi chú / kết quả',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            check.resultSummary ?? 'Không có ghi chú.',
          ),
          for (final change in check.visibleChanges)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('• $change'),
            ),
          const SizedBox(height: 16),
          const Text(
            'Lịch sử chỉ đọc. Nhận xét thủ công không phải '
            'kết luận AI; ảnh không thể xác nhận chắc chắn '
            'thực phẩm có an toàn để ăn hay không.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
      ),
    );
  }
}
