# Example — REST endpoint: POST /orders

**Scope**: A user submits an order. The API validates the cart, reserves inventory, charges the card via Stripe, persists the order, and queues a confirmation email. We want one diagram covering the happy path plus the most realistic failure (declined card).

**Entry-point file**: `apps/api/src/routes/orders.ts:24` — handler `createOrder`

**Key files referenced**:
- `apps/api/src/services/orderService.ts` — orchestration
- `apps/api/src/services/inventory.ts` — `reserve()` / `release()`
- `apps/api/src/integrations/stripe.ts` — Stripe SDK wrapper
- `apps/api/src/queues/emailQueue.ts` — BullMQ producer

## Diagram

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant FE as Web App
    box rgb(220,240,255) Backend
      participant API
      participant Svc as OrderService
      participant Inv as InventoryService
    end
    participant DB as Postgres
    participant Stripe
    participant Q as BullMQ (email)

    U->>FE: click "Place order"
    FE->>API: POST /orders {cart, payment_method}
    API->>API: verify JWT, validate body
    alt invalid input
        API-->>FE: 400 {errors}
        FE-->>U: highlight fields
    else valid
        API->>+Svc: createOrder(userId, cart, pm)
        Svc->>DB: BEGIN
        Svc->>+Inv: reserve(items)
        Inv->>DB: SELECT … FOR UPDATE
        Inv->>DB: UPDATE stock SET qty = qty - n
        Inv-->>-Svc: reservation_id
        Svc->>DB: INSERT order (status=pending)
        DB-->>Svc: order_id

        Svc->>Stripe: charges.create({amount, pm, idempotency_key=order_id})
        alt card charged
            Stripe-->>Svc: 200 {charge_id}
            Svc->>DB: UPDATE order SET status=paid, charge_id=…
            Svc->>DB: COMMIT
            Svc-)Q: enqueue send-confirmation {order_id}
            Svc-->>-API: 201 {order_id}
            API-->>FE: 201 {order_id, total}
            FE-->>U: success screen
        else card declined
            Stripe-->>Svc: 402 {decline_code}
            Svc->>Inv: release(reservation_id)
            Svc->>DB: ROLLBACK
            Svc-->>-API: 402 {reason}
            API-->>FE: 402 {reason}
            FE-->>U: "Card declined — try another"
        end
    end
```

## What this diagram teaches

- The order is in `pending` state until the card succeeds — so a crash after `INSERT order` but before Stripe leaves an orphan record (separate cleanup job assumed; out of scope here).
- `idempotency_key=order_id` on Stripe ensures a network-retry doesn't double-charge.
- Email is async (`-)`), so the response doesn't wait for SendGrid.
- Inventory is released on payment failure — important for not leaking stock.

## What was deliberately left out

- Logging / metrics / tracing — not signal at this altitude
- The JWT decode internals — handled by middleware, shown as a single self-message
- Inventory's internal SKU lookup chain — collapsed into `reserve()`
- The email worker side — that's a separate flow worth its own diagram
