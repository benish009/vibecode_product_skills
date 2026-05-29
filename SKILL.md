---
name: sequence-diagrammer
description: Analyze a codebase and produce a Mermaid sequence diagram of a specific flow — covering both internal calls (functions, modules, services) and external interactions (HTTP APIs, databases, queues, caches, third-party SDKs, browsers). Use this whenever the user asks to visualize, diagram, draw, or explain how a flow/endpoint/feature works as a sequence — including phrases like "sequence diagram", "как это работает", "нарисуй флоу", "visualize the flow", "trace the call chain", "show me how X happens step by step", or when onboarding/refactoring/architecture-review conversations would benefit from a sequence view. Trigger even if the user does not say the word "sequence" — if they want to see ordered interactions over time, this is the right skill.
---

# Sequence Diagrammer

Turn a chunk of code into a sequence diagram that actually teaches the reader something. The diagram should reveal the architecture, not transcribe the source. Most attempts fail by being too literal, too broad, or too noisy — this skill exists to prevent that.

## When to use this skill

Use this when the user wants to see **ordered interactions between actors over time**:

- "Draw a sequence diagram for the checkout endpoint"
- "How does the OAuth callback work? Show me a diagram"
- "Visualize what happens when a webhook arrives"
- "I need a diagram for the onboarding docs"
- "Explain this code as a sequence diagram"
- Russian/other-language equivalents — the trigger is the intent, not the keyword

Do NOT use this skill for:

- **System architecture overviews** without time ordering → use a component/C4 diagram instead
- **Class relationships** → use a class diagram
- **State machines** → use a state diagram
- **Single-function logic** → a sequence diagram is overkill; write prose or use a flowchart

If the user is unclear, ask one question: *"What flow specifically do you want to diagram — an endpoint, a user action, a background job? Pick the entry point."*

---

## Core workflow

Follow these steps in order. Skipping the scoping step is the #1 cause of useless diagrams.

### 1. Define the scope — one flow only

A good sequence diagram answers one question. Examples of good scopes:

- "POST /api/orders — from request to response, including payment and inventory"
- "User clicks 'Sign in with Google' — through to authenticated session"
- "Webhook from Stripe arrives — through to database update and notification"
- "Cron job 'daily-billing' — one full run"

Bad scopes (refuse, narrow down):

- "Diagram the whole backend"
- "Show me how the app works"
- "Visualize all the endpoints"

If the user gave a broad scope, ask them to pick one entry point. Offer 2–3 candidates from the codebase if you can find them.

### 2. Find the entry point

Locate the exact starting line of execution. Concrete examples:

- HTTP API: route registration → handler function (e.g., `app.post('/orders', createOrder)`)
- Frontend action: event handler (e.g., `onClick={handleSubmit}`)
- Webhook: webhook route handler
- CLI: command definition
- Cron/scheduled job: scheduler registration
- Message queue consumer: subscription/consumer registration
- Event listener: `.on('event', handler)`

Open the entry-point file. This is your anchor — every step from here traces forward.

### 3. Trace the call chain

From the entry point, walk forward through the code. Use `grep`/code search to follow function calls into other files. At each step, capture **only what a reader needs to understand the flow**:

**Capture (these are usually signal):**
- External I/O: HTTP requests (`fetch`, `axios`, `got`, named SDKs), DB queries (Prisma, SQL, Mongo, raw drivers), cache reads/writes (Redis, Memcached), file I/O, message publish/consume (Kafka, RabbitMQ, SQS, NATS), pub/sub
- Boundaries between services or modules (controller → service → repository is worth showing)
- Auth checks, permission checks, rate limits — they're decisions that change the outcome
- Branching that produces different outcomes (success path vs. validation failure vs. payment decline)
- Retries, timeouts, circuit breakers, fallbacks
- Async fire-and-forget vs. await (the diagram should show the difference)

**Skip (these are usually noise):**
- Pure data transformations (mapping, filtering, formatting) — collapse into "transforms request to X"
- Internal utility helpers (logging, header building, simple validators) — unless they call out
- Getter/setter chains
- Repeated calls inside loops — show one iteration + a `loop` block
- Trivial constructors, DTO mapping

When in doubt: would removing this step make the diagram easier to follow without losing meaning? If yes, skip it.

### 4. Identify actors

Group everything you found into a short list of named actors (≤8 ideally, never >12). Order them left-to-right by "first time they're touched". Naming rules:

- **External actors first**: `Client`, `Browser`, `Mobile App`, the calling service
- **Your system next, grouped by layer or service**: `API`, `OrderService`, `BillingService`, `Worker`
- **Data stores and infrastructure on the right**: `Postgres`, `Redis`, `Kafka`
- **Third parties on the far right**: `Stripe`, `SendGrid`, `Google OAuth`

If a "class" or "module" only sends one message and immediately delegates, fold it into its caller — it's not its own actor.

### 5. Draft the diagram

Use Mermaid `sequenceDiagram` syntax (full reference in `references/mermaid-sequence.md`). Start minimal, then add detail. Target **15–40 messages**. Above 40, split into two diagrams or zoom out.

### 6. Refine

Review the draft against these checks:

- **The reader can answer "what happens when X fails?"** — show at least one alt branch
- **No actor is referenced only once and never again** — fold it in or remove
- **Sync vs async is visible** — use `->>` for sync request, `-)` for async/fire-and-forget, `-->>` for response
- **Time order is preserved** — no message goes "backward" in time visually
- **Names match the code** — use the actual function names where possible (`createOrder()`, not "creates order")
- **Outside-the-system actors are clearly marked** — they're often the most important detail

### 7. Save and present

Save the final diagram as a `.md` file with the Mermaid block, plus a 3–5 sentence summary above it explaining what the diagram shows and what to look at. Filename pattern: `flow-<descriptive-name>.md`.

If the user has `mermaid-cli` (`mmdc`) installed, also offer to render to SVG/PNG. Do not install it unprompted.

---

## Mermaid sequence syntax — essentials

The full reference is in `references/mermaid-sequence.md`. The 90% you'll use:

```mermaid
sequenceDiagram
    autonumber
    participant C as Client
    participant API as API Gateway
    participant Svc as OrderService
    participant DB as Postgres
    participant Stripe

    C->>API: POST /orders {items, card_token}
    API->>API: validate JWT
    API->>Svc: createOrder(payload)
    activate Svc
    Svc->>DB: BEGIN; INSERT order (status=pending)
    DB-->>Svc: order_id

    Svc->>Stripe: POST /charges
    alt payment succeeds
        Stripe-->>Svc: 200 {charge_id}
        Svc->>DB: UPDATE order SET status=paid
        Svc-)Kafka: publish order.paid
        Svc-->>API: 201 {order_id}
    else payment declined
        Stripe-->>Svc: 402 {error}
        Svc->>DB: ROLLBACK
        Svc-->>API: 402 {error}
    end
    deactivate Svc
    API-->>C: response
```

Key elements:

| Syntax | Use for |
|---|---|
| `participant X as Label` | Declare actor with display name |
| `A->>B: msg` | Sync request (solid arrow) |
| `A-->>B: msg` | Response (dashed arrow) |
| `A-)B: msg` | Async / fire-and-forget |
| `Note over A,B: text` | Annotate a section |
| `alt / else / end` | Branches (success/failure paths) |
| `loop X / end` | Repeated steps |
| `par / and / end` | Parallel steps |
| `opt X / end` | Optional step (single branch) |
| `activate / deactivate` | Show actor lifeline emphasis |
| `autonumber` | Number every message (great for prose explanations) |

---

## Quality bar — common failure modes to avoid

These are real failure patterns. Read them before generating.

1. **Pseudocode-as-diagram** — every line of code becomes a message. Result: 80-message wall of noise. Fix: collapse internal helpers; show only inter-actor calls and decisions.

2. **Missing the outside world** — the diagram stops at "service does the thing" without showing DB/HTTP/queue calls. The whole point of a sequence diagram is to reveal external dependencies. If your diagram has no DB or external service in it, you probably missed something.

3. **Everything is sync** — code uses background jobs, but the diagram shows them as blocking. Use `-)` for fire-and-forget; add a `Note over Worker: processes asynchronously` if the work continues elsewhere.

4. **No failure paths** — real systems fail. At least one `alt` block showing the most likely failure (validation, auth, payment, third-party timeout) makes the diagram 10x more useful.

5. **Wrong altitude** — diagramming framework internals (Express middleware chain, ORM query builder) instead of business flow. Stay at the level the reader cares about.

6. **Generic labels** — "sends data", "processes". Use the actual function/endpoint/SQL: `createOrder(payload)`, `POST /v1/charges`, `SELECT … FROM orders WHERE …`.

7. **No anchoring to code** — the reader can't find the relevant files. In the summary above the diagram, list the entry-point file and 2–3 key files referenced.

---

## Helpers

### `scripts/scan_external_calls.sh`

Run this from the project root to surface candidate external interactions in one pass. It greps for common HTTP clients, DB drivers, queues, and caches. It does NOT generate the diagram — it gives you a list of things to investigate. Use it after step 1 (scope), to make step 3 (tracing) more thorough.

```bash
bash scripts/scan_external_calls.sh <path-to-source-root>
```

Output: a categorized list of files and line numbers where external calls happen. Read each relevant hit before drafting.

### `references/mermaid-sequence.md`

Full Mermaid sequence-diagram syntax reference, including the less common features (background highlighting, `critical`, `break`, links, comments). Read it if you need anything beyond the essentials cheat sheet above.

### `references/patterns.md`

Worked patterns for the most common flow types: REST endpoint, webhook receiver, background job, OAuth handshake, event-driven message handler. Each pattern includes a skeleton Mermaid snippet you can adapt — saves time on the first draft.

### `examples/`

Three full worked examples (source → diagram). Read one that matches your current task before drafting, to calibrate altitude and density.

- `examples/rest-endpoint.md` — POST /orders with payment + inventory
- `examples/oauth-callback.md` — Google sign-in flow
- `examples/webhook-handler.md` — Stripe webhook with idempotency and async work

---

## Output checklist

Before handing back to the user:

- [ ] Scope stated in one sentence at the top
- [ ] Entry-point file + 2–3 key files listed
- [ ] 15–40 messages
- [ ] At least one external actor (DB, API, queue, cache)
- [ ] At least one branch (alt/opt) for a realistic failure
- [ ] Sync vs async distinguished
- [ ] Saved as `flow-<name>.md`
- [ ] Offered to render to SVG if the user wants a static image

If anything is missing, fix it before presenting.
