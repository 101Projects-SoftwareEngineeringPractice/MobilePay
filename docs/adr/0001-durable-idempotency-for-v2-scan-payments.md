# Durable idempotency for v2 scan payments

MobilePay will introduce `POST /payment/v2/confirm` while retaining the legacy payment endpoint during client migration. Payment owns a durable Payment Request and its replayable result, while appassets owns a durable Funds Mutation and performs the balance debit plus its single Asset Ledger Entry atomically; both layers use the same client-supplied request identity, retain terminal records long term, and reject identity reuse with different request content. If payment processing is interrupted after the asset debit, retries and a leased background recovery job reconcile forward from the existing asset result rather than issuing another debit or an automatic refund.

## Consequences

- The v2 endpoint requires an `Idempotency-Key`; the legacy endpoint remains unchanged until migration exit criteria are met.
- Redis may reduce contention but is never the source of truth for request ownership or completion.
- Terminal success and deterministic business failure are replayed; uncertain operations are recovered by querying appassets rather than repeated blindly.
- This change covers outgoing scan-payment debits only. Top-up, withdrawal, transit charging, bilateral transfer semantics, v1 idempotency, and adopting a migration framework remain separate work.
