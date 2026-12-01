/// Định dạng dd/MM/yyyy (không cần thêm package intl).
String formatDate(DateTime d) {
  final dd = d.day.toString().padLeft(2, '0');
  final mm = d.month.toString().padLeft(2, '0');
  return '$dd/$mm/${d.year}';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
