import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gemini_app/infrastructure/models/finance_models.dart';
import 'package:gemini_app/infrastructure/network/finance_api_client.dart';
import 'package:gemini_app/infrastructure/services/voice_recorder_service.dart';
import 'package:gemini_app/presentation/providers/auth/auth_provider.dart';

// guarda en memoria el presupuesto y  porcentajes
class BudgetConfigNotifier extends Notifier<BudgetConfig> {
  @override
  BudgetConfig build() => const BudgetConfig();

  // actualiza campos individuales del presupuesto desde la interfaz
  void updateConfig({
    double? monthlyIncome,
    int? needsPercent,
    int? wantsPercent,
    int? savingsPercent,
  }) {
    state = state.copyWith(
      monthlyIncome: monthlyIncome,
      needsPercent: needsPercent,
      wantsPercent: wantsPercent,
      savingsPercent: savingsPercent,
    );
  }

  // reemplaza el presupuesto completo con el obtenido del servidor
  void setConfig(BudgetConfig config) {
    state = config;
  }

  // resetea valores al cerrar o cambiar
  void reset() {
    state = const BudgetConfig();
  }
}

final budgetConfigProvider = //admin     |    el tipo de dato que guarda
NotifierProvider<BudgetConfigNotifier, BudgetConfig>(
  BudgetConfigNotifier.new,
);

// almacena el gasto neto mensual del back
class RemoteNetSpendNotifier extends Notifier<Map<BudgetCategory, double>?> {
  @override
  Map<BudgetCategory, double>? build() => null;

  // mapa de guardado de llaves com categoria y valor de gasto neto
  void setNetSpend(Map<BudgetCategory, double> value) {
    state = Map<BudgetCategory, double>.unmodifiable(value);
  }

  void reset() {
    state = null;
  }
}

final remoteNetSpendProvider =
    NotifierProvider<RemoteNetSpendNotifier, Map<BudgetCategory, double>?>(
      RemoteNetSpendNotifier.new,
    );

// guardado de lista de transacciones en memoria
class TransactionsNotifier extends Notifier<List<TransactionItem>> {
  @override
  List<TransactionItem> build() => const [];

  // actualizsa el liostdo de transacciones con la respuesta del backend
  void setTransactions(List<TransactionItem> items) {
    state = List<TransactionItem>.unmodifiable(items);
  }

  void reset() {
    state = const [];
  }
}

final transactionsProvider =
    NotifierProvider<TransactionsNotifier, List<TransactionItem>>(
      TransactionsNotifier.new,
    );

// guarda el filtro activo en el momento
class TransactionFilterNotifier extends Notifier<TransactionHistoryFilter> {
  @override
  TransactionHistoryFilter build() => TransactionHistoryFilter.todos;

  // cambia el filtro
  void setFilter(TransactionHistoryFilter filter) {
    state = filter;
  }
}

final transactionFilterProvider =
    NotifierProvider<TransactionFilterNotifier, TransactionHistoryFilter>(
      TransactionFilterNotifier.new,
    );

// aqui ya se filtran
final filteredTransactionsProvider = Provider<List<TransactionItem>>((ref) {
  final items = ref.watch(transactionsProvider);
  final filter = ref.watch(transactionFilterProvider);

  return items.where((item) {
    switch (filter) {
      case TransactionHistoryFilter.todos:
        return true;
      case TransactionHistoryFilter.soloEgresos:
        return item.type == TransactionType.egreso;
      case TransactionHistoryFilter.soloIngresos:
        return item.type == TransactionType.ingreso;
      case TransactionHistoryFilter.necesidades:
        return item.category == BudgetCategory.necesidades;
      case TransactionHistoryFilter.gustos:
        return item.category == BudgetCategory.gustos;
      case TransactionHistoryFilter.ahorro:
        return item.category == BudgetCategory.ahorro;
    }
  }).toList();
});

// calculo del dinero mensual y en las barras
final dashboardSummaryProvider = Provider<DashboardSummary>((ref) {
  final config = ref.watch(budgetConfigProvider);
  final remoteNetSpend = ref.watch(remoteNetSpendProvider);
  final items = ref.watch(transactionsProvider);

  final Map<BudgetCategory, double> netByCategory = {
    BudgetCategory.necesidades: 0.0,
    BudgetCategory.gustos: 0.0,
    BudgetCategory.ahorro: 0.0,
  };

  // priorizador de  datos remotos
  if (remoteNetSpend != null) {
    for (final cat in BudgetCategory.values) {
      netByCategory[cat] = remoteNetSpend[cat] ?? 0.0;
    }
  } else {
    //de lo contrario trabajamos con los datos locales
    for (final item in items) {
      final double delta = item.type.isExpense ? item.amount : -item.amount;
      netByCategory[item.category] =
          (netByCategory[item.category] ?? 0.0) + delta;
    }
  }

  //la calculadora de gastos
  final List<CategoryBudgetSummary> categories = BudgetCategory.values.map((
    cat,
  ) {
    final double net = (netByCategory[cat] ?? 0.0).clamp(0.0, double.infinity);
    return CategoryBudgetSummary(
      category: cat,
      targetPercent: config.percentFor(cat),
      allocatedAmount: config.limitFor(cat),
      netSpentAmount: net,
    );
  }).toList();

  //suma para el total
  final double totalNetSpent = categories.fold(
    0.0,
    (sum, item) => sum + item.netSpentAmount,
  ); //presupuesto-lo que he gastado
  final double totalRemaining = (config.monthlyIncome - totalNetSpent).clamp(
    0.0,
    double.infinity,
  ); //barras de colores
  final double spentRatio = config.monthlyIncome <= 0
      ? 0.0
      : (totalNetSpent / config.monthlyIncome).clamp(0.0, 1.0);
  final double freeRatio = (1.0 - spentRatio).clamp(0.0, 1.0);

  return DashboardSummary(
    config: config,
    totalNetSpent: totalNetSpent,
    totalRemaining: totalRemaining,
    spentRatio: spentRatio,
    freeRatio: freeRatio,
    categories: categories,
  );
});

// guarada el estado y latencia ms
class ConnectionStatusNotifier extends Notifier<ServerConnectionStatus> {
  @override
  ServerConnectionStatus build() => const ServerConnectionStatus();

  void setStatus(ServerConnectionStatus status) {
    state = status;
  }

  void reset() {
    state = const ServerConnectionStatus();
  }
}

final connectionStatusProvider =
    NotifierProvider<ConnectionStatusNotifier, ServerConnectionStatus>(
      ConnectionStatusNotifier.new,
    );

// instancia compartida del cliente http con interceptor de token firebase
final financeApiClientProvider = Provider<FinanceApiClient>((ref) {
  return FinanceApiClient();
});

// servicio de grabacion temporal .m4a y limpieza al destruir el provider
final voiceRecorderServiceProvider = Provider<VoiceRecorderService>((ref) {
  final service = VoiceRecorderService();
  ref.onDispose(() => service.dispose());
  return service;
});

// banderas de carga para mostrar spinners y evitar envios duplicados
class FinanceActionState {
  final bool isSyncing;
  final bool isSavingBudget;
  final bool isSubmittingTransaction;
  final bool isAnalyzingAi;
  final bool isCheckingLatency;

  const FinanceActionState({
    this.isSyncing = false,
    this.isSavingBudget = false,
    this.isSubmittingTransaction = false,
    this.isAnalyzingAi = false,
    this.isCheckingLatency = false,
  });

  // clona el estado cambiando solo las banderas indicadas
  FinanceActionState copyWith({
    bool? isSyncing,
    bool? isSavingBudget,
    bool? isSubmittingTransaction,
    bool? isAnalyzingAi,
    bool? isCheckingLatency,
  }) {
    return FinanceActionState(
      isSyncing: isSyncing ?? this.isSyncing,
      isSavingBudget: isSavingBudget ?? this.isSavingBudget,
      isSubmittingTransaction:
          isSubmittingTransaction ?? this.isSubmittingTransaction,
      isAnalyzingAi: isAnalyzingAi ?? this.isAnalyzingAi,
      isCheckingLatency: isCheckingLatency ?? this.isCheckingLatency,
    );
  }
}

// controlador central que coordina peticiones al backend y actualiza providers
class FinanceController extends Notifier<FinanceActionState> {
  @override
  FinanceActionState build() {
    // limpia la memoria financiera cuando cambia o cierra la sesion de firebase
    ref.listen<AsyncValue<User?>>(authStateChangesProvider, (prev, next) {
      if (next is AsyncData<User?> &&
          prev?.asData?.value?.uid != next.value?.uid) {
        ref.read(budgetConfigProvider.notifier).reset();
        ref.read(remoteNetSpendProvider.notifier).reset();
        ref.read(transactionsProvider.notifier).reset();
        ref.read(connectionStatusProvider.notifier).reset();
      }
    });

    return const FinanceActionState();
  }

  FinanceApiClient get _api => ref.read(financeApiClientProvider);

  // descarga presupuesto, gasto neto e historial en paralelo
  Future<bool> syncAll() async {
    if (state.isSyncing) return false;
    state = state.copyWith(isSyncing: true);

    final prevStatus = ref.read(connectionStatusProvider);
    ref
        .read(connectionStatusProvider.notifier)
        .setStatus(
          prevStatus.copyWith(
            isChecking: true,
            statusMessage: 'Sincronizando con tu servidor TrueNAS...',
          ),
        );

    try {
      final results = await Future.wait<dynamic>([
        _api.fetchBudget(),
        _api.fetchMonthlyNetSpend(),
        _api.fetchTransactions(),
      ]);

      ref
          .read(budgetConfigProvider.notifier)
          .setConfig(results[0] as BudgetConfig);
      ref
          .read(remoteNetSpendProvider.notifier)
          .setNetSpend(results[1] as Map<BudgetCategory, double>);
      ref
          .read(transactionsProvider.notifier)
          .setTransactions(results[2] as List<TransactionItem>);
      ref
          .read(connectionStatusProvider.notifier)
          .setStatus(
            ref
                .read(connectionStatusProvider)
                .copyWith(
                  isConnected: true,
                  isChecking: false,
                  statusMessage: 'Sincronizado con tu servidor TrueNAS',
                ),
          );
      return true;
    } catch (_) {
      // marca desconectado para mostrar el banner rojo en dashboard
      ref
          .read(connectionStatusProvider.notifier)
          .setStatus(
            ref
                .read(connectionStatusProvider)
                .copyWith(
                  isConnected: false,
                  isChecking: false,
                  clearLatency: true,
                  statusMessage:
                      'No hay conexión activa con tu servidor vía Tailscale',
                ),
          );
      return false;
    } finally {
      state = state.copyWith(isSyncing: false);
    }
  }

  // mide latencia contra /api/health y actualiza la tarjeta de conectividad
  Future<HealthCheckResult> checkLatency() async {
    state = state.copyWith(isCheckingLatency: true);
    ref
        .read(connectionStatusProvider.notifier)
        .setStatus(
          ref.read(connectionStatusProvider).copyWith(isChecking: true),
        );

    try {
      final result = await _api.checkHealth();
      ref
          .read(connectionStatusProvider.notifier)
          .setStatus(
            ServerConnectionStatus(
              isConnected: result.isOnline,
              isChecking: false,
              latencyMs: result.isOnline ? result.latencyMs : null,
              statusMessage: result.message,
            ),
          );
      return result;
    } finally {
      state = state.copyWith(isCheckingLatency: false);
    }
  }

  // guarda presupuesto y porcentajes en sqlite mediante PUT /api/budget
  Future<BudgetConfig> saveBudget(BudgetConfig config) async {
    state = state.copyWith(isSavingBudget: true);
    try {
      final saved = await _api.updateBudget(config);
      ref.read(budgetConfigProvider.notifier).setConfig(saved);
      ref
          .read(connectionStatusProvider.notifier)
          .setStatus(
            ref
                .read(connectionStatusProvider)
                .copyWith(
                  isConnected: true,
                  statusMessage: 'Presupuesto actualizado en TrueNAS',
                ),
          );
      return saved;
    } finally {
      state = state.copyWith(isSavingBudget: false);
    }
  }

  // registra un movimiento manual exacto y resincroniza saldos
  Future<TransactionItem> addManualTransaction({
    required double amount,
    required String concept,
    required BudgetCategory category,
    required TransactionType type,
    required String paymentMethod,
  }) async {
    state = state.copyWith(isSubmittingTransaction: true);
    try {
      final created = await _api.createManualTransaction(
        amount: amount,
        concept: concept,
        category: category,
        type: type,
        paymentMethod: paymentMethod,
      );
      await syncAll();
      return created;
    } finally {
      state = state.copyWith(isSubmittingTransaction: false);
    }
  }

  // envia texto libre a gemini y solo sincroniza si no fue IGNORAR
  Future<TransactionItem> ingestText(String texto) async {
    state = state.copyWith(isAnalyzingAi: true);
    try {
      final item = await _api.ingestText(texto);
      if (!item.isIgnored) {
        await syncAll();
      }
      return item;
    } finally {
      state = state.copyWith(isAnalyzingAi: false);
    }
  }

  // envia audio .m4a a gemini y solo sincroniza si no fue IGNORAR
  Future<TransactionItem> ingestVoice(String audioFilePath) async {
    state = state.copyWith(isAnalyzingAi: true);
    try {
      final item = await _api.ingestVoice(audioFilePath);
      if (!item.isIgnored) {
        await syncAll();
      }
      return item;
    } finally {
      state = state.copyWith(isAnalyzingAi: false);
    }
  }

  // elimina una transaccion por id y refresca el resumen mensual
  Future<void> deleteTransaction(String id) async {
    await _api.deleteTransaction(id);
    await syncAll();
  }
}

final financeControllerProvider =
    NotifierProvider<FinanceController, FinanceActionState>(
      FinanceController.new,
    );
