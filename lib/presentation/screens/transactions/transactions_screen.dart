import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gemini_app/infrastructure/models/finance_models.dart';
import 'package:gemini_app/presentation/providers/finance/finance_template_provider.dart';
import 'package:gemini_app/presentation/widgets/finance_scaffold.dart';
import 'package:gemini_app/presentation/widgets/transaction_list_tile.dart';

// captura ia, registro manual e historial
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  static const List<String> _paymentMethods = [
    'Efectivo',
    'Tarjeta de Débito',
    'Tarjeta de Crédito',
    'Transferencia',
  ];

  final _aiTextCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _conceptCtrl = TextEditingController();

  TransactionType _selectedType = TransactionType.egreso;
  BudgetCategory _selectedCategory = BudgetCategory.necesidades;
  String _selectedMethod = _paymentMethods.first;

  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  @override
  void dispose() {
    _recordTimer?.cancel();
    _aiTextCtrl.dispose();
    _amountCtrl.dispose();
    _conceptCtrl.dispose();
    super.dispose();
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

  // formatea segundos a mm:ss
  String _formatElapsed(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  // inicia o detiene grabacion y purga temporal
  Future<void> _toggleVoiceRecording() async {
    final recorder = ref.read(voiceRecorderServiceProvider);

    if (!_isRecording) {
      final started = await recorder.startRecording();
      if (!mounted) return;
      if (!started) {
        _showSnackBar(
          'Permiso de micrófono denegado en Android.',
          isError: true,
        );
        return;
      }
      _recordTimer?.cancel();
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });
      return;
    }

    _recordTimer?.cancel();
    setState(() => _isRecording = false);
    String? audioPath;
    try {
      audioPath = await recorder.stopRecording();
      if (audioPath == null || audioPath.isEmpty) {
        if (mounted) {
          _showSnackBar('No se capturó audio suficiente.', isError: true);
        }
        return;
      }
      final item = await ref
          .read(financeControllerProvider.notifier)
          .ingestVoice(audioPath);
      if (!mounted) return;
      if (item.isIgnored) {
        _showSnackBar(
          'Movimiento omitido por regla antiduplicidad (${item.concept}).',
        );
      } else {
        _showSnackBar(
          'Voz registrada: ${item.concept} (${formatCurrency(item.amount)}).',
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      await recorder.purgeTemporaryAudio(audioPath);
    }
  }

  // envia texto libre a gemini
  Future<void> _submitAiText() async {
    final text = _aiTextCtrl.text.trim();
    if (text.length < 3) {
      _showSnackBar('Describe el movimiento antes de analizar.', isError: true);
      return;
    }
    FocusScope.of(context).unfocus();
    try {
      final item = await ref
          .read(financeControllerProvider.notifier)
          .ingestText(text);
      if (!mounted) return;
      if (item.isIgnored) {
        _showSnackBar(
          'Omitido por regla antiduplicidad (IGNORAR): ${item.concept}.',
        );
      } else {
        _aiTextCtrl.clear();
        _showSnackBar(
          'Registrado con IA: ${item.concept} (${formatCurrency(item.amount)}).',
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  // guarda movimiento manual exacto
  Future<void> _submitManual() async {
    final parsed =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.'));
    final concept = _conceptCtrl.text.trim();

    if (parsed == null || parsed <= 0) {
      _showSnackBar('Ingresa un monto mayor a 0.', isError: true);
      return;
    }
    if (concept.length < 2) {
      _showSnackBar('El concepto debe tener al menos 2 letras.', isError: true);
      return;
    }

    FocusScope.of(context).unfocus();
    try {
      await ref
          .read(financeControllerProvider.notifier)
          .addManualTransaction(
            amount: parsed,
            concept: concept,
            category: _selectedCategory,
            type: _selectedType,
            paymentMethod: _selectedMethod,
          );
      if (!mounted) return;
      _amountCtrl.clear();
      _conceptCtrl.clear();
      _showSnackBar('Movimiento guardado en TrueNAS.');
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(
        e.toString().replaceFirst('Exception: ', ''),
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
          '¿Deseas eliminar "${item.concept}" (${formatCurrency(item.amount)})?',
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
      _showSnackBar('Movimiento eliminado.');
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  String _filterLabel(
    TransactionHistoryFilter filter,
    BudgetConfig config,
  ) {
    switch (filter) {
      case TransactionHistoryFilter.todos:
        return 'Todos';
      case TransactionHistoryFilter.soloEgresos:
        return 'Solo Egresos';
      case TransactionHistoryFilter.soloIngresos:
        return 'Solo Ingresos';
      case TransactionHistoryFilter.necesidades:
        return '${config.needsPercent}% Necesidades';
      case TransactionHistoryFilter.gustos:
        return '${config.wantsPercent}% Gustos';
      case TransactionHistoryFilter.ahorro:
        return '${config.savingsPercent}% Ahorro';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final budgetConfig = ref.watch(budgetConfigProvider);
    final activeFilter = ref.watch(transactionFilterProvider);
    final filteredTransactions = ref.watch(filteredTransactionsProvider);
    final actionState = ref.watch(financeControllerProvider);

    return FinanceScaffold(
      activeTab: FinanceNavTab.movements,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ingresos y Egresos',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Control 100% manual: formulario exacto o dictado rápido con IA.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),

          // captura rapida con ia
          FinanceCard(
            borderColor: FinanceAccentColors.primaryBlue.withValues(alpha: 0.38),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Material(
                      color: _isRecording
                          ? FinanceAccentColors.expenseActiveBg
                          : FinanceAccentColors.primaryBlue,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: actionState.isAnalyzingAi
                            ? null
                            : _toggleVoiceRecording,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            _isRecording
                                ? Icons.stop_rounded
                                : Icons.mic_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Captura Rápida con IA (Voz o Texto Libre)',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isRecording
                                ? 'Grabando nota de voz... ${_formatElapsed(_recordSeconds)} (toca Stop para enviar)'
                                : 'Dicta o escribe en lenguaje natural y Gemini clasificará el monto y la categoría ${budgetConfig.compactSplitLabel}.',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: _isRecording
                                  ? FinanceAccentColors.offlineBannerIcon
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: _isRecording
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _aiTextCtrl,
                  enabled: !actionState.isAnalyzingAi && !_isRecording,
                  style: TextStyle(color: colorScheme.onSurface, fontSize: 14),
                  decoration: _fieldDecoration(
                    colorScheme: colorScheme,
                    hintText: 'Ej. "Pagué 450 de luz en efectivo"...',
                    prefixIcon: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 20,
                      color: FinanceAccentColors.primaryBlue,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: (actionState.isAnalyzingAi || _isRecording)
                        ? null
                        : _submitAiText,
                    style: FilledButton.styleFrom(
                      backgroundColor: FinanceAccentColors.primaryBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    icon: actionState.isAnalyzingAi
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.bolt_rounded, size: 20),
                    label: Text(
                      actionState.isAnalyzingAi
                          ? 'Analizando con Gemini...'
                          : 'Analizar IA',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // registro manual exacto
          FinanceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.45,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                      child: const Icon(
                        Icons.edit_note_rounded,
                        size: 20,
                        color: FinanceAccentColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Registro Manual Exacto',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // selector egreso / ingreso
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _TypeToggleButton(
                          label: 'Egreso (Gasto)',
                          icon: Icons.arrow_downward_rounded,
                          selected: _selectedType == TransactionType.egreso,
                          activeBackground: FinanceAccentColors.expenseActiveBg,
                          activeForeground: FinanceAccentColors.expenseActiveText,
                          onTap: () => setState(
                            () => _selectedType = TransactionType.egreso,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _TypeToggleButton(
                          label: 'Ingreso',
                          icon: Icons.arrow_upward_rounded,
                          selected: _selectedType == TransactionType.ingreso,
                          activeBackground: FinanceAccentColors.primaryBlue
                              .withValues(alpha: 0.25),
                          activeForeground: FinanceAccentColors.primaryBlue,
                          activeBorderColor: FinanceAccentColors.primaryBlue,
                          onTap: () => setState(
                            () => _selectedType = TransactionType.ingreso,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // campo de monto
                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: _fieldDecoration(
                    colorScheme: colorScheme,
                    hintText: '0.00',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: 14, right: 6),
                      child: Text(
                        '\$',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 0,
                      minHeight: 0,
                    ),
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.45,
                            ),
                          ),
                        ),
                        child: Text(
                          budgetConfig.currencyCode,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 0,
                      minHeight: 0,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // campo de concepto
                TextField(
                  controller: _conceptCtrl,
                  style: TextStyle(color: colorScheme.onSurface, fontSize: 14),
                  decoration: _fieldDecoration(
                    colorScheme: colorScheme,
                    hintText: 'Concepto o motivo (ej. Supermercado)',
                    prefixIcon: Icon(
                      Icons.description_outlined,
                      size: 20,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // chips de categoria
                Text(
                  'Categoría ${budgetConfig.compactSplitLabel}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in BudgetCategory.values)
                      _SelectablePillChip(
                        label: '${cat.title} (${budgetConfig.percentFor(cat)}%)',
                        selected: _selectedCategory == cat,
                        selectedIcon: Icons.check_circle_rounded,
                        onTap: () => setState(() => _selectedCategory = cat),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // chips de metodo de pago
                Text(
                  'Método',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final method in _paymentMethods)
                      _SelectablePillChip(
                        label: method,
                        selected: _selectedMethod == method,
                        selectedIcon: Icons.payments_rounded,
                        onTap: () => setState(() => _selectedMethod = method),
                      ),
                  ],
                ),
                const SizedBox(height: 18),

                // boton guardar movimiento
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: actionState.isSubmittingTransaction
                        ? null
                        : _submitManual,
                    style: FilledButton.styleFrom(
                      backgroundColor: FinanceAccentColors.primaryBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    icon: actionState.isSubmittingTransaction
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 20,
                          ),
                    label: Text(
                      actionState.isSubmittingTransaction
                          ? 'Guardando...'
                          : 'Guardar Movimiento',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // filtros e historial
          Text(
            'FILTRAR HISTORIAL',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0;
                    i < TransactionHistoryFilter.values.length;
                    i++) ...[
                  _HistoryFilterChip(
                    label: _filterLabel(
                      TransactionHistoryFilter.values[i],
                      budgetConfig,
                    ),
                    selected:
                        activeFilter == TransactionHistoryFilter.values[i],
                    onTap: () => ref
                        .read(transactionFilterProvider.notifier)
                        .setFilter(TransactionHistoryFilter.values[i]),
                  ),
                  if (i < TransactionHistoryFilter.values.length - 1)
                    const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filteredTransactions.isEmpty)
            FinanceCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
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
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.45,
                        ),
                      ),
                    ),
                    child: Icon(
                      Icons.receipt_long_outlined,
                      size: 24,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No hay movimientos registrados que coincidan con el filtro.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          else
            FinanceCard(
              padding: EdgeInsets.zero,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredTransactions.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                itemBuilder: (context, index) {
                  final item = filteredTransactions[index];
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

  InputDecoration _fieldDecoration({
    required ColorScheme colorScheme,
    required String hintText,
    Widget? prefixIcon,
    BoxConstraints? prefixIconConstraints,
    Widget? suffixIcon,
    BoxConstraints? suffixIconConstraints,
  }) {
    const radius = BorderRadius.all(Radius.circular(12));
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
        fontSize: 14,
      ),
      filled: true,
      fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      prefixIcon: prefixIcon,
      prefixIconConstraints: prefixIconConstraints,
      suffixIcon: suffixIcon,
      suffixIconConstraints: suffixIconConstraints,
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: FinanceAccentColors.primaryBlue,
          width: 1.4,
        ),
      ),
    );
  }
}

class _TypeToggleButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color activeBackground;
  final Color activeForeground;
  final Color? activeBorderColor;
  final VoidCallback onTap;

  const _TypeToggleButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeBackground,
    required this.activeForeground,
    this.activeBorderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final Color foreground =
        selected ? activeForeground : colorScheme.onSurfaceVariant;

    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 44,
        decoration: BoxDecoration(
          color: selected ? activeBackground : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: selected && activeBorderColor != null
              ? Border.all(color: activeBorderColor!)
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectablePillChip extends StatelessWidget {
  final String label;
  final bool selected;
  final IconData selectedIcon;
  final VoidCallback onTap;

  const _SelectablePillChip({
    required this.label,
    required this.selected,
    required this.selectedIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? FinanceAccentColors.primaryBlue.withValues(alpha: 0.2)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? FinanceAccentColors.primaryBlue
                : colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(
                selectedIcon,
                size: 16,
                color: FinanceAccentColors.primaryBlue,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? const Color(0xFF93C5FD)
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _HistoryFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? FinanceAccentColors.primaryBlue
              : colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? FinanceAccentColors.primaryBlue
                : colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check_rounded, size: 16, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
