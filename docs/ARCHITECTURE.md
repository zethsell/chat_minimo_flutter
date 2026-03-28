# Arquitetura — chat_minimo_flutter

Projeto piloto em **Clean Architecture** com camadas explícitas, **DTOs + mappers** em todas as respostas HTTP/SSE, estado de lista com **RxDart** (`BehaviorSubject`), e modelos de domínio sem `Map<String, dynamic>` na UI ou na lógica de negócio.

## Camadas

| Pasta | Papel |
|--------|--------|
| `lib/domain` | Entidades (`ChatSummary`, `ChatMessage`), eventos de tempo real (`RealtimeChatUpdate`, …), contratos (`ChatRepository`), serviços puros (`MessageMergeService`), fila outbound. |
| `lib/data` | `JsonObject` / `JsonRead`, DTOs (`*Dto`), mappers (`*Mapper`), `ChatRemoteDataSource` (HTTP), `ChatRepositoryImpl`, rede SSE (`data/network`), `ChatSessionCache`. |
| `lib/presentation` | Páginas, `ChatListController` + `ChatListViewState`, `ChatRealtimeService` / `SseService`. |
| `lib/core` | Infra transversal (ex.: `CookieHttpClient`). |
| `lib/app` | `main.dart` e `ChatMinimoApp` (composição e bootstrap). |

## Fluxo de dados

1. **REST:** `ChatRemoteDataSource` faz pedidos e devolve listas de DTOs. `ChatRepositoryImpl` mapeia para entidades de domínio antes de devolver à apresentação.
2. **SSE:** `SseService` lê linhas `data:`; `SsePayloadMapper` classifica o JSON e produz resultados fechados (`SseDispatchChatUpdate`, …). Callbacks expostos usam tipos de `domain/events` e `ChatMessage`.
3. **Lista:** `ChatListController` mantém linhas em memória, aplica eventos SSE e chama `ChatRepository`; o estado é emitido via `state$` (`StreamBuilder`).

## JSON e `Map`

`Map<String, dynamic>` aparece apenas dentro de `lib/data` (parse de `jsonDecode` e `JsonObject`). Fora da camada `data`, o código trabalha com classes tipadas.

## RxDart

`ChatListController` usa `BehaviorSubject<ChatListViewState>` para um único fluxo de estado da lista. `dispose()` fecha o subject.

## Extensão

- Novos endpoints: DTO + mapper + método no data source + assinatura no repositório + implementação.
- Novos eventos SSE: ramo em `SsePayloadMapper` e tipo em `domain/events` se necessário.
