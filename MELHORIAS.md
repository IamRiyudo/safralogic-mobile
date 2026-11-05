# Melhorias futuras - SafraLogic Mobile

Anotações do que ficou para depois. Atualizado em 05/11/2026.

## App mobile

- MOB-04: abrir a recomendação do talhão e o laudo em PDF no celular. A recomendação única ainda depende do backend (Frente 3, REC-01); o laudo já dá para fazer.
- MOB-05: gerar a versão de teste instalável. Android sai com `flutter build apk`; iPhone precisa de um Mac (ou serviço de build na nuvem).
- Editar visita e operação pelo celular (hoje só registra visita, conclui e reabre operação). Editar sem sinal exige decidir o que fazer quando o web muda o mesmo registro.
- Finalizar visita pelo celular, como já existe no web.
- Guardar as fotos das visitas no celular para ver sem sinal (hoje só carregam com internet).
- Trocar o armazenamento em arquivos JSON pelo banco Drift (SQLite), como diz o plano da sprint. As telas não mudam, só os repositórios.
- Tela de login: criar um tema visual do Keycloak com a cara do SafraLogic e deixar a página em português.
- Mais testes: telas (widget tests) e um teste do fluxo completo de visita sem sinal.
- Aplicar o padrão visual do web (seções, rótulos, botões) nas telas de detalhe da visita e da operação.

## Backend (avisar o grupo)

- A imagem `minio/minio` foi removida do Docker Hub. No meu `docker-compose.yml` troquei pelo SeaweedFS; falta levar essa troca para o repositório.
- Colocar o client `safralogic-mobile` no `keycloak/realm-export.json` (público, fluxo padrão, PKCE S256, redirect `br.com.safralogic.mobile:/oauthredirect`). Hoje cada um precisa criar à mão.
- Criar visita deveria aceitar um identificador vindo do celular, para o reenvio nunca duplicar. Hoje o app procura a visita pelo título, data e textos antes de reenviar.
- Lista de visitas de todos os talhões do agrônomo (card WEB-02). Hoje o app faz uma chamada por talhão.
- Agendar operação em talhão sem safra ativa dá erro 500. Deveria responder com uma mensagem clara, e o web deveria avisar antes.
- Listar visitas de um talhão sem safra ativa responde 404 em vez de lista vazia.
- README desatualizado: criar usuário (`POST /users`) exige a role DEV; não é mais público.
- Upload de foto usa o limite padrão de 1 MB do Spring. O app reduz as fotos, mas vale definir o limite no `application.properties`.

## Ambiente de desenvolvimento (Windows)

- Projeto no disco D: e cache do Flutter no C: quebram a compilação incremental do Kotlin. Deixei `kotlin.incremental=false` em `android/gradle.properties`.
- Tirei `android:taskAffinity=""` do `AndroidManifest.xml`: sem isso o login do Keycloak não volta para o app.
- Emulador: acertar o fuso para São Paulo, senão "hoje" e "ontem" saem trocados na agenda.
- Sempre rodar `adb reverse tcp:8092 tcp:8092` e `adb reverse tcp:8081 tcp:8081` depois de ligar o emulador ou conectar o celular.
