import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/audio_alarm_service.dart';

/// Modal Đồng hồ hẹn giờ nấu ăn với con lăn tuần hoàn mượt mà & âm báo Ting Ting Ting
class CookingTimerModal extends StatefulWidget {
  final String recipeTitle;
  final int initialMinutes;

  const CookingTimerModal({
    super.key,
    required this.recipeTitle,
    required this.initialMinutes,
  });

  @override
  State<CookingTimerModal> createState() => _CookingTimerModalState();
}

class _CookingTimerModalState extends State<CookingTimerModal> {
  // Wheel selection state
  int _selectedHours = 0;
  late int _selectedMinutes;
  int _selectedSeconds = 0;

  late FixedExtentScrollController _hoursController;
  late FixedExtentScrollController _minutesController;
  late FixedExtentScrollController _secondsController;

  String? _activePreset;
  // 3 Mức chuẩn chính xác theo yêu cầu
  final List<String> _presets = ['00:10:00', '00:15:00', '00:30:00'];

  // Countdown timer state
  bool _isRunning = false;
  bool _isPaused = false;
  int _totalSeconds = 0;
  int _remainingSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final initMins = widget.initialMinutes > 0 ? widget.initialMinutes : 15;
    _selectedHours = (initMins ~/ 60).clamp(0, 23);
    _selectedMinutes = (initMins % 60).clamp(0, 59);
    _selectedSeconds = 0;

    _hoursController = FixedExtentScrollController(initialItem: _selectedHours);
    _minutesController =
        FixedExtentScrollController(initialItem: _selectedMinutes);
    _secondsController =
        FixedExtentScrollController(initialItem: _selectedSeconds);

    final currentStr =
        _formatTimeStr(_selectedHours, _selectedMinutes, _selectedSeconds);
    if (_presets.contains(currentStr)) {
      _activePreset = currentStr;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    super.dispose();
  }

  String _formatTimeStr(int h, int m, int s) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _applyPreset(String preset) {
    final parts = preset.split(':');
    if (parts.length != 3) return;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    final s = int.tryParse(parts[2]) ?? 0;

    setState(() {
      _selectedHours = h;
      _selectedMinutes = m;
      _selectedSeconds = s;
      _activePreset = preset;
    });

    HapticFeedback.selectionClick();

    _hoursController.animateToItem(
      h,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    _minutesController.animateToItem(
      m,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    _secondsController.animateToItem(
      s,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _startTimer() {
    final total =
        _selectedHours * 3600 + _selectedMinutes * 60 + _selectedSeconds;
    if (total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn thời gian lớn hơn 0 giây!'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();

    setState(() {
      _totalSeconds = total;
      _remainingSeconds = total;
      _isRunning = true;
      _isPaused = false;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_isPaused) {
        if (_remainingSeconds > 1) {
          setState(() {
            _remainingSeconds--;
          });
        } else if (_remainingSeconds == 1) {
          setState(() {
            _remainingSeconds = 0;
          });
          timer.cancel();
          _triggerAlarmTingTing();
        }
      }
    });
  }

  /// Kêu ting ting ting 3 lần liên tiếp kèm rung phản hồi khi hết giờ
  void _triggerAlarmTingTing() {
    AudioAlarmService.playTingTing();
  }

  void _togglePause() {
    HapticFeedback.selectionClick();
    setState(() {
      _isPaused = !_isPaused;
    });
  }

  void _cancelTimer() {
    HapticFeedback.selectionClick();
    _timer?.cancel();
    setState(() {
      _isRunning = false;
      _isPaused = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Thanh gạt modal bar
            Center(
              child: Container(
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.timer_outlined,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hẹn Giờ Nấu Ăn',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        widget.recipeTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Giao diện: Đang chạy HOẶC Bảng con lăn
            _isRunning ? _buildCountdownView() : _buildCleanPickerView(),
          ],
        ),
      ),
    );
  }

  /// Bảng con lăn thiết kế hài hòa, đồng bộ với toàn bộ giao diện FoodSave
  Widget _buildCleanPickerView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Bảng khung con lăn tone sáng thanh lịch
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.borderLight, width: 1.2),
          ),
          child: Column(
            children: [
              // Hàng nhãn tiêu đề: Giờ - Phút - Giây
              const Row(
                children: [
                  Expanded(
                    child: Center(
                      child: Text(
                        'Giờ',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Center(
                      child: Text(
                        'Phút',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Center(
                      child: Text(
                        'Giây',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Vùng con lăn cuộn tuần hoàn mượt mà
              Stack(
                alignment: Alignment.center,
                children: [
                  // Dải viền nền nổi bật hàng đang chọn ở giữa
                  Container(
                    height: 48,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.primaryContainer,
                        width: 1.2,
                      ),
                    ),
                  ),

                  // 3 Cột số tuần hoàn
                  SizedBox(
                    height: 154,
                    child: Row(
                      children: [
                        // Cột Giờ (00..23 tuần hoàn chuẩn nấu ăn)
                        Expanded(
                          child: _buildSmoothLoopingWheel(
                            count: 24,
                            controller: _hoursController,
                            onChanged: (val) {
                              setState(() {
                                _selectedHours = val;
                                _activePreset = null;
                              });
                            },
                          ),
                        ),

                        // Dấu hai chấm :
                        const SizedBox(
                          width: 16,
                          child: Center(
                            child: Text(
                              ':',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),

                        // Cột Phút (00..59 tuần hoàn)
                        Expanded(
                          child: _buildSmoothLoopingWheel(
                            count: 60,
                            controller: _minutesController,
                            onChanged: (val) {
                              setState(() {
                                _selectedMinutes = val;
                                _activePreset = null;
                              });
                            },
                          ),
                        ),

                        // Dấu hai chấm :
                        const SizedBox(
                          width: 16,
                          child: Center(
                            child: Text(
                              ':',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),

                        // Cột Giây (00..59 tuần hoàn)
                        Expanded(
                          child: _buildSmoothLoopingWheel(
                            count: 60,
                            controller: _secondsController,
                            onChanged: (val) {
                              setState(() {
                                _selectedSeconds = val;
                                _activePreset = null;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Đúng 3 mức Preset chuẩn: 00:10:00, 00:15:00, 00:30:00
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _presets.map((preset) {
                  final isSelected = _activePreset == preset;
                  return InkWell(
                    onTap: () => _applyPreset(preset),
                    borderRadius: BorderRadius.circular(20),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.primary : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.borderLight,
                          width: 1.2,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.25),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        preset,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w600,
                          color:
                              isSelected ? Colors.white : AppColors.textPrimary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Nút tròn to "Bắt đầu"
        GestureDetector(
          onTap: _startTimer,
          child: Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: const Center(
              child: Text(
                'Bắt đầu',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Con lăn cuộn mượt mà có tuần hoàn vô hạn & rung phản hồi nhẹ
  Widget _buildSmoothLoopingWheel({
    required int count,
    required FixedExtentScrollController controller,
    required ValueChanged<int> onChanged,
  }) {
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: 46,
      physics: const FixedExtentScrollPhysics(),
      diameterRatio: 1.6,
      perspective: 0.002,
      overAndUnderCenterOpacity: 0.32,
      magnification: 1.15,
      useMagnifier: true,
      onSelectedItemChanged: (index) {
        final normalized = (index % count + count) % count;
        HapticFeedback
            .selectionClick(); // Rung phản hồi nhẹ khi lăn qua từng số
        onChanged(normalized);
      },
      childDelegate: ListWheelChildLoopingListDelegate(
        children: List.generate(
          count,
          (index) => Center(
            child: Text(
              index.toString().padLeft(2, '0'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Màn hình đếm ngược trực tiếp khi đang chạy
  Widget _buildCountdownView() {
    final isFinished = _remainingSeconds <= 0;
    final progress = _totalSeconds > 0
        ? (_totalSeconds - _remainingSeconds) / _totalSeconds
        : 1.0;

    final h = _remainingSeconds ~/ 3600;
    final m = (_remainingSeconds % 3600) ~/ 60;
    final s = _remainingSeconds % 60;
    final timeStr = _formatTimeStr(h, m, s);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 196,
              height: 196,
              child: CircularProgressIndicator(
                value: isFinished ? 1.0 : progress.clamp(0.0, 1.0),
                strokeWidth: 9,
                backgroundColor: AppColors.surfaceVariant,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isFinished
                      ? AppColors.accentGreen
                      : (_isPaused
                          ? Colors.orange
                          : (_remainingSeconds <= 30
                              ? Colors.redAccent
                              : AppColors.primary)),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  timeStr,
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                    color: isFinished
                        ? AppColors.accentGreen
                        : (_remainingSeconds <= 30 && !_isPaused
                            ? Colors.redAccent
                            : AppColors.textPrimary),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isFinished
                        ? AppColors.primaryLight
                        : (_isPaused
                            ? Colors.orange.shade50
                            : AppColors.surfaceVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isFinished
                        ? '🔔 Đã chín tới!'
                        : (_isPaused ? 'Đang tạm dừng' : 'Đang nấu...'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isFinished
                          ? AppColors.accentGreen
                          : (_isPaused
                              ? Colors.orange.shade800
                              : AppColors.primary),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        // Thông báo chuông ting ting khi hết giờ
        if (isFinished) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primaryContainer, width: 1.5),
            ),
            child: Column(
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.notifications_active_rounded,
                        color: AppColors.primary, size: 24),
                    SizedBox(width: 8),
                    Text(
                      'Ting! Ting! Ting!',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Món "${widget.recipeTitle}" đã nấu xong thơm phức! Hãy tắt bếp ngay nhé 🎉',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 26),

        // Hàng nút điều khiển
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Nút Hủy
            GestureDetector(
              onTap: _cancelTimer,
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.grey.shade100,
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.stop_rounded,
                        color: AppColors.textSecondary, size: 22),
                    Text(
                      'Hủy',
                      style: TextStyle(
                          fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 28),

            // Nút Tạm dừng / Tiếp tục HOẶC Tắt chuông khi xong
            if (!isFinished)
              GestureDetector(
                onTap: _togglePause,
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isPaused ? AppColors.primary : Colors.orange,
                    boxShadow: [
                      BoxShadow(
                        color: (_isPaused ? AppColors.primary : Colors.orange)
                            .withValues(alpha: 0.3),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      _isPaused ? 'Tiếp tục' : 'Tạm dừng',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              )
            else
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.accentGreen,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accentGreen.withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      'Hoàn tất',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
