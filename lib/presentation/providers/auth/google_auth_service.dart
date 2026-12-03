import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Resultado de un intento de iniciar sesión o registrarse con Google mediante Firebase.
/// Indica si fue exitoso (`credential`), si el usuario canceló (`cancelled`) o si hubo error (`errorMessage`).
class GoogleAuthResult {
  final UserCredential? credential;
  final bool cancelled;
  final String? errorMessage;

  const GoogleAuthResult._({
    this.credential,
    this.cancelled = false,
    this.errorMessage,
  });

  const GoogleAuthResult.success(UserCredential credential)
      : this._(credential: credential);

  const GoogleAuthResult.cancelled() : this._(cancelled: true);

  const GoogleAuthResult.failure(String message)
      : this._(errorMessage: message);

  bool get isSuccess => credential != null;
}

/// Servicio compartido para iniciar sesión o crear una cuenta nueva con Google en Firebase.
/// En Web usa `signInWithPopup` y en Android/iOS usa el selector nativo de `google_sign_in`
/// (evitando Chrome Custom Tabs y el error de `missing initial state` en Android).
class GoogleAuthService {
  const GoogleAuthService._();

  static bool _googleSignInInitialized = false;

  static const _cancelledErrorCodes = <String>{
    'web-context-canceled',
    'popup-closed-by-user',
    'cancelled-popup-request',
    'canceled',
    'user-cancelled',
  };

  static Future<void> _ensureInitialized() async {
    if (_googleSignInInitialized) return;
    await GoogleSignIn.instance.initialize();
    _googleSignInInitialized = true;
  }

  static Future<GoogleAuthResult> signInWithGoogle() async {
    if (Firebase.apps.isEmpty) {
      return const GoogleAuthResult.failure(
        'Firebase no está inicializado correctamente.',
      );
    }

    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()
          ..addScope('email')
          ..addScope('profile')
          ..setCustomParameters({'prompt': 'select_account'});
        final UserCredential credential =
            await FirebaseAuth.instance.signInWithPopup(provider);
        return GoogleAuthResult.success(credential);
      }

      // Flujo nativo Android/iOS con Credential Manager (sin abrir Chrome)
      await _ensureInitialized();
      final GoogleSignInAccount account =
          await GoogleSignIn.instance.authenticate(
        scopeHint: const <String>['email', 'profile'],
      );

      final String? idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        return const GoogleAuthResult.failure(
          'Google no devolvió un token de identidad válido.',
        );
      }

      final OAuthCredential oauthCredential = GoogleAuthProvider.credential(
        idToken: idToken,
      );
      final UserCredential credential =
          await FirebaseAuth.instance.signInWithCredential(oauthCredential);
      return GoogleAuthResult.success(credential);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const GoogleAuthResult.cancelled();
      }
      return GoogleAuthResult.failure(_mapGoogleSignInException(e));
    } on FirebaseAuthException catch (e) {
      if (_cancelledErrorCodes.contains(e.code)) {
        return const GoogleAuthResult.cancelled();
      }
      return GoogleAuthResult.failure(_mapGoogleAuthError(e));
    } on UnsupportedError {
      return const GoogleAuthResult.failure(
        'El inicio de sesión con Google no está disponible en esta plataforma.',
      );
    } catch (_) {
      return const GoogleAuthResult.failure(
        'No se pudo completar la autenticación con Google.',
      );
    }
  }

  static Future<void> signOut() async {
    if (kIsWeb || !_googleSignInInitialized) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Ignora si no había sesión activa de Google
    }
  }

  static String _mapGoogleSignInException(GoogleSignInException e) {
    switch (e.code) {
      case GoogleSignInExceptionCode.interrupted:
        return 'El inicio de sesión con Google fue interrumpido. Intenta de nuevo.';
      case GoogleSignInExceptionCode.clientConfigurationError:
      case GoogleSignInExceptionCode.providerConfigurationError:
        return 'Falta configurar el SHA-1 o el cliente OAuth de Android en Firebase Console.';
      case GoogleSignInExceptionCode.uiUnavailable:
        return 'No se pudo abrir el selector de cuentas de Google en este dispositivo.';
      default:
        return e.description ?? 'No se pudo iniciar sesión con Google.';
    }
  }

  static String _mapGoogleAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'account-exists-with-different-credential':
        return 'Ya existe una cuenta con este correo usando otro método de acceso.';
      case 'operation-not-allowed':
        return 'El acceso con Google no está habilitado en Firebase.';
      case 'user-disabled':
        return 'Esta cuenta ha sido deshabilitada.';
      case 'network-request-failed':
        return 'Sin conexión a internet. Verifica tu red.';
      case 'popup-blocked':
        return 'El navegador bloqueó la ventana emergente de Google.';
      case 'too-many-requests':
        return 'Demasiados intentos. Intenta nuevamente más tarde.';
      default:
        return e.message ?? 'Error al continuar con Google.';
    }
  }
}
