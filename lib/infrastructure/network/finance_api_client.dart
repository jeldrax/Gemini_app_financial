import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:gemini_app/infrastructure/models/finance_models.dart';

// resultado del check
class HealthCheckResult {
  final bool isOnline;
  final int latencyMs;
  final String message;

  const HealthCheckResult({
    required this.isOnline,
    required this.latencyMs,
    required this.message,
  });
}

// cliente http para comunicarse con el backend de gemini
class FinanceApiClient {
  late final Dio _dio;

  FinanceApiClient() {
    // lee la url base de .env solo si dotenv ya fue inicializado y quita / final
    final String rawBaseUrl = dotenv.isInitialized
        ? (dotenv.env['ENDPOINT_API'] ?? '').trim()
        : '';
    final String baseUrl = rawBaseUrl.replaceAll(RegExp(r'/+$'), '');

    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 25),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    // interceptro  para autenticar a cada request
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (Firebase.apps.isNotEmpty) {
            final String? token = await FirebaseAuth.instance.currentUser
                ?.getIdToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  // traductor de errores nes o tail
  String _extractErrorMessage(DioException e, String fallback) {
    final dynamic data = e.response?.data;
    if (data is Map && data['message'] != null) {
      final dynamic msg = data['message'];
      return msg is List ? msg.join(', ') : msg.toString();
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return 'Sin conexión con el servidor TrueNAS. Verifica Tailscale.';
    }
    return fallback;
  }

  // medidor del check de salud y latencia del backend
  Future<HealthCheckResult> checkHealth() async {
    if ((_dio.options.baseUrl).isEmpty) {
      return const HealthCheckResult(
        isOnline: false,
        latencyMs: 0,
        message: 'ENDPOINT_API no configurado en .env',
      );
    }
    final Stopwatch sw = Stopwatch()..start();
    try {
      final Response<dynamic> res = await _dio.get<dynamic>('/health');
      sw.stop();
      final int code = res.statusCode ?? 500;
      final bool ok = code >= 200 && code < 300;
      return HealthCheckResult(
        isOnline: ok,
        latencyMs: sw.elapsedMilliseconds,
        message: ok
            ? 'Servidor operativo (${sw.elapsedMilliseconds} ms)'
            : 'El servidor respondió HTTP $code',
      );
    } catch (_) {
      sw.stop();
      return HealthCheckResult(
        isOnline: false,
        latencyMs: sw.elapsedMilliseconds,
        message: 'No hay conexión activa con tu servidor vía Tailscale',
      );
    }
  }

  // obtiene el presupuesto del usuario
  Future<BudgetConfig> fetchBudget() async {
    try {
      final Response<Map<String, dynamic>> res = await _dio
          .get<Map<String, dynamic>>('/budget');
      return BudgetConfig.fromJson(res.data ?? const <String, dynamic>{});
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(e, 'No se pudo cargar el presupuesto.'),
      );
    }
  }

  // actualiza presupuesto solo los 4 campos permitidos | UpdateBudgetDto
  Future<BudgetConfig> updateBudget(BudgetConfig config) async {
    try {
      final Map<String, dynamic> payload = {
        'monthly_income': config.monthlyIncome,
        'needs_percent': config.needsPercent,
        'wants_percent': config.wantsPercent,
        'savings_percent': config.savingsPercent,
      };
      final Response<Map<String, dynamic>> res = await _dio
          .put<Map<String, dynamic>>('/budget', data: payload);
      return BudgetConfig.fromJson(res.data ?? config.toJson());
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(e, 'No se pudo guardar la configuración.'),
      );
    }
  }

  // gasto del mes por categorias
  Future<Map<BudgetCategory, double>> fetchMonthlyNetSpend() async {
    try {
      final Response<Map<String, dynamic>> res = await _dio
          .get<Map<String, dynamic>>('/dashboard/net-spend');
      final Map<String, dynamic> raw = res.data ?? const <String, dynamic>{};
      return {
        BudgetCategory.necesidades:
            (raw['Necesidades'] as num?)?.toDouble() ?? 0.0,
        BudgetCategory.gustos: (raw['Gustos'] as num?)?.toDouble() ?? 0.0,
        BudgetCategory.ahorro: (raw['Ahorro'] as num?)?.toDouble() ?? 0.0,
      };
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(e, 'No se pudo calcular el gasto neto mensual.'),
      );
    }
  }

  // desacarga transacciones recientes de sqlite
  Future<List<TransactionItem>> fetchTransactions({int limit = 100}) async {
    try {
      final Response<List<dynamic>> res = await _dio.get<List<dynamic>>(
        '/transactions',
        queryParameters: {'limite': limit},
      );
      return (res.data ?? const <dynamic>[])
          .map(
            (dynamic e) => TransactionItem.fromJson(e as Map<String, dynamic>),
          )
          .toList();
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(
          e,
          'No se pudo cargar el historial de movimientos.',
        ),
      );
    }
  }

  //  ingreso o gasto manual sin gemini
  Future<TransactionItem> createManualTransaction({
    required double amount,
    required String concept,
    required BudgetCategory category,
    required TransactionType type,
    required String paymentMethod,
  }) async {
    try {
      final Response<Map<String, dynamic>> res = await _dio
          .post<Map<String, dynamic>>(
            '/transactions/manual',
            data: {
              'monto': amount,
              'concepto': concept.trim(),
              'categoria': category.title,
              'tipo': type.backendValue,
              'metodo_pago': paymentMethod.trim(),
            },
          );
      return TransactionItem.fromJson(res.data ?? const <String, dynamic>{});
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(e, 'No se pudo guardar el movimiento.'),
      );
    }
  }

  // elimina transaccion por id
  Future<void> deleteTransaction(String id) async {
    try {
      await _dio.delete<dynamic>('/transactions/$id');
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(e, 'No se pudo eliminar el movimiento.'),
      );
    }
  }

  // envia texto libre a gemini para extraer y guardar el movimiento
  Future<TransactionItem> ingestText(String texto) async {
    try {
      final Response<Map<String, dynamic>> res = await _dio
          .post<Map<String, dynamic>>(
            '/transactions/ingest-text',
            data: {'texto': texto.trim()},
          );
      return TransactionItem.fromJson(res.data ?? const <String, dynamic>{});
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(e, 'Gemini no detectó un gasto válido.'),
      );
    }
  }

  // sube audio .m4a (MIME estandar audio/mp4) como multipart para procesarlo con gemini
  Future<TransactionItem> ingestVoice(String audioFilePath) async {
    try {
      final FormData formData = FormData.fromMap({
        'mime_type': 'audio/mp4',
        'audio': await MultipartFile.fromFile(
          audioFilePath,
          filename: 'voice.m4a',
        ),
      });
      final Response<Map<String, dynamic>> res = await _dio
          .post<Map<String, dynamic>>(
            '/transactions/ingest-voice',
            data: formData,
            options: Options(contentType: 'multipart/form-data'),
          );
      return TransactionItem.fromJson(res.data ?? const <String, dynamic>{});
    } on DioException catch (e) {
      throw Exception(
        _extractErrorMessage(e, 'No se pudo procesar la nota de voz.'),
      );
    }
  }
}
