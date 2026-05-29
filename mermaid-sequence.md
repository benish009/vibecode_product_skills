# Mermaid sequence diagram — full reference

Read this when you need anything beyond the essentials in SKILL.md. Mermaid is the target format because it renders natively in GitHub, GitLab, Notion, Obsidian, VS Code (with extensions), and most modern docs platforms.

## Table of contents

1. Basic structure
2. Participants and actors
3. Messages and arrows
4. Activation lifelines
5. Notes
6. Logical blocks (alt / opt / loop / par / critical / break)
7. Auto-numbering
8. Background highlight
9. Links, properties, comments
10. Common gotchas

---

## 1. Basic structure

Every diagram starts with `sequenceDiagram`. Mermaid is whitespace-tolerant but indentation aids readability.

```mermaid
sequenceDiagram
    Alice->>Bob: Hello
    Bob-->>Alice: Hi back
```

Optionally configure with a frontmatter block:

```mermaid
---
title: Order checkout flow
config:
  theme: default
  sequence:
    mirrorActors: false
    showSequenceNumbers: true
---
sequenceDiagram
    ...
```

---

## 2. Participants and actors

Two declaration keywords:

- `participant` — renders as a rectangle (default)
- `actor` — renders as a stick figure (use for humans/end-users)

```mermaid
sequenceDiagram
    actor U as User
    participant W as Web App
    participant API
    participant DB as Postgres
```

Aliases (`X as Display Name`) keep the diagram tidy. Use short codes (`API`, `DB`) in messages and long names in the declaration.

**Order matters**: participants render left-to-right in the order they first appear. Declaring them all up front gives you control. Otherwise they appear in the order they're mentioned.

### Boxes (grouping participants)

Group related actors with `box`:

```mermaid
sequenceDiagram
    box rgb(220,240,255) Our system
      participant API
      participant Svc
      participant DB
    end
    box rgb(255,235,220) Third parties
      participant Stripe
      participant SendGrid
    end
```

This is powerful for showing the system boundary — internal vs external is the most useful grouping for sequence diagrams in a real codebase.

---

## 3. Messages and arrows

| Arrow | Meaning |
|---|---|
| `->` | Solid line, no arrowhead (rare; signals "delegation") |
| `-->` | Dashed line, no arrowhead |
| `->>` | **Solid arrow** — sync call / request |
| `-->>` | **Dashed arrow** — response / return value |
| `-x` | Solid arrow with cross — call that does NOT get a response (lost) |
| `--x` | Dashed arrow with cross — async lost response |
| `-)` | **Solid arrow with open head** — async / fire-and-forget |
| `--)` | Dashed async |

Practical convention for code:

- `A->>B: methodName(args)` for sync requests
- `B-->>A: returnValue` for sync responses
- `A-)Queue: publish event.name` for async publishes
- `A-xB: timeout` for explicit failures

Self-messages (an actor calling itself) use the same syntax:

```mermaid
sequenceDiagram
    API->>API: validate JWT
```

Use sparingly — too many self-loops bloat the diagram. Collapse trivial internal steps into a `Note over` instead.

---

## 4. Activation lifelines

`activate X` / `deactivate X` thickens an actor's lifeline to show when it's "busy". Mermaid also supports the shorthand `+` and `-` on arrows.

```mermaid
sequenceDiagram
    Client->>+API: request
    API->>+DB: query
    DB-->>-API: rows
    API-->>-Client: response
```

`->>+` activates the receiver. `-->>-` deactivates the receiver and replies. This is the cleanest syntax for nested calls.

When to use activation:
- Nested calls (3+ levels) — clarifies who's still on the stack
- Showing that an actor is blocked waiting

When to skip:
- Simple linear flows — activation just adds visual noise

---

## 5. Notes

```mermaid
sequenceDiagram
    participant A
    participant B
    Note left of A: setup
    Note right of B: cleanup
    Note over A,B: shared context
```

Use notes to:
- Explain a non-obvious decision (`Note over API: rejects if rate-limited`)
- Annotate timing (`Note over Worker: runs every 5 min`)
- Mark idempotency, retries, side effects

Don't use notes as a dumping ground for prose — keep them short, max 1 line.

---

## 6. Logical blocks

These are the structural payoff of sequence diagrams over flowcharts. Use them.

### alt / else — branches

```mermaid
sequenceDiagram
    API->>Stripe: charge card
    alt card valid
        Stripe-->>API: 200 charge_id
        API->>DB: mark paid
    else card declined
        Stripe-->>API: 402
        API-->>Client: payment failed
    else network error
        Stripe--xAPI: timeout
        API->>Queue: retry-later
    end
```

Always show realistic failure paths, not theoretical ones.

### opt — single optional branch

```mermaid
sequenceDiagram
    User->>API: create order
    opt user opted into marketing
        API-)Mailchimp: subscribe email
    end
```

### loop — repeated steps

```mermaid
sequenceDiagram
    loop for each line item
        API->>Inventory: reserve
    end
```

Don't show every iteration — one iteration + `loop` is the whole point.

### par — parallel work

```mermaid
sequenceDiagram
    par send email
        API-)SendGrid: send confirmation
    and update analytics
        API-)Segment: track order
    and warm cache
        API-)Redis: SET order:123
    end
```

Use for true concurrency (Promise.all, errgroup, asyncio.gather, parallel workers).

### critical — critical region with options

```mermaid
sequenceDiagram
    critical establish connection
        API->>DB: connect
    option network unstable
        API->>DB: retry with backoff
    option DB down
        API->>API: fallback to read replica
    end
```

Rarely needed but useful for resilience-focused diagrams.

### break — early exit

```mermaid
sequenceDiagram
    API->>Auth: verify
    break invalid token
        API-->>Client: 401
    end
    API->>DB: load resource
```

Use for guard-clause style exits.

---

## 7. Auto-numbering

```mermaid
sequenceDiagram
    autonumber
    Client->>API: request
    API->>DB: query
    DB-->>API: rows
    API-->>Client: response
```

Numbers each message. Use it when you want to refer to specific steps in surrounding prose ("see step 4").

---

## 8. Background highlight

```mermaid
sequenceDiagram
    Client->>API: request
    rect rgb(240, 240, 255)
        Note over API,DB: transactional block
        API->>DB: BEGIN
        API->>DB: INSERT
        API->>DB: COMMIT
    end
    API-->>Client: response
```

Useful for transactional regions, retry regions, or cross-cutting concerns.

---

## 9. Links, properties, comments

```mermaid
sequenceDiagram
    participant API
    %% This is a comment, won't render
    link API: Source @ https://github.com/org/repo/blob/main/api.ts
    properties API: {"team": "platform", "owner": "andy"}
```

Mostly useful when the diagram is part of a tooling-driven workflow. Skip for hand-authored diagrams.

---

## 10. Common gotchas

- **Reserved words in labels**: `end`, `loop`, `alt` etc. inside a message label can break parsing. Wrap in quotes: `A->>B: "loop terminates"`.
- **Colons in messages**: the parser eats the first `:` after the arrow. Use a different separator for nested colons: `A->>B: GET /v1/orders — auth: bearer` (em-dash or comma, not extra colons).
- **Special chars (`<>&`)**: use HTML entities (`&lt;`, `&gt;`, `&amp;`).
- **Multiline messages**: use `<br/>` for line breaks inside a label.
- **Participant in `box` must be declared inside the box** — you can't reference a participant from outside a box block and have it appear inside.
- **Order of `alt` branches matters visually** — put the happy path first, failure paths after.
