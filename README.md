# SafraLogic Mobile

App Flutter (Android e iOS) do SafraLogic para o agrônomo no campo: login, agenda do dia,
registro de visita com fotos funcionando sem sinal e consulta da recomendação do talhão.
Conversa com a mesma API do sistema web (`safralogic-backend`).

## Rodar no emulador ou no celular

1. Suba o backend (`docker compose up -d` no `safralogic-backend`).
2. Com o emulador aberto ou o celular no cabo, ligue as portas do PC ao aparelho:

   ```
   adb reverse tcp:8092 tcp:8092
   adb reverse tcp:8081 tcp:8081
   ```

   Repita sempre que reiniciar o emulador ou reconectar o celular.
3. `flutter pub get` e `flutter run`.

## Client do Keycloak

O app entra pelo client público `safralogic-mobile` do realm `safralogic-realm`, com fluxo de
código de autorização e PKCE (S256). Redirect URI: `br.com.safralogic.mobile:/oauthredirect`.

## Outro servidor

```
flutter run --dart-define=API_BASE_URL=https://.../api/v1 --dart-define=KEYCLOAK_URL=https://...
```
