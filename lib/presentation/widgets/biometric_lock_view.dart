import 'package:flutter/material.dart';
import 'package:gemini_app/infrastructure/models/finance_models.dart';

// bloqueo por huella si la sesion sigue activa
class BiometricLockView extends StatelessWidget {
  final bool isAuthenticating;
  final String? errorMessage;
  final VoidCallback onRetryAuth;
  final VoidCallback onSignOut;

  const BiometricLockView({
    super.key,
    required this.isAuthenticating,
    required this.errorMessage,
    required this.onRetryAuth,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: FinanceAccentColors.primaryBlue.withValues(
                          alpha: 0.16,
                        ),
                        border: Border.all(
                          color: FinanceAccentColors.primaryBlue,
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.fingerprint_rounded,
                        size: 42,
                        color: FinanceAccentColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Desbloqueo requerido',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tu sesión sigue activa. Verifica tu huella digital para ver tu balance y movimientos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer.withValues(
                            alpha: 0.4,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colorScheme.error.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          errorMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: isAuthenticating ? null : onRetryAuth,
                        style: FilledButton.styleFrom(
                          backgroundColor: FinanceAccentColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        icon: isAuthenticating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.fingerprint_rounded),
                        label: Text(
                          isAuthenticating
                              ? 'Verificando...'
                              : 'Desbloquear con huella',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: isAuthenticating ? null : onSignOut,
                      child: Text(
                        'Usar otra cuenta (Cerrar sesión)',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
