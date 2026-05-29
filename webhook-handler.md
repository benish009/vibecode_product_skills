# Example — Webhook handler: Stripe events with idempotency

**Scope**: Stripe POSTs us `charge.succeeded` / `charge.refunded` etc. We need to ack fast and handle the work async. Idempotency is essential — Stripe retries.

**Entry-point file**: `apps/api/src/routes/webhooks/stripe.ts:18` — handler `handleStripeWebhook`

**Key files referenced**:
- `apps/api/src/integrations/stripe.ts:verifyWebhook` — HMAC signature check
- `apps/api/src/db/webhookEvents.ts` — dedup table
- `apps/api/src/queues/webhookQueue.ts` — BullMQ
- `apps/api/src/workers/stripeWorker.ts` — consumer

## Diagram

```mermaid
sequenceDiagram
    autonumber
    participant S as Stripe
    box rgb(220,240,255) Our system
      participant WH as Webhook route
      participant DB as Postgres
      participant Q as BullMQ
      participant W as Stripe worker
    end
    participant Email as SendGrid

    S->>WH: POST /webhooks/stripe (raw body + Stripe-Signature)
    WH->>WH: verify HMAC against STRIPE_WEBHOOK_SECRET
    alt signature invalid
        WH-->>S: 400 — Stripe will NOT retry
    else valid
        WH->>DB: INSERT webhook_event (stripe_id) ON CONFLICT DO NOTHING
        alt duplicate (Stripe retry of an already-seen event)
            Note over WH,DB: idempotency — bail out fast
            WH-->>S: 200 OK
        else first time seeing this event
            WH-)Q: enqueue process-stripe-event {event_id}
            WH-->>S: 200 OK
            Note over S,WH: 2xx within 5s — Stripe won't retry

            W->>Q: dequeue
            W->>DB: SELECT webhook_event WHERE id=… FOR UPDATE
            alt event.type = charge.succeeded
                W->>DB: UPDATE order SET status=paid WHERE charge_id=…
                W-)Email: send "payment received"
            else event.type = charge.refunded
                W->>DB: UPDATE order SET status=refunded
                W-)Email: send "refund processed"
            else other type
                Note over W: log + skip (not handled)
            end

            alt processed OK
                W->>DB: UPDATE webhook_event SET status=processed
            else handler error
                W->>DB: UPDATE webhook_event SET attempts++, status=failed
                W-)Q: retry with exponential backoff
            end
        end
    end
```

## What this diagram teaches

- **Two layers of dedup matter**: Stripe-side (we 2xx fast to stop their retries) AND ours (the `ON CONFLICT` insert catches retries that slip through).
- The webhook route does **almost nothing** synchronously — verify + dedup + enqueue. All the actual business logic is in the worker. This is the right shape for any webhook.
- Signature verification uses the **raw body**, not the parsed JSON — a common bug source. Worth a note if your stack tends to parse JSON middleware-first.
- Failure in the worker means retry; failure at the webhook route means Stripe retries. Different recovery paths.

## What was left out

- Connect / Account webhooks vs. main account webhooks — show separately if you have both
- Webhook endpoint registration / secret rotation — that's an ops flow, not a runtime flow
- The email worker side — separate diagram

## Worth adding for your team

If onboarding new engineers, a small inset diagram showing what `verifyWebhook` does internally (HMAC over `timestamp + "." + body`) is often clarifying. Keep it as a second, smaller diagram, not stuffed into this one.
