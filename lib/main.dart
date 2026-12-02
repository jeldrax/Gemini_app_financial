import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import 'package:gemini_app/config/router/app_router.dart';
import 'package:gemini_app/config/theme/app_theme.dart';
import 'package:gemini_app/firebase_options.dart';
import 'package:gemini_app/presentation/widgets/biometric_lock_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load();

  // debugPrint(dotenv.env['ENDPOINT_API']);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint(' Firebase initialized: ${Firebase.app().name}');
  } catch (e) {
    debugPrint(' Error initializing Firebase: $e');
  }

  AppTheme.setSystemUIOverlayStyle(isDarkMode: true);

  runApp(const ProviderScope(child: GeminiApp()));
}

class GeminiApp extends ConsumerStatefulWidget {
  const GeminiApp({super.key});

  @override
  ConsumerState<GeminiApp> createState() => _GeminiAppState();
}

class _GeminiAppState extends ConsumerState<GeminiApp>
    with WidgetsBindingObserver {
  final LocalAuthentication _localAuth = LocalAuthentication();
  StreamSubscription<User?>? _authSub;

  bool _hasSession = false;
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _wentToBackground = false;
  String? _authError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // si en firebase ya tiene sesion guardada
    final initialUser = Firebase.apps.isNotEmpty
        ? FirebaseAuth.instance.currentUser
        : null;
    _hasSession = initialUser != null;

    // bloquea / pide huella solo si hay sesion
    if (_hasSession) {
      _isLocked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _authenticateBiometric();
      });
    }

    // esta atento a cambios de sesion de firebase para bloquear o desbloquear la app
    if (Firebase.apps.isNotEmpty) {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (!mounted) return;
        final loggedIn = user != null;
        if (!loggedIn) {
          setState(() {
            _hasSession = false;
            _isLocked = false;
            _authError = null;
          });
        } else if (!_hasSession) {
          // recien logueado en /login: entra directo sin pedir huella doble
          setState(() {
            _hasSession = true;
            _isLocked = false;
            _authError = null;
          });
        }
      });
    }
  }

  //el cierre para que no sature el dispositivo del usuario
  @override
  void dispose() {
    _authSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // sale si no hay sesion o esta el modal
    if (!_hasSession || _isAuthenticating) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wentToBackground = true; //para que no me bloquee al ver las notis
      if (!_isLocked) {
        setState(() {
          _isLocked = true;
          _authError = null;
        });
      } // volvio a foco y si estaba en background, pide huella
    } else if (state == AppLifecycleState.resumed && _wentToBackground) {
      _wentToBackground = false;
      setState(() => _isLocked = true);
      _authenticateBiometric();
    }
  }

  // lanzador de la autenticación biometrica
  Future<void> _authenticateBiometric() async {
    if (_isAuthenticating || !_hasSession) return;

    setState(() {
      _isAuthenticating = true;
      _authError = null;
    });

    try {
      final isSupported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;

      if (!isSupported && !canCheck) {
        if (mounted) setState(() => _isLocked = false);
        return;
      }

      final authenticated = await _localAuth.authenticate(
        localizedReason:
            'Verifica tu huella digital para acceder a tus finanzas.',
        persistAcrossBackgrounding: true,
        biometricOnly: false,
      );

      if (!mounted) return;
      setState(() {
        _isLocked = !authenticated;
        if (!authenticated) {
          _authError =
              'Verificación cancelada o no reconocida. Intenta de nuevo.';
        }
      }); //casos de seguridad de cada dispositivo
    } on MissingPluginException {
      if (mounted) setState(() => _isLocked = false);
    } on LocalAuthException catch (e) {
      if (!mounted) return;
      // no tiene algun metodo de desbloqueo configurado
      if (e.code == LocalAuthExceptionCode.noCredentialsSet ||
          e.code == LocalAuthExceptionCode.noBiometricHardware) {
        setState(() => _isLocked = false);
        return;
      }
      setState(() {
        _isLocked = true;
        _authError =
            'Error biométrico (${e.code.name}). Reintenta para desbloquear.';
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLocked = true;
        _authError =
            'Error biométrico (${e.code}). Reintenta para desbloquear.';
      });
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (mounted) {
        setState(() => _isAuthenticating = false);
      }
    }
  }

  // cierra sesion desde la pantalla de bloqueo para cambiar cuenta
  Future<void> _signOutFromLock() async {
    if (Firebase.apps.isEmpty) return;
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: AppTheme(isDarkMode: true).getTheme(),
      builder: (context, child) {
        // superpone el candado sobre cualquier pantalla
        return Stack(
          children: [
            ?child, // if (child != null) child,
            if (_hasSession && _isLocked)
              Positioned.fill(
                child: BiometricLockView(
                  isAuthenticating: _isAuthenticating,
                  errorMessage: _authError,
                  onRetryAuth: _authenticateBiometric,
                  onSignOut: _signOutFromLock,
                ),
              ),
          ],
        );
      },
    );
  }
}
