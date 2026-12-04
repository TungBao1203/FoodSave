/// Cấu hình tài khoản ngân hàng nhận thanh toán VietQR qua SePay cho FoodSave Premium.
class PaymentConfig {
  PaymentConfig._();

  /// Mã ngân hàng theo chuẩn SePay VietQR
  static const String bankCode = 'TPBank';
  static const String bankDisplayName = 'TPBank (Ngân hàng Tiên Phong)';

  /// Số tài khoản & tên chủ tài khoản nhận tiền thật
  static const String accountNumber = '56898386888';
  static const String accountName = 'NGUYEN HOAI VU';

  /// URL máy chủ Render (Oregon US) xử lý Webhook SePay, OTP đổi email, ảnh động & AI Gemini
  static const String backendBaseUrl = 'https://foodsave-us.onrender.com';

  /// Tiền tố mã đơn hàng (giúp Webhook SePay tách đúng mã đơn từ nội dung CK)
  static const String orderPrefix = 'FS';

  /// Bảng giá gói Premium Cá nhân (1 người — VNĐ)
  static const int monthlyPriceVnd = 59000;
  static const int yearlyPriceVnd = 348000;

  /// Bảng giá gói Premium Gia đình theo số suất (giá người đầu + mỗi thành viên thêm)
  static const int minFamilySeats = 2;
  static const int maxFamilySeats = 10;
  static const int defaultFamilySeats = 4;
  static const int familyExtraSeatMonthlyVnd = 25000;
  static const int familyExtraSeatYearlyVnd = 150000;

  /// Tính tổng giá VNĐ theo gói (Cá nhân / Gia đình), kỳ hạn (Tháng / Năm) và số suất.
  static int calculatePriceVnd({
    required bool isYearly,
    required bool isFamily,
    int seats = 1,
  }) {
    final base = isYearly ? yearlyPriceVnd : monthlyPriceVnd;
    if (!isFamily || seats <= 1) return base;
    final clampedSeats = seats.clamp(minFamilySeats, maxFamilySeats);
    final extraPerSeat =
        isYearly ? familyExtraSeatYearlyVnd : familyExtraSeatMonthlyVnd;
    return base + (clampedSeats - 1) * extraPerSeat;
  }

  /// Tạo URL ảnh VietQR động chuẩn SePay (quét bằng mọi app ngân hàng VN)
  static String buildSepayQrUrl({
    required int amount,
    required String orderCode,
  }) {
    final encodedDes = Uri.encodeComponent(orderCode);
    return 'https://qr.sepay.vn/img'
        '?acc=$accountNumber'
        '&bank=$bankCode'
        '&amount=$amount'
        '&des=$encodedDes'
        '&template=compact';
  }

  /// Định dạng tiền VNĐ có dấu chấm phân cách hàng nghìn (vd: 348.000đ)
  static String formatVnd(int amount) {
    final str = amount.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      final reverseIdx = str.length - i;
      buffer.write(str[i]);
      if (reverseIdx > 1 && reverseIdx % 3 == 1) {
        buffer.write('.');
      }
    }
    return '${buffer}đ';
  }
}
