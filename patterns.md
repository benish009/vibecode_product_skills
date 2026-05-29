# Sequence patterns — common flow skeletons

Pick the pattern that matches the flow you're diagramming. Each one is a starting skeleton — replace names with the real ones from the codebase. Don't follow them dogmatically; they're scaffolding.

## Table of contents

1. REST endpoint (synchronous, with DB + external service)
2. Webhook receiver (with idempotency and async work)
3. OAuth callback (third-party identity)
4. Background job / scheduled task
5. Event-driven consumer (queue or pub/sub)
6. Server-sent events / long-polling / WebSocket
7. Frontend action → backend (SPA / Next.js)
8. AI / LLM call with streaming

---

## 1. REST endpoint — sync with side effects

The most common case. Validate, do business logic, hit external systems, return response.

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant FE as Frontend
    box rgb(220,240,255) Backend
      participant API
      participant Svc as DomainService
    end
    participant DB as Postgres
    participant Cache as Redis
    participant Ext as ThirdParty

    U->>FE: action
    FE->>API: POST /resource {payload}
    API->>API: validate auth + schema
    alt invalid
        API-->>FE: 4xx error
        FE-->>U: show error
    else valid
        API->>Svc: createResource(payload)
        Svc->>Cache: GET idempotency-key
        alt seen before
            Cache-->>Svc: cached response
            Svc-->>API: cached
        else first time
            Svc->>DB: BEGIN; INSERT ...
            Svc->>Ext: external call
            alt external OK
                Ext-->>Svc: result
                Svc->>DB: UPDATE; COMMIT
                Svc-)Queue: publish event
                Svc->>Cache: SET idempotency-key
                Svc-->>API: 201 {id}
            else external fails
                Ext--xSvc: error
                Svc->>DB: ROLLBACK
                Svc-->>API: 5xx
            end
        end
        API-->>FE: response
        FE-->>U: confirmation
    end
```

Key decisions to make per project:
- Where does auth live? (API gateway, middleware, service layer)
- Idempotency strategy (key in cache, in DB, none)
- Sync vs async for downstream effects (notifications, analytics)

---

## 2. Webhook receiver — idempotency, signature, async work

Webhooks need different treatment from regular endpoints: signature verification, idempotency, and usually fast 2xx return with async processing.

```mermaid
sequenceDiagram
    autonumber
    participant Src as Source (e.g., Stripe)
    box rgb(220,240,255) Our system
      participant WH as Webhook handler
      participant Q as Job queue
      participant W as Worker
    end
    participant DB as Postgres

    Src->>WH: POST /webhooks/source {event}
    WH->>WH: verify HMAC signature
    alt signature invalid
        WH-->>Src: 401
    else valid
        WH->>DB: INSERT event (status=received) IF NOT EXISTS by event_id
        alt duplicate event
            Note over WH,DB: idempotency — already processed
            WH-->>Src: 200 OK
        else new event
            WH-)Q: enqueue process-event {event_id}
            WH-->>Src: 200 OK
            Note over Src,WH: Source got 2xx fast (within retry window)

            W->>Q: dequeue
            W->>DB: SELECT event
            W->>W: handle business logic
            alt handled OK
                W->>DB: UPDATE event status=processed
            else error
                W->>DB: UPDATE event status=failed
                W-)Q: retry with backoff
            end
        end
    end
```

Key things to surface:
- Signature verification is non-negotiable — show it
- Fast 2xx vs processing time — make the async split explicit
- Retry strategy on the source side AND on the worker side

---

## 3. OAuth callback (auth code flow)

The classic OAuth dance. Make sure to show state validation — it's an actual security check, not boilerplate.

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant Browser
    box rgb(220,240,255) Our system
      participant FE as Frontend
      participant API
    end
    participant Provider as Google OAuth
    participant DB

    U->>Browser: click "Sign in with Google"
    Browser->>API: GET /auth/google/login
    API->>API: generate state, store in session
    API-->>Browser: 302 to Provider with client_id, state, redirect_uri
    Browser->>Provider: authorize
    Provider-->>U: consent screen
    U->>Provider: approve
    Provider-->>Browser: 302 to /auth/google/callback?code&state
    Browser->>API: GET /auth/google/callback?code&state
    API->>API: verify state matches session
    alt state mismatch
        API-->>Browser: 400 (CSRF protection)
    else state OK
        API->>Provider: POST /token {code, client_secret}
        Provider-->>API: access_token, id_token
        API->>API: verify id_token signature
        API->>Provider: GET /userinfo (with access_token)
        Provider-->>API: profile
        API->>DB: UPSERT user by email
        DB-->>API: user_id
        API->>API: issue session cookie
        API-->>Browser: 302 to /dashboard, Set-Cookie
        Browser->>FE: GET /dashboard
        FE-->>U: signed-in UI
    end
```

---

## 4. Background job / scheduled task

```mermaid
sequenceDiagram
    autonumber
    participant Sched as Scheduler (cron)
    participant Job as Job runner
    participant DB
    participant Ext as External API

    Sched->>Job: trigger every 5 min
    Job->>DB: SELECT items WHERE status=pending LIMIT 100
    DB-->>Job: batch
    loop for each item
        Job->>Ext: process item
        alt OK
            Ext-->>Job: result
            Job->>DB: UPDATE status=done
        else fails
            Ext--xJob: error
            Job->>DB: UPDATE attempts++, schedule retry
        end
    end
    Job-->>Sched: done
```

Variations:
- If using BullMQ/Sidekiq/Celery, show the queue as a participant and the producer/consumer split
- Show concurrency (e.g., 10 workers in parallel) with a `par` block or a note

---

## 5. Event-driven consumer

```mermaid
sequenceDiagram
    autonumber
    participant Producer
    participant Broker as Kafka/RabbitMQ
    participant C as Consumer
    participant DB
    participant DLQ as Dead-letter queue

    Producer-)Broker: publish order.created {payload}
    Broker-)C: deliver message
    C->>C: validate payload
    alt invalid schema
        C-)DLQ: forward
        C-->>Broker: ack (don't retry)
    else valid
        C->>DB: BEGIN
        C->>DB: INSERT order_projection
        C->>DB: COMMIT
        alt success
            C-->>Broker: ack
        else handler error
            C-->>Broker: nack
            Note over Broker,C: redelivery after backoff
        end
    end
```

Make sure to show:
- Ack/nack semantics
- DLQ routing for poisoned messages
- Whether the consumer is idempotent (often crucial)

---

## 6. SSE / long-polling / WebSocket

Long-lived connections need explicit attention to "the connection stays open".

```mermaid
sequenceDiagram
    actor U
    participant Browser
    participant API
    participant PubSub as Redis pub/sub

    U->>Browser: open page
    Browser->>API: GET /events (SSE)
    Note over Browser,API: connection stays open
    API->>PubSub: SUBSCRIBE channel:user-123

    loop while connection open
        PubSub-)API: message
        API-)Browser: SSE event: {data}
        Browser-)U: UI updates
    end

    U->>Browser: navigate away
    Browser--xAPI: connection closed
    API->>PubSub: UNSUBSCRIBE
```

Use `Note over` to make the persistent connection visible; otherwise it reads as a one-shot request.

---

## 7. Frontend action → backend (SPA / Next.js server actions)

```mermaid
sequenceDiagram
    actor U
    participant View as React component
    participant Store as Client store
    participant Action as Server action / API route
    participant DB

    U->>View: click submit
    View->>Store: optimistic update (status=submitting)
    Store-->>View: re-render
    View->>Action: form data
    Action->>Action: revalidate auth + schema
    Action->>DB: INSERT
    DB-->>Action: row
    alt success
        Action-->>View: { ok: true, data }
        View->>Store: commit
    else error
        Action-->>View: { ok: false, error }
        View->>Store: rollback optimistic update
        View-->>U: show error toast
    end
```

For Next.js App Router: show server action vs route handler explicitly — they have different lifecycles.

---

## 8. LLM call with streaming

```mermaid
sequenceDiagram
    actor U
    participant FE
    participant API
    participant LLM as Anthropic/OpenAI API
    participant DB

    U->>FE: type prompt
    FE->>API: POST /chat (stream)
    API->>DB: INSERT message (role=user)
    API->>LLM: POST /v1/messages stream=true
    Note over API,LLM: SSE stream stays open

    loop while streaming
        LLM-)API: chunk
        API-)FE: chunk
        FE-)U: append token
    end

    LLM-->>API: [DONE]
    API->>DB: INSERT message (role=assistant, full text)
    API-->>FE: stream closed
```

Worth showing:
- Stream vs non-stream paths if both exist
- Where the full message gets persisted (after streaming completes, usually)
- Tool calls if applicable — they become a sub-loop with the LLM
