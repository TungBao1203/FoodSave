import 'package:flutter/material.dart';
import '../../../shared/widgets/placeholder_screen.dart';

/// TODO(Thành viên 2): thay nội dung file này bằng màn thật. Giữ nguyên tên class để router không phải sửa.
class FridgeScreen extends StatelessWidget {
  const FridgeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'Tủ lạnh',
      owner: 'Thành viên 2',
      showHomeButton: false,
    );
  }
}
