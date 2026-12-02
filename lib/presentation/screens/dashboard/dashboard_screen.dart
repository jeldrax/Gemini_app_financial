import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gemini_app/infrastructure/models/finance_models.dart';
import 'package:gemini_app/presentation/providers/finance/finance_template_provider.dart';
import 'package:gemini_app/presentation/widgets/finance_scaffold.dart';
import 'package:gemini_app/presentation/widgets/transaction_list_tile.dart';
import 'package:go_router/go_router.dart';

// resumen principal desde riverpod
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    // sincroniza al abrir si falta conexion
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final conn = ref.read(connectionStatusProvider);
      if (!conn.isConnected && !conn.isChecking) {
        ref.read(financeControllerProvider.notifier).syncAll();
      }
    });
  }

  // snackbar unico de estado
  void _showSnackBar(String message, {bool isError = false}) {
    final colorScheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? colorScheme.errorContainer : null,
          content: Text(
            message,
            style: isError
                ? TextStyle(color: colorScheme.onErrorContainer)
                : null,
          ),
        ),
      );
  }

  // sincronizacion manual
  Future<void> _syncNow() async {
    final bool ok =
        await ref.read(financeControllerProvider.notifier).syncAll();
    if (!mounted) return;
    if (ok) {
      _showSnackBar('Datos sincronizados con tu servidor TrueNAS.');
    } else {
      _showSnackBar(
        'No se pudo conectar con TrueNAS. Verifica Tailscale.',
        isError: true,
      );
    }
  }

  // confirma y borra movimiento
  Future<void> _confirmDelete(TransactionItem item) async {
    final colorScheme = Theme.of(context).colorScheme;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        title: const Text('Eliminar movimiento'),
        content: Text(
          '¿Deseas eliminar "${item.concept}" (${formatCurrency(item.amount)})? Se recalculará tu balance mensual.',
          style: TextStyle(color: colorScheme.onSurfaceVariant, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: FinanceAccentColors.expenseActiveBg,
              foregroundColor: FinanceAccentColors.expenseActiveText,
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(financeControllerProvider.notifier)
          .deleteTransaction(item.id);
      if (!mounted) return;
      _showSnackBar('Movimiento eliminado y saldo actualizado.');
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(dashboardSummaryProvider);
    final connection = ref.watch(connectionStatusProvider);
    final transactions = ref.watch(transactionsProvider);
    final actionState = ref.watch(financeControllerProvider);

    return FinanceScaffold(
      activeTab: FinanceNavTab.dashboard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!connection.isConnected) ...[
            _OfflineStatusBanner(
              message: connection.statusMessage,
              isSyncing: connection.isChecking || actionState.isSyncing,
              onSyncPressed: _syncNow,
            ),
            const SizedBox(height: 16),
          ],
          _HeroBalanceCard(
            summary: summary,
            onRegisterPressed: () => context.pushReplacement('/transactions'),
          ),
          const SizedBox(height: 20),
          _SectionLabel(
            'DESGLOSE PRESUPUESTAL ${summary.config.splitLabel}',
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < summary.categories.length; i++) ...[
            _CategoryBreakdownCard(item: summary.categories[i]),
            if (i < summary.categories.length - 1) const SizedBox(height: 12),
          ],
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const _SectionLabel('ÚLTIMOS MOVIMIENTOS'),
              TextButton.icon(
                onPressed: () => context.pushReplacement('/transactions'),
                style: TextButton.styleFrom(
                  foregroundColor: FinanceAccentColors.primaryBlue,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: const Text(
                  'Registrar / Ver todo',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (transactions.isEmpty)
            _EmptyMovementsCard(
              onAddPressed: () => context.pushReplacement('/transactions'),
            )
          else
            FinanceCard(
              padding: EdgeInsets.zero,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: transactions.length > 5 ? 5 : transactions.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: Theme.of(
                    context,
                  ).colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                itemBuilder: (context, index) {
                  final item = transactions[index];
                  return TransactionListTile(
                    item: item,
                    onDelete: item.id.isEmpty
                        ? null
                        : () => _confirmDelete(item),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _OfflineStatusBanner extends StatelessWidget {
  final String message;
  final bool isSyncing;
  final VoidCallback onSyncPressed;

  const _OfflineStatusBanner({
    required this.message,
    required this.isSyncing,
    required this.onSyncPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: FinanceAccentColors.offlineBannerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: FinanceAccentColors.offlineBannerBorder.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 20,
            color: FinanceAccentColors.offlineBannerIcon,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.3,
                fontWeight: FontWeight.w500,
                color: FinanceAccentColors.offlineBannerText,
              ),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: isSyncing ? null : onSyncPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.black.withValues(alpha: 0.28),
              foregroundColor: FinanceAccentColors.offlineBannerText,
              side: BorderSide(
                color: FinanceAccentColors.offlineBannerBorder.withValues(
                  alpha: 0.35,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              minimumSize: const Size(0, 40),
            ),
            icon: isSyncing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: FinanceAccentColors.offlineBannerText,
                    ),
                  )
                : const Icon(Icons.sync_rounded, size: 16),
            label: Text(
              isSyncing ? 'Sincronizando...' : 'Sincronizar',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroBalanceCard extends StatelessWidget {
  final DashboardSummary summary;
  final VoidCallback onRegisterPressed;

  const _HeroBalanceCard({
    required this.summary,
    required this.onRegisterPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final config = summary.config;
    final int freePercent = (summary.freeRatio * 100).round();

    return FinanceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SALDO RESTANTE DISPONIBLE',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 6,
            children: [
              Text(
                formatCurrency(summary.totalRemaining),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.1,
                  color: colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  config.currencyCode,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              children: [
                const TextSpan(text: 'Gasto neto acumulado: '),
                TextSpan(
                  text: formatCurrency(summary.totalNetSpent),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                TextSpan(
                  text:
                      ' de ${formatCurrency(config.monthlyIncome)} ${config.currencyCode} (${(summary.spentRatio * 100).toStringAsFixed(1)}%)',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: onRegisterPressed,
              style: FilledButton.styleFrom(
                backgroundColor: FinanceAccentColors.primaryBlueStrong,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
              label: const Text(
                'Registrar Ingreso / Egreso',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'DISTRIBUCIÓN ${config.splitLabel}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '$freePercent% libre',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: FinanceAccentColors.primaryBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 10,
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
              child: Row(
                children: [
                  for (int i = 0; i < summary.categories.length; i++) ...[
                    Expanded(
                      flex: summary.categories[i].targetPercent > 0
                          ? summary.categories[i].targetPercent
                          : 1,
                      child: _DistributionBarSegment(
                        category: summary.categories[i],
                      ),
                    ),
                    if (i < summary.categories.length - 1)
                      const SizedBox(width: 2.5),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final cat in summary.categories)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cat.category.accentColor,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${cat.targetPercent}% ${cat.category.shortLabel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatCurrency(cat.remainingAmount, decimals: 0),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DistributionBarSegment extends StatelessWidget {
  final CategoryBudgetSummary category;

  const _DistributionBarSegment({required this.category});

  @override
  Widget build(BuildContext context) {
    final Color accent = category.category.accentColor;
    final double remainingFactor = (1.0 - category.usageRatio).clamp(0.0, 1.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: accent.withValues(alpha: 0.25)),
        FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: remainingFactor,
          child: Container(color: accent),
        ),
      ],
    );
  }
}

class _CategoryBreakdownCard extends StatelessWidget {
  final CategoryBudgetSummary item;

  const _CategoryBreakdownCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final Color accent = item.category.accentColor;

    return FinanceCard(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Icon(
                  item.category.icon,
                  size: 21,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.category.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.category.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Text(
                  'Meta ${item.targetPercent}%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: item.usageRatio,
              minHeight: 8,
              backgroundColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  children: [
                    const TextSpan(text: 'Gasto neto: '),
                    TextSpan(
                      text: formatCurrency(item.netSpentAmount),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'Restante: ${formatCurrency(item.remainingAmount)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyMovementsCard extends StatelessWidget {
  final VoidCallback onAddPressed;

  const _EmptyMovementsCard({required this.onAddPressed});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return FinanceCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 24,
              color: FinanceAccentColors.primaryBlue,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Aún no has registrado ingresos ni egresos.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Todos los movimientos son 100% manuales (formulario directo, texto o voz).',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onAddPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.35,
              ),
              foregroundColor: FinanceAccentColors.primaryBlue,
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.55),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text(
              'Agregar Movimiento',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
