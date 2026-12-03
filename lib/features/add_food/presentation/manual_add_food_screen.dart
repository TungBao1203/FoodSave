import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/app_colors.dart';
import '../../../core/router/routes.dart';
import '../../../core/utils/date_utils.dart';
import '../../../shared/data/food_repository.dart';
import '../../../shared/models/food_item.dart';
import '../../../shared/widgets/app_buttons.dart';

/// Nhập tay nhanh (mở từ màn Thêm thực phẩm).
class ManualAddFoodScreen extends StatefulWidget {
  const ManualAddFoodScreen({super.key});

  @override
  State<ManualAddFoodScreen> createState() => _ManualAddFoodScreenState();
}

class _ManualAddFoodScreenState extends State<ManualAddFoodScreen> {
  static const _units = ['cái', 'quả', 'g', 'kg', 'lít', 'hộp', 'gói', 'bó'];

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _noteCtrl = TextEditingController();

  FoodCategory _category = FoodCategory.vegetable;
  StorageLocation _location = StorageLocation.fridge;
  String _unit = _units.first;
  DateTime _expiry = DateTime.now().add(const Duration(days: 7));

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry.isBefore(today) ? today : _expiry,
      firstDate: today.subtract(const Duration(days: 30)),
      lastDate: today.add(const Duration(days: 365 * 5)),
      helpText: 'Chọn hạn sử dụng',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  bool _isSaving = false;

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final repo = context.read<FoodRepository>();
    final qty = double.parse(_qtyCtrl.text.trim().replaceAll(',', '.'));
    final name = _nameCtrl.text.trim();

    setState(() => _isSaving = true);

    try {
      await repo.addCloud(FoodItem(
        id: repo.newId(),
        name: name,
        category: _category,
        quantity: qty,
        unit: _unit,
        expiryDate: _expiry,
        location: _location,
        note: _noteCtrl.text.trim(),
        addedAt: DateTime.now(),
      ));

      if (!mounted) return;

      final messenger = ScaffoldMessenger.of(context);
      context.go(Routes.home);

      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Đã thêm "$name" vào tủ lạnh')),
        );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể lưu lên Firestore: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhập tay nhanh'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(Routes.addFood),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  children: [
                    const _Label('Tên thực phẩm'),
                    TextFormField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Tên thực phẩm (vd: Sữa tươi)',
                        prefixIcon: Icon(Icons.edit_outlined),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Vui lòng nhập tên thực phẩm'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    const _Label('Nhóm'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in FoodCategory.values)
                          _Choice(
                            label: c.label,
                            icon: c.icon,
                            selected: c == _category,
                            onTap: () => setState(() => _category = c),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const _Label('Số lượng'),
                    TextFormField(
                      controller: _qtyCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(hintText: '1'),
                      validator: (v) {
                        final q = double.tryParse(
                            (v ?? '').trim().replaceAll(',', '.'));
                        if (q == null || q <= 0)
                          return 'Số lượng phải lớn hơn 0';
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final u in _units)
                          _Choice(
                            label: u,
                            selected: u == _unit,
                            onTap: () => setState(() => _unit = u),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const _Label('Hạn sử dụng'),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _pickDate,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.event_rounded),
                          suffixIcon: Icon(Icons.keyboard_arrow_down_rounded),
                        ),
                        child: Text(
                          formatDate(_expiry),
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _Label('Bảo quản ở'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final l in StorageLocation.values)
                          _Choice(
                            label: l.label,
                            selected: l == _location,
                            onTap: () => setState(() => _location = l),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const _Label('Ghi chú (tuỳ chọn)'),
                    TextFormField(
                      controller: _noteCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText: 'vd: Mua ở siêu thị, dùng nấu canh',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: PrimaryButton(
                label: 'Lưu thực phẩm',
                icon: Icons.check_rounded,
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
      );
}

class _Choice extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.textDark;
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: StadiumBorder(
        side:
            BorderSide(color: selected ? AppColors.primary : AppColors.border),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
