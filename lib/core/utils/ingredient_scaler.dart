/// Tiện ích tính toán và co giãn định lượng nguyên liệu nấu ăn chính xác theo số người ăn
class IngredientScaler {
  /// Co giãn chuỗi định lượng (amount) dựa theo khẩu phần gốc (baseServings) và khẩu phần hiện tại (currentServings).
  /// Ví dụ:
  /// - scale("300 g", base: 2, current: 4) -> "600 g"
  /// - scale("300 g", base: 2, current: 1) -> "150 g"
  /// - scale("3 quả", base: 2, current: 4) -> "6 quả"
  /// - scale("3 quả", base: 2, current: 1) -> "1 ½ quả"
  /// - scale("½ củ", base: 2, current: 4) -> "1 củ"
  /// - scale("1/2 thìa cà phê", base: 2, current: 1) -> "¼ thìa cà phê"
  /// - scale("vừa đủ", base: 2, current: 4) -> "vừa đủ"
  static String scale({
    required String amount,
    required int baseServings,
    required int currentServings,
  }) {
    if (baseServings <= 0 || currentServings <= 0 || baseServings == currentServings) {
      return amount;
    }

    final trimmed = amount.trim();
    if (trimmed.isEmpty) return amount;

    // Chuẩn hóa các ký tự phân số Unicode
    String normalized = trimmed
        .replaceAll('½', ' 1/2')
        .replaceAll('¼', ' 1/4')
        .replaceAll('¾', ' 3/4')
        .replaceAll('⅓', ' 1/3')
        .replaceAll('⅔', ' 2/3')
        .replaceAll('⅕', ' 1/5')
        .replaceAll('⅖', ' 2/5')
        .replaceAll('⅗', ' 3/5')
        .replaceAll('⅘', ' 4/5')
        .replaceAll('⅙', ' 1/6')
        .replaceAll('⅚', ' 5/6')
        .replaceAll('⅛', ' 1/8')
        .replaceAll('⅜', ' 3/8')
        .replaceAll('⅝', ' 5/8')
        .replaceAll('⅞', ' 7/8')
        .trim();

    // Trường hợp hỗn số: ví dụ "1 1/2 quả"
    final mixedReg = RegExp(r'^(\d+)\s+(\d+)/(\d+)\s*(.*)$');
    final mixedMatch = mixedReg.firstMatch(normalized);
    if (mixedMatch != null) {
      final whole = double.parse(mixedMatch.group(1)!);
      final num = double.parse(mixedMatch.group(2)!);
      final den = double.parse(mixedMatch.group(3)!);
      final unit = mixedMatch.group(4) ?? '';
      final val = whole + (num / den);
      return _formatScaled(val * currentServings / baseServings, unit);
    }

    // Trường hợp phân số đơn: ví dụ "1/2 củ", "3/4 thìa"
    final fracReg = RegExp(r'^(\d+)/(\d+)\s*(.*)$');
    final fracMatch = fracReg.firstMatch(normalized);
    if (fracMatch != null) {
      final num = double.parse(fracMatch.group(1)!);
      final den = double.parse(fracMatch.group(2)!);
      final unit = fracMatch.group(3) ?? '';
      final val = num / den;
      return _formatScaled(val * currentServings / baseServings, unit);
    }

    // Trường hợp số thập phân hoặc số nguyên: ví dụ "300 g", "1.5 muỗng", "2 quả"
    final numReg = RegExp(r'^(\d+(?:[.,]\d+)?)\s*(.*)$');
    final numMatch = numReg.firstMatch(normalized);
    if (numMatch != null) {
      final numStr = numMatch.group(1)!.replaceAll(',', '.');
      final val = double.tryParse(numStr);
      if (val != null) {
        final unit = numMatch.group(2) ?? '';
        return _formatScaled(val * currentServings / baseServings, unit);
      }
    }

    // Với các định lượng định tính (ví dụ: "vừa đủ", "vài nhánh", "chút ít") -> giữ nguyên
    return amount;
  }

  static String _formatScaled(double val, String unit) {
    String formattedVal;
    final rounded = val.round();
    if ((val - rounded).abs() < 0.001) {
      formattedVal = rounded.toString();
    } else {
      final whole = val.floor();
      final remainder = val - whole;

      if ((remainder - 0.5).abs() < 0.01) {
        formattedVal = whole == 0 ? '½' : '$whole ½';
      } else if ((remainder - 0.25).abs() < 0.01) {
        formattedVal = whole == 0 ? '¼' : '$whole ¼';
      } else if ((remainder - 0.75).abs() < 0.01) {
        formattedVal = whole == 0 ? '¾' : '$whole ¾';
      } else if ((remainder - 0.333).abs() < 0.03) {
        formattedVal = whole == 0 ? '⅓' : '$whole ⅓';
      } else if ((remainder - 0.666).abs() < 0.03) {
        formattedVal = whole == 0 ? '⅔' : '$whole ⅔';
      } else {
        formattedVal = val.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
      }
    }

    if (unit.trim().isEmpty) return formattedVal;
    return '$formattedVal $unit'.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
