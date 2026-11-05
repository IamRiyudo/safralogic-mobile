# SafraLogic Mobile

App Flutter (Android e iOS) do SafraLogic para o agrônomo no campo. Faz parte da Frente 5 da 5ª Sprint
e conversa com a mesma API do sistema web ([safralogic-backend](https://github.com/CodeGuerrA/safralogic-backend)),
sem regra de cálculo duplicada no celular.

## O que o app já faz

| Card | Situação | O que entrega |
|---|---|---|
| MOB-01 | Pronto | Login nativo em Flutter, que fala só com o backend (sessão longa para uso sem sinal), token guardado de forma segura, cores e fonte do sistema web |
| MOB-02 | Pronto | Agenda do dia (atrasadas, hoje, próximos 7 dias, visitas em aberto), lista de talhões e ficha do talhão, abrindo sem sinal |
| MOB-03 | Pronto | Registro de visita com itens diagnósticos e fotos, funcionando sem sinal; a visita sobe sozinha quando a conexão volta, sem duplicar |
| MOB-04 | A fazer | Recomendação e laudo em PDF no celular |
| MOB-05 | A fazer | Versão de teste instalável (Android e iPhone) |

Também dá para ver os detalhes de operações e visitas e concluir ou reabrir uma operação (essas duas ações precisam de internet).
Pendências e ideias ficam em [MELHORIAS.md](MELHORIAS.md).

## Como funciona sem sinal

- A agenda, os talhões, as operações, as visitas e a Biblioteca Agrícola são baixados e guardados no aparelho (`lib/features/agenda/agenda_repository.dart`). Sem sinal, o app mostra a última cópia e avisa a data dela.
- Toda visita entra primeiro numa fila no aparelho (`lib/features/visit/visit_queue.dart`). As fotos são copiadas para a pasta do app assim que escolhidas.
- O envio é feito em etapas gravadas no aparelho (criar a visita, depois cada foto). Antes de reenviar, o app confere no servidor se a visita ou a foto já chegou, para não duplicar.
- A fila tenta enviar ao salvar, a cada 30 segundos, ao puxar a tela para baixo e ao voltar para o app.

## Pré-requisitos

- Flutter (canal estável) e Android Studio com Android SDK e um emulador. Confira com `flutter doctor`.
- Backend rodando pelo Docker (`docker compose up -d` no `safralogic-backend`), com a API em `localhost:8092`. O app não fala com o Keycloak: o login, a renovação do token, o logout e a recuperação de senha passam pelo backend (`/auth/login`, `/auth/refresh-token`, `/auth/logout`, `/auth/forgot-password`, `/auth/reset-password`).

## Usuário de teste

Se ainda não houver usuário, crie um pelo sistema web ou por `POST /users` (exige a role DEV) com a role `AGRONOMO`. Quem entra com senha temporária define a nova senha na própria tela do app (`PUT /users/{id}/set-password`).

## Rodar

```
adb reverse tcp:8092 tcp:8092
flutter pub get
flutter run
```

O `adb reverse` liga a porta da API do PC ao emulador ou ao celular no cabo, e o app usa `localhost:8092`. Repita sempre que reiniciar o emulador ou reconectar o celular.

A única configuração é `API_BASE_URL` (padrão `http://localhost:8092/api/v1`, em `lib/core/config/app_config.dart`). Para apontar para outro servidor:

```
flutter run --dart-define=API_BASE_URL=https://.../api/v1
```

## Testar

```
flutter analyze
flutter test
```

Para testar sem sinal, pare o backend (`docker stop safralogic-backend`), registre uma visita, suba de novo (`docker start safralogic-backend`) e confira que ela foi enviada uma vez só. O modo avião do emulador não serve para isso, porque o `adb reverse` não passa pela internet do emulador.

## Organização do código

```
lib/
  core/        configuração, login (auth), cliente da API, armazenamento local, tema e peças de formulário
  features/
    auth/      telas de abertura e login
    home/      abas principais e agenda do dia
    agenda/    modelos, sincronização e telas de detalhe da operação
    field/     lista de talhões e ficha do talhão
    visit/     formulário, fila de envio e detalhe da visita
```

## Observações para Windows

- `kotlin.incremental=false` em `android/gradle.properties`: com o projeto no disco D: e o cache do Flutter no C:, a compilação dos plugins quebra.
- Acerte o fuso do emulador para São Paulo, senão a agenda mostra os dias trocados.

A fonte Inter vai dentro do app (`assets/fonts`), sob a licença em `assets/fonts/OFL-Inter.txt`.
