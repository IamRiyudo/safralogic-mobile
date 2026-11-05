/// Endereço do backend.
///
/// O valor padrão usa `localhost` porque, no desenvolvimento, o celular ou o
/// emulador alcança o PC pelo `adb reverse`:
///   adb reverse tcp:8092 tcp:8092
///
/// Para apontar para outro servidor, use --dart-define, por exemplo:
///   flutter run --dart-define=API_BASE_URL=https://api.exemplo.com/api/v1
class AppConfig {
  const AppConfig._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8092/api/v1',
  );
}
