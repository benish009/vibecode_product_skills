# Example — OAuth callback: Sign in with Google

**Scope**: A returning user clicks "Sign in with Google". We diagram from the click through to an authenticated session cookie. Surface the state-parameter check (it's the actual security boundary, not boilerplate).

**Entry-point files**:
- `apps/web/src/auth/start.ts` — initiates the redirect
- `apps/web/src/auth/callback.ts` — handles the return

**Key files referenced**:
- `apps/web/src/auth/jwt.ts` — id_token verification
- `apps/web/src/db/users.ts` — `upsertByEmail`
- `apps/web/src/session/cookie.ts` — session issuance

## Diagram

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant B as Browser
    box rgb(220,240,255) Our app
      participant W as Web (Next.js)
      participant DB as Postgres
    end
    participant G as Google OAuth

    U->>B: click "Sign in with Google"
    B->>W: GET /api/auth/google/start
    W->>W: generate state, nonce; store in signed cookie
    W-->>B: 302 https://accounts.google.com/...?state&nonce
    B->>G: GET /o/oauth2/auth (consent)
    G-->>U: consent screen
    U->>G: approve

    G-->>B: 302 /api/auth/google/callback?code&state
    B->>W: GET /api/auth/google/callback?code&state
    W->>W: read state cookie
    alt state mismatch (CSRF)
        W-->>B: 400 — abort
        B-->>U: "Authentication failed"
    else state OK
        W->>G: POST /token {code, client_id, client_secret}
        G-->>W: {access_token, id_token}
        W->>W: verify id_token signature (JWKS), check nonce
        alt id_token invalid
            W-->>B: 401
        else valid
            W->>G: GET /userinfo (Bearer access_token)
            G-->>W: {sub, email, name, picture}
            W->>DB: UPSERT user WHERE email=…
            DB-->>W: user_id
            W->>W: issue session JWT, set HttpOnly cookie
            W-->>B: 302 /dashboard, Set-Cookie: session=…
            B->>W: GET /dashboard (with cookie)
            W-->>B: 200 dashboard HTML
            B-->>U: signed in
        end
    end
```

## What this diagram teaches

- The state check is the CSRF defense — it's not a formality, it's the security boundary.
- We do BOTH id_token verification AND a separate `/userinfo` call. The id_token gives us authenticated identity claims; `/userinfo` gives us up-to-date profile. Some apps skip the second call — show whichever is true in your code.
- Session cookie is HttpOnly — out of scope of OAuth itself but worth noting since it's the actual session mechanism.
- The "302 to /dashboard" step matters: it's the redirect that transitions the user from "anonymous in the callback" to "authenticated visiting a page".

## What was left out

- Token refresh (separate flow)
- PKCE — add `code_verifier`/`code_challenge` steps if your app uses public clients (mobile, SPA without backend). For server-side Next.js with client_secret, it's optional.
- Logout (separate flow)
