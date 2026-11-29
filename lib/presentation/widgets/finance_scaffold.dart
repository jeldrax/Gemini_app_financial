import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gemini_app/infrastructure/models/finance_models.dart';
import 'package:gemini_app/presentation/providers/finance/finance_template_provider.dart';
import 'package:go_router/go_router.dart';

/// Pestañas disponibles en la barra inferior compartida de las pantallas financieras.
enum FinanceNavTab {
  dashboard('/dashboard', 'Dashboard'),
  movements('/transactions', 'Movimientos'),
  security('/settings', 'Seguridad');

  final String route;
  final String label;
  const FinanceNavTab(this.route, this.label);
}

/// Contenedor base compartido por Dashboard, Movimientos y Seguridad (barra superior y barra inferior).
/// Hereda el Dark Mode de `AppTheme` y solo aplica los acentos de color necesarios.
class FinanceScaffold extends ConsumerWidget {
  final FinanceNavTab activeTab;
  final Widget child;

  const FinanceScaffold({
    super.key,
    required this.activeTab,
    required this.child,
  });

  void _navigateToTab(BuildContext context, FinanceNavTab target) {
    if (target == activeTab) return;
    context.pushReplacement(target.route);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final budgetConfig = ref.watch(budgetConfigProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Text(
          'FINANZAS ${budgetConfig.compactSplitLabel}',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
            color: colorScheme.onSurface,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _navigateToTab(context, FinanceNavTab.security),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: activeTab == FinanceNavTab.security
                      ? FinanceAccentColors.primaryBlue.withValues(alpha: 0.2)
                      : FinanceAccentColors.primaryBlueStrong,
                  border: Border.all(
                    color: FinanceAccentColors.primaryBlue.withValues(
                      alpha: activeTab == FinanceNavTab.security ? 0.5 : 0.35,
                    ),
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: activeTab == FinanceNavTab.security
                      ? FinanceAccentColors.primaryBlue
                      : Colors.white,
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: child,
            ),
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          border: Border(
            top: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _BottomNavItem(
                  icon: activeTab == FinanceNavTab.dashboard
                      ? Icons.pie_chart_rounded
                      : Icons.pie_chart_outline_rounded,
                  label: FinanceNavTab.dashboard.label,
                  selected: activeTab == FinanceNavTab.dashboard,
                  onTap: () => _navigateToTab(context, FinanceNavTab.dashboard),
                ),
                _BottomNavItem(
                  icon: activeTab == FinanceNavTab.movements
                      ? Icons.receipt_long_rounded
                      : Icons.receipt_long_outlined,
                  label: FinanceNavTab.movements.label,
                  selected: activeTab == FinanceNavTab.movements,
                  onTap: () => _navigateToTab(context, FinanceNavTab.movements),
                ),
                _BottomNavItem(
                  icon: activeTab == FinanceNavTab.security
                      ? Icons.shield_rounded
                      : Icons.shield_outlined,
                  label: FinanceNavTab.security.label,
                  selected: activeTab == FinanceNavTab.security,
                  onTap: () => _navigateToTab(context, FinanceNavTab.security),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final Color foreground = selected
        ? FinanceAccentColors.primaryBlue
        : colorScheme.onSurfaceVariant;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: foreground),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta reutilizable con bordes redondeados y color de superficie heredado del Dark Mode de `AppTheme`.
class FinanceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  const FinanceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
              borderColor ?? colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}
