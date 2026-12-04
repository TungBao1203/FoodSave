import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/data/food_repository.dart' as shared;
import '../data/food_shared_adapter.dart';

import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../data/models/food_model.dart';
import '../../../data/models/scan_result_model.dart';
import '../../../data/repositories/firestore_food_condition_repository.dart';
import '../../scanner/services/scan_food_save_service.dart';
import '../../scanner/views/scanner_screen.dart';
import '../viewmodels/food_viewmodel.dart';
import '../views/fridge_screen.dart' as legacy;
import '../views/food_condition_history_screen.dart';

class FoodIntegrationState {
  FoodIntegrationState._();

  static shared.FoodRepository? _source;
  static FoodViewModel? _viewModel;

  static final FirestoreFoodConditionRepository conditionRepository =
      FirestoreFoodConditionRepository();

  static FoodViewModel get viewModel => _viewModel!;

  static void configure(shared.FoodRepository source) {
    if (identical(_source, source)) return;

    _source?.removeListener(_refresh);

    _source = source;
    _viewModel = FoodViewModel(
      repository: FoodSharedAdapter(source),
    );

    source.addListener(_refresh);
    _refresh();
  }

  static void _refresh() {
    _viewModel?.loadFoods();
  }

  static Future<void> saveScan(
    List<ScanFoodItem> items,
    Uint8List imageBytes,
  ) {
    return ScanFoodSaveService(
      foodViewModel: viewModel,
    ).saveItems(items, baselineImage: imageBytes);
  }
}

class FridgeScreen extends StatelessWidget {
  const FridgeScreen({super.key});

  Future<void> _openHistory(
    BuildContext context,
    FoodModel food,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FoodConditionHistoryScreen(
          food: food,
          repository: FoodIntegrationState.conditionRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    FoodIntegrationState.configure(
      context.read<shared.FoodRepository>(),
    );

    return Scaffold(
      body: legacy.FridgeScreen(
        viewModel: FoodIntegrationState.viewModel,
        onCheckCondition: (food) => _openHistory(context, food),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('open_scanner_button'),
        onPressed: () => context.push(Routes.aiScan),
        icon: const Icon(Icons.document_scanner_outlined),
        label: const Text('Quét thực phẩm'),
      ),
    );
  }
}

class ScannerEntryScreen extends StatelessWidget {
  const ScannerEntryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    FoodIntegrationState.configure(
      context.read<shared.FoodRepository>(),
    );

    return const ScannerScreen(
      onConfirmWithImage: FoodIntegrationState.saveScan,
    );
  }
}
