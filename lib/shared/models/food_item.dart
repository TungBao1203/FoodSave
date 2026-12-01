import 'package:flutter/material.dart';
import '../../core/utils/date_utils.dart';

enum FoodCategory {
  vegetable('Rau củ', Icons.eco_rounded),
  fruit('Trái cây', Icons.apple_rounded),
  meat('Thịt', Icons.set_meal_rounded),
  seafood('Hải sản', Icons.phishing_rounded),
  dairy('Sữa & trứng', Icons.egg_alt_rounded),
  dry('Đồ khô', Icons.grain_rounded),
  drink('Đồ uống', Icons.local_drink_rounded),
  other('Khác', Icons.restaurant_rounded);

  const FoodCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum StorageLocation {
  fridge('Ngăn mát'),
  freezer('Ngăn đông'),
  pantry('Tủ bếp');

  const StorageLocation(this.label);
  final String label;
}

enum ExpiryStatus { expired, expiringSoon, fresh }

class FoodItem {
  /// Số ngày còn lại tối đa để được coi là "sắp hết hạn".
  static const soonThresholdDays = 3;

  final String id;
  final String name;
  final FoodCategory category;
  final double quantity;
  final String unit;
  final DateTime expiryDate;
  final StorageLocation location;
  final String note;
  final DateTime addedAt;

  const FoodItem({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    required this.unit,
    required this.expiryDate,
    required this.addedAt,
    this.location = StorageLocation.fridge,
    this.note = '',
  });

  /// Số ngày còn lại (âm nếu đã quá hạn), tính theo ngày dương lịch.
  int get daysLeft => dateOnly(expiryDate).difference(dateOnly(DateTime.now())).inDays;

  ExpiryStatus get status {
    final d = daysLeft;
    if (d < 0) return ExpiryStatus.expired;
    if (d <= soonThresholdDays) return ExpiryStatus.expiringSoon;
    return ExpiryStatus.fresh;
  }

  String get quantityLabel {
    final q = quantity == quantity.roundToDouble()
        ? quantity.toInt().toString()
        : quantity.toStringAsFixed(1);
    return '$q $unit';
  }

  String get daysLeftLabel {
    final d = daysLeft;
    if (d < 0) return 'Quá hạn ${-d} ngày';
    if (d == 0) return 'Hết hạn hôm nay';
    return 'Còn $d ngày';
  }
}
