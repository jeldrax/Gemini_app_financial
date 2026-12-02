import 'package:flutter/material.dart';

abstract final class FinanceAccentColors {
  static const Color primaryBlue = Color(0xFF3B82F6);
  static const Color primaryBlueStrong = Color(0xFF2563EB);
  static const Color skyHighlight = Color(0xFF38BDF8);

  static const Color needsBlue = Color(0xFF3B82F6);
  static const Color wantsAmber = Color(0xFFF59E0B);
  static const Color savingsEmerald = Color(0xFF10B981);

  static const Color offlineBannerBg = Color(0xFF450A0A);
  static const Color offlineBannerBorder = Color(0xFFEF4444);
  static const Color offlineBannerText = Color(0xFFFEE2E2);
  static const Color offlineBannerIcon = Color(0xFFF87171);

  static const Color expenseActiveBg = Color(0xFF991B1B);
  static const Color expenseActiveText = Color(0xFFFECACA);
}

/// formateo de numeros a $1,2234.23
String formatCurrency(double value, {int decimals = 2}) {
  final bool isNegative = value < 0;
  final String fixed = value.abs().toStringAsFixed(decimals);
  final List<String> parts = fixed.split('.');
  final String intPart = parts[0];
  final StringBuffer buffer = StringBuffer();

  for (int i = 0; i < intPart.length; i++) {
    final int remaining = intPart.length - i;
    buffer.write(intPart[i]);
    if (remaining > 1 && remaining % 3 == 1) {
      buffer.write(',');
    }
  }

  final String formatted = decimals > 0 && parts.length > 1
      ? '${buffer.toString()}.${parts[1]}'
      : buffer.toString();

  return '${isNegative ? '-' : ''}\$$formatted';
}

/// categorias del presupuesto
enum BudgetCategory {
  necesidades(
    title: 'Necesidades',
    shortLabel: 'Nec.',
    subtitle: 'Vivienda, servicios y despensa',
    icon: Icons.home_outlined,
    accentColor: FinanceAccentColors.needsBlue,
  ),
  gustos(
    title: 'Gustos',
    shortLabel: 'Gustos',
    subtitle: 'Salidas, suscripciones y ocio',
    icon: Icons.local_fire_department_outlined,
    accentColor: FinanceAccentColors.wantsAmber,
  ),
  ahorro(
    title: 'Ahorro',
    shortLabel: 'Ahorro',
    subtitle: 'Fondo de emergencia e inversión',
    icon: Icons.savings_outlined,
    accentColor: FinanceAccentColors.savingsEmerald,
  );

  final String title;
  final String shortLabel;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  const BudgetCategory({
    required this.title,
    required this.shortLabel,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });

  // cenversion de string a enum para backend
  static BudgetCategory fromBackend(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'gustos':
        return BudgetCategory.gustos;
      case 'ahorro':
        return BudgetCategory.ahorro;
      case 'necesidades':
      default:
        return BudgetCategory.necesidades;
    }
  }
}

// si  n movimiento es:
enum TransactionType {
  egreso('Egreso (Gasto)'),
  ingreso('Ingreso');

  final String label;
  const TransactionType(this.label);

  bool get isExpense => this == TransactionType.egreso;

  // exacto para el backend
  String get backendValue => isExpense ? 'Gasto' : 'Ingreso';

  // texto del backend a TransactionType
  static TransactionType fromBackend(String raw) {
    return raw.trim().toLowerCase() == 'ingreso'
        ? TransactionType.ingreso
        : TransactionType.egreso;
  }
}

/// historial y sus filtros de ovimientos `TransactionsScreen`
enum TransactionHistoryFilter {
  todos,
  soloEgresos,
  soloIngresos,
  necesidades,
  gustos,
  ahorro,
}

/// guarada el presupuesto y %
/// como variables para enviarlo más fácil a la DB
class BudgetConfig {
  final double monthlyIncome;
  final int needsPercent;
  final int wantsPercent;
  final int savingsPercent;
  final String currencyCode;

  const BudgetConfig({
    this.monthlyIncome = 2400.0,
    this.needsPercent = 50,
    this.wantsPercent = 30,
    this.savingsPercent = 20,
    this.currencyCode = 'MXN',
  });

  // construye el presupuesto desde el json de GET/PUT /api/budget
  factory BudgetConfig.fromJson(Map<String, dynamic> json) {
    return BudgetConfig(
      monthlyIncome: (json['monthly_income'] as num?)?.toDouble() ?? 2400.0,
      needsPercent: (json['needs_percent'] as num?)?.toInt() ?? 50,
      wantsPercent: (json['wants_percent'] as num?)?.toInt() ?? 30,
      savingsPercent: (json['savings_percent'] as num?)?.toInt() ?? 20,
      currencyCode: (json['currency_code'] as String?) ?? 'MXN',
    );
  }

  // serializa el presupuesto completo a formato json
  Map<String, dynamic> toJson() {
    return {
      'monthly_income': monthlyIncome,
      'needs_percent': needsPercent,
      'wants_percent': wantsPercent,
      'savings_percent': savingsPercent,
      'currency_code': currencyCode,
    };
  }

  int get totalPercent => needsPercent + wantsPercent + savingsPercent;
  bool get isValidPercentSplit => totalPercent == 100;

  String get splitLabel => '$needsPercent / $wantsPercent / $savingsPercent';
  String get compactSplitLabel => '$needsPercent/$wantsPercent/$savingsPercent';

  int percentFor(BudgetCategory category) {
    switch (category) {
      case BudgetCategory.necesidades:
        return needsPercent;
      case BudgetCategory.gustos:
        return wantsPercent;
      case BudgetCategory.ahorro:
        return savingsPercent;
    }
  }

  double limitFor(BudgetCategory category) {
    return monthlyIncome * (percentFor(category) / 100.0);
  }

  BudgetConfig copyWith({
    double? monthlyIncome,
    int? needsPercent,
    int? wantsPercent,
    int? savingsPercent,
    String? currencyCode,
  }) {
    return BudgetConfig(
      monthlyIncome: monthlyIncome ?? this.monthlyIncome,
      needsPercent: needsPercent ?? this.needsPercent,
      wantsPercent: wantsPercent ?? this.wantsPercent,
      savingsPercent: savingsPercent ?? this.savingsPercent,
      currencyCode: currencyCode ?? this.currencyCode,
    );
  }
}

/// cards categorias
class CategoryBudgetSummary {
  final BudgetCategory category;
  final int targetPercent;
  final double allocatedAmount;
  final double netSpentAmount;

  const CategoryBudgetSummary({
    required this.category,
    required this.targetPercent,
    required this.allocatedAmount,
    required this.netSpentAmount,
  });

  double get remainingAmount =>
      (allocatedAmount - netSpentAmount).clamp(0.0, double.infinity);

  double get usageRatio => allocatedAmount <= 0
      ? 0.0
      : (netSpentAmount / allocatedAmount).clamp(0.0, 1.0);
}

// un movimiento individual (gasto o ingreso) formateado para backend/BD.
class TransactionItem {
  final String id;
  final double amount;
  final String concept;
  final BudgetCategory category;
  final TransactionType type;
  final String paymentMethod;
  final DateTime createdAt;
  final String sourceLabel;
  // true cuando gemini marca traspasos o pagos propios como IGNORAR
  final bool isIgnored;

  const TransactionItem({
    required this.id,
    required this.amount,
    required this.concept,
    required this.category,
    required this.type,
    required this.paymentMethod,
    required this.createdAt,
    this.sourceLabel = 'Manual',
    this.isIgnored = false,
  });

  // mapea una fila de sqlite o respuesta ia a TransactionItem
  factory TransactionItem.fromJson(Map<String, dynamic> json) {
    final String rawCategory = (json['categoria'] ?? 'Necesidades')
        .toString()
        .trim();
    final bool ignored = rawCategory.toUpperCase() == 'IGNORAR';

    return TransactionItem(
      id: json['id']?.toString() ?? '',
      amount: (json['monto'] as num?)?.toDouble() ?? 0.0,
      concept: (json['concepto'] ?? '').toString(),
      category: BudgetCategory.fromBackend(rawCategory),
      type: TransactionType.fromBackend((json['tipo'] ?? 'Gasto').toString()),
      paymentMethod: (json['metodo_pago'] ?? 'Efectivo').toString(),
      createdAt:
          DateTime.tryParse((json['fecha'] ?? '').toString()) ?? DateTime.now(),
      sourceLabel: (json['source'] ?? 'Manual').toString(),
      isIgnored: ignored,
    );
  }
}

/// Resumen completo del Dashboard
class DashboardSummary {
  final BudgetConfig config;
  final double totalNetSpent;
  final double totalRemaining;
  final double spentRatio;
  final double freeRatio;
  final List<CategoryBudgetSummary> categories;

  const DashboardSummary({
    required this.config,
    required this.totalNetSpent,
    required this.totalRemaining,
    required this.spentRatio,
    required this.freeRatio,
    required this.categories,
  });
}

//estado de conexion

class ServerConnectionStatus {
  final bool isConnected;
  final bool isChecking;
  final int? latencyMs;
  final String statusMessage;

  const ServerConnectionStatus({
    this.isConnected = false,
    this.isChecking = false,
    this.latencyMs,
    this.statusMessage = 'No hay conexión activa con tu servidor vía Tailscale',
  });

  ServerConnectionStatus copyWith({
    bool? isConnected,
    bool? isChecking,
    int? latencyMs,
    bool clearLatency = false,
    String? statusMessage,
  }) {
    return ServerConnectionStatus(
      isConnected: isConnected ?? this.isConnected,
      isChecking: isChecking ?? this.isChecking,
      latencyMs: clearLatency ? null : (latencyMs ?? this.latencyMs),
      statusMessage: statusMessage ?? this.statusMessage,
    );
  }
}
