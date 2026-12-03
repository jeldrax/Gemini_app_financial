# FINANZAS 50/30/20 — Frontend Flutter (`gemini_app`)

Aplicación móvil Android en **Dark Mode (Material 3)** para control de finanzas personales bajo la regla configurable **50/30/20** (`Necesidades`, `Gustos`, `Ahorro`). Incluye autenticación única con **Firebase Auth** (Correo y Google), **candado biométrico por huella digital** al abrir o reanudar la app, registro manual, dictado por **voz temporal `.m4a`** y texto libre clasificados con **Gemini**, y sincronización privada hacia tu servidor **TrueNAS SCALE** sobre **Tailscale**.

---

## Stack Principal

- **SDK y UI:** Flutter (Dart `^3.13.2`), Material 3 Dark Mode (`AppTheme`), animaciones Rive
- **Estado y Navegación:** `flutter_riverpod` (`^3.5.0`) + `go_router` (`^18.1.3`)
- **Autenticación y Seguridad Local:** `firebase_core` + `firebase_auth` (sesión persistente cifrada) + `local_auth` (`^3.0.2`, huella digital / PIN de respaldo)
- **Red y Audio:** `dio` (con interceptor automático de Firebase Bearer Token), `record` (`^7.2.0`) + `path_provider` (notas `.m4a` efímeras) y `flutter_dotenv`

---

## Requisitos Previos

1. **Flutter SDK** compatible con Dart `^3.13.2` y herramientas de **Android SDK** instaladas.
2. **Backend `gemini-backend` encendido** y accesible (localmente o en TrueNAS SCALE).
3. **Tailscale** instalado y conectado a la misma cuenta (*tailnet*) tanto en tu servidor TrueNAS como en tu teléfono Android.
4. **Proyecto de Firebase** con:
   - Proveedores **Correo electrónico/contraseña** y **Google** habilitados en *Authentication → Sign-in method*.
   - App Android registrada (`com.example.gemini_app`) con las huellas **SHA-1** y **SHA-256** agregadas y su archivo `android/app/google-services.json` actualizado.

---

## Instalación Paso a Paso

### 1. Instalar dependencias

```bash
cd gemini_app
flutter pub get
```

### 2. Configurar variables de entorno (`.env`)

Copia la plantilla `.env.template` a `.env` en la raíz de `gemini_app/` (el archivo `.env` está ignorado en Git, pero se empaqueta como asset al compilar la app):

```bash
cp .env.template .env
```

Edita `.env` apuntando a la raíz `/api` de tu backend usando la IP de Tailscale de tu servidor y el puerto expuesto en TrueNAS (ej. `8000` u `8001`):

```env
ENDPOINT_API=http://<tu-ip-tailscale>:8000/api
```

> **Nota:** Usa directamente la IP `100.x.y.z` de Tailscale en lugar del nombre MagicDNS para evitar fallos de resolución DNS en redes de datos móviles en Android. Asegúrate de incluir el sufijo `/api`.

### 3. Verificar configuración nativa de Android

Si clonas o recreas la carpeta `android/`, asegúrate siempre de que existan estos dos ajustes obligatorios:

1. **`android/app/src/main/AndroidManifest.xml`:**
   - Permisos antes de `<application>`:
     ```xml
     <uses-permission android:name="android.permission.INTERNET"/>
     <uses-permission android:name="android.permission.RECORD_AUDIO"/>
     <uses-permission android:name="android.permission.USE_BIOMETRIC"/>
     ```
   - Tráfico HTTP permitido sobre el túnel cifrado de Tailscale dentro de `<application>`:
     ```xml
     android:usesCleartextTraffic="true"
     ```
2. **`android/app/src/main/kotlin/com/example/gemini_app/MainActivity.kt`:**
   - Debe heredar de **`FlutterFragmentActivity`** (no de `FlutterActivity`), requisito obligatorio de `local_auth` para mostrar el diálogo nativo de huella digital:
     ```kotlin
     class MainActivity : FlutterFragmentActivity()
     ```

### 4. *(Opcional)* Regenerar el ícono de la app

Si reemplazas `assets/app_icon.png`, regenera los recursos nativos de Android con:

```bash
dart run flutter_launcher_icons
```

---

## Ejecución y Compilación en Android

1. Enciende **Tailscale** en tu teléfono Android y conéctalo por USB con **Depuración USB** activa.
2. Verifica que no existan errores estáticos y ejecuta:

```bash
cd gemini_app

# Validar código
flutter analyze

# Opción A: Ejecutar en modo debug conectado por USB
flutter run

# Opción B: Compilar APK release listo para instalar sin cable
flutter build apk --release
# El APK se genera en: build/app/outputs/flutter-apk/app-release.apk
```

---

## Estructura del Proyecto

```text
lib/
├── main.dart                                # Arranque, Firebase, dotenv y candado biométrico global
├── firebase_options.dart                    # Configuración generada por FlutterFire
├── config/
│   ├── router/app_router.dart               # Rutas GoRouter y redirección reactiva por sesión
│   └── theme/app_theme.dart                 # Tema Material 3 en Dark Mode
├── infrastructure/
│   ├── models/finance_models.dart           # Modelos, cálculos de topes y serialización JSON
│   ├── network/finance_api_client.dart      # Cliente Dio + Interceptor de Firebase ID Token
│   └── services/voice_recorder_service.dart # Grabación temporal .m4a (AAC 64kbps) y autolimpieza
└── presentation/
    ├── providers/
    │   ├── auth/                            # Stream de sesión Firebase y GoogleAuthService
    │   └── finance/                         # Notifiers, calculadora del Dashboard y FinanceController
    ├── screens/
    │   ├── login/                           # LoginScreen (Rive) y SignUpScreen
    │   ├── dashboard/                       # Saldo disponible, barras 50/30/20 y últimos movimientos
    │   ├── transactions/                    # Dictado por voz/texto IA, formulario manual y filtros
    │   └── settings/                        # Latencia Tailscale, edición de % y cierre de sesión
    └── widgets/                             # FinanceScaffold, BiometricLockView, GoogleAuthButton, etc.
```

---

## Qué Debes Tomar en Cuenta al Implementar o Dar Mantenimiento

1. **Flujo de sesión única + huella digital (`main.dart`):**
   - `firebase_auth` persiste la sesión cifrada en Android automáticamente (no necesitas guardar contraseñas ni tokens en `SharedPreferences`).
   - Al iniciar sesión desde `/login`, la app entra directo a `/dashboard` sin pedir huella duplicada.
   - Al cerrar y reabrir la app (o al minimizarla con Home/WhatsApp y regresar), `WidgetsBindingObserver` superpone `BiometricLockView` y solicita huella con `local_auth` v3. La bandera `_isAuthenticating` + la pausa de `250 ms` absorben el evento `resumed` del diálogo del sistema para evitar bucles infinitos.
2. **Inyección automática de credenciales y aislamiento de cuentas:**
   - `FinanceApiClient` obtiene un `Firebase ID Token` fresco antes de cada petición (`Authorization: Bearer ...`).
   - `FinanceController` escucha `authStateChangesProvider`: en cuanto un usuario cierra sesión o cambia de cuenta, ejecuta `.reset()` en todos los providers financieros para no dejar saldos ni movimientos de la sesión anterior en RAM.
3. **Privacidad en notas de voz (`VoiceRecorderService`):**
   - Los audios se graban en el directorio temporal de caché de Android (`getTemporaryDirectory()`) en formato `.m4a` mono a `64 kbps` y se eliminan **siempre** dentro de un bloque `finally` (`purgeTemporaryAudio`) apenas responde o falla el servidor.
4. **Firma y SHA-1 para Google Sign-In en producción:**
   - Actualmente `android/app/build.gradle.kts` firma `release` con las llaves de `debug` para pruebas personales directas. Si en el futuro creas un keystore propio (`upload-keystore.jks`) para publicar o distribuir, recuerda extraer sus nuevos **SHA-1 y SHA-256**, registrarlos en Firebase Console y actualizar `android/app/google-services.json`, o el botón **Continuar con Google** fallará en el APK firmado.
5. **Empaquetado de `.env` en Flutter:**
   - Como `.env` se lee en tiempo de ejecución desde `assets`, cada vez que cambies `ENDPOINT_API` debes hacer un **Hot Restart completo** o recompilar el APK (`flutter build apk --release`) para que el nuevo valor quede incluido en el binario.

---

## Solución Rápida de Problemas Comunes

| Síntoma | Causa | Solución |
| :--- | :--- | :--- |
| Error `no_fragment_activity` al pedir huella | `MainActivity.kt` extiende `FlutterActivity` | Asegúrate de usar `FlutterFragmentActivity` y corre `flutter clean && flutter run`. |
| Banner rojo *"No hay conexión activa con tu servidor vía Tailscale"* | Tailscale apagado en el celular, contenedor detenido o puerto incorrecto en `.env` | Activa Tailscale en Android, revisa `ENDPOINT_API` en `.env` y prueba `Seguridad → Probar Latencia`. |
| Funciona en `flutter run` pero falla la red en el APK instalado | Falta permiso `INTERNET` o `usesCleartextTraffic="true"` | Verifica `AndroidManifest.xml` y vuelve a compilar `flutter build apk --release`. |
| Falla el botón *Continuar con Google* en Android | Falta registrar SHA-1 / SHA-256 de la llave con la que se compiló el APK | Agrega el SHA-1/SHA-256 en Firebase Console y descarga de nuevo `google-services.json`. |
