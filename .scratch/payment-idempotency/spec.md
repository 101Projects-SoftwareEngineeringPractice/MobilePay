Status: ready-for-agent

# Durable Idempotency for v2 Scan Payments

## Problem Statement

As a MobilePay payer, I cannot safely know whether retrying a scan payment after a timeout, disconnect, repeated tap, or gateway replay will debit my balance again. The current payment request has no stable identity, creates a new transaction identifier on every attempt, and crosses the payment and asset services without a shared transaction. A debit can therefore succeed while payment completion fails, and retrying can produce another debit or another ledger record.

The current balance mutation also reads, calculates, and overwrites the balance without an atomic concurrency guard. Concurrent requests can both pass the balance check, lose updates, or produce records that do not reliably correspond to the final balance. Existing uniqueness constraints cover server-generated transaction identifiers rather than the payer's original Payment Request, so they cannot recognize a replay.

## Solution

Introduce a versioned outgoing scan-payment endpoint with a durable idempotency contract. A client creates one opaque `Idempotency-Key` per Payment Request, persists it until the request reaches a terminal state, and reuses it for every retry. The legacy endpoint remains available during client migration.

The payment service owns the durable Payment Request, its request fingerprint, processing state, and replayable Payment Result. The asset service owns the durable Funds Mutation and atomically performs the payer debit and creates exactly one Asset Ledger Entry. Both services use the same scoped request identity and durable database uniqueness; Redis may reduce contention but is never the source of truth.

Replays with the same identity and request content return the original Payment Result. Reuse with different content is rejected. Requests that overlap an in-progress operation wait briefly and then return a retryable processing response if the first operation has not completed. If payment completion is interrupted after the debit, client retries and a leased background recovery process query the existing asset outcome and reconcile forward without issuing another debit or an automatic refund.

## User Stories

1. As a payer, I want retrying the same Payment Request to debit my balance at most once, so that network uncertainty cannot make me pay twice.
2. As a payer, I want repeated taps on the payment button to resolve to one Payment Result, so that an impatient interaction cannot create duplicate charges.
3. As a payer, I want concurrent copies of the same request to be coordinated, so that simultaneous delivery does not bypass idempotency.
4. As a payer, I want a successful replay to return the original transaction identifier, timestamp, balance, and business response, so that the app shows one consistent payment.
5. As a payer, I want a deterministic rejection such as insufficient balance to replay consistently, so that retrying an unchanged request does not create contradictory outcomes.
6. As a payer, I want a request that failed before any Funds Mutation to remain retryable with the same identity, so that transient infrastructure failures do not require a new payment.
7. As a payer, I want a request with an uncertain asset outcome to be recovered safely, so that the system never guesses by issuing another debit.
8. As a payer, I want a disconnected client request to continue toward a safe terminal outcome, so that transport cancellation is not mistaken for payment cancellation.
9. As a payer, I want a payment interrupted after debit to complete by reconciliation, so that my debit is not left without a Payment Result.
10. As a payer, I want each successful Payment Request to create exactly one Asset Ledger Entry, so that my financial history is unambiguous.
11. As a client developer, I want a versioned endpoint with a mandatory idempotency contract, so that supported and legacy behaviors are clearly separated.
12. As a client developer, I want missing or malformed idempotency keys rejected before payment processing, so that integration errors are visible and cannot silently bypass protection.
13. As a client developer, I want the service to treat the idempotency key as opaque, so that clients can generate UUIDs without coupling to server internals.
14. As a client developer, I want clear key length and character constraints, so that invalid requests can be corrected predictably.
15. As a client developer, I want the same key to be reusable only for the same payer, operation type, and request content, so that accidental key collisions cannot pay a different target or amount.
16. As a client developer, I want conflicting key reuse to return `409 IDEMPOTENCY_KEY_REUSED`, so that a client defect is distinguishable from payment failure.
17. As a client developer, I want an overlapping request that cannot finish within the short wait window to return `409 IDEMPOTENCY_IN_PROGRESS` with `Retry-After`, so that retry behavior is explicit.
18. As a client developer, I want a replay indicator in response metadata, so that duplicate delivery can be diagnosed without changing the Payment Result body.
19. As an operator, I want Payment Requests and Funds Mutations to have durable, queryable states, so that uncertain payments can be investigated and recovered.
20. As an operator, I want terminal idempotency identities and results retained long term, so that delayed replays cannot become new debits after a TTL expires.
21. As an operator, I want stuck processing records recovered both on client retry and by a background job, so that recovery does not depend on the client returning.
22. As an operator, I want recovery ownership protected by a database lease, so that multiple service instances cannot recover the same request concurrently.
23. As an operator, I want expired recovery leases to be reclaimable, so that a crashed recovery worker cannot block a request forever.
24. As an operator, I want wait durations, lease durations, and scan intervals to be configurable, so that production behavior can be tuned without changing payment semantics.
25. As an operator, I want metrics for v1 and v2 traffic, first delivery, replay, conflict, in-progress response, recovery outcome, latency, and stuck requests, so that safety and migration can be monitored.
26. As a security operator, I want raw idempotency keys and authorization credentials excluded from logs and metric labels, so that observability does not expose secrets or create unbounded cardinality.
27. As a support engineer, I want an internal request identifier or non-reversible key digest in diagnostics, so that related events can be correlated safely.
28. As a release manager, I want the asset schema and compatible asset capability deployed before the v2 payment endpoint, so that the new contract never reaches an incapable downstream service.
29. As a release manager, I want the legacy endpoint unchanged while clients migrate, so that existing users are not forced to upgrade on the backend release date.
30. As a release manager, I want v1 retirement based on minimum-client-version enforcement and 30 consecutive days without valid v1 traffic, so that deprecation is evidence-based.
31. As an auditor, I want the balance debit and its single Asset Ledger Entry committed in one local database transaction, so that financial state and its authoritative record cannot diverge.
32. As an auditor, I want a Payment Result linked to its Funds Mutation, so that the cross-service outcome can be traced without duplicate financial records.
33. As an auditor, I want request-content conflicts rejected without any Funds Mutation, so that a reused identity cannot conceal a different payment.
34. As a maintainer, I want the asset idempotency capability reusable by future money-moving features, so that top-up, withdrawal, and transit flows can adopt the same safety boundary later.
35. As a maintainer, I want the scope limited to outgoing scan-payment debits, so that idempotency delivery is not coupled to redesigning bilateral transfer semantics.

## Implementation Decisions

- Add a new external `POST /payment/v2/confirm` contract. Keep the existing payment endpoint and behavior unchanged during migration.
- Require an `Idempotency-Key` request header on v2. Clients generate a UUID for each Payment Request, persist it until terminal completion, and reuse it for transport retries. New Payment Requests use new keys.
- Treat keys as opaque, non-sensitive values. Enforce bounded length and a conservative character set. Scope uniqueness by authenticated payer, operation type, and idempotency key rather than making the raw key globally unique.
- Canonicalize the v2 request and store a cryptographic fingerprint covering every field that can change the business meaning, including payer identity, target identity and type, amount, and business category.
- Reject a matching scoped key with a different fingerprint as `409 IDEMPOTENCY_KEY_REUSED`. The rejection occurs before any new Funds Mutation.
- Reject a missing or invalid v2 key as `400 Bad Request`. Never generate a replacement key on the server and never fall back from v2 to legacy behavior.
- Model payment orchestration as a durable Payment Request with identity, fingerprint, state, original request data needed for recovery, linked asset operation identity, terminal HTTP/business result, timestamps, and recovery-lease metadata.
- Model asset processing as a durable Funds Mutation with the shared scoped identity, request fingerprint, terminal outcome, resulting balance, linked Asset Ledger Entry, and timestamps.
- Use durable database uniqueness as the final concurrency arbiter at both layers. Redis may be added only as a latency optimization and must not determine correctness.
- The asset service exposes an idempotent debit capability that either creates the Funds Mutation or returns the existing outcome. It never repeats a debit for an existing matching operation.
- Perform Funds Mutation creation/claim, sufficient-balance enforcement, atomic payer debit, and creation of exactly one Asset Ledger Entry within one asset-service MySQL transaction.
- Replace read-calculate-overwrite behavior for the v2 debit path with an atomic conditional balance update or equivalently safe row-locking transaction. Insufficient balance is a deterministic terminal business rejection.
- Do not call the existing secondary transaction-record creation path for v2. The Asset Ledger Entry created with the debit is the sole authoritative financial record.
- Keep the payment receipt/result record separate from the Asset Ledger Entry. The payment layer records orchestration and presentation outcome, not a second asset ledger record.
- Use stable asset and payment transaction identifiers from the first processing attempt. Replays return the original Payment Result body, including identifiers, timestamps, and balance values.
- Optionally return `Idempotent-Replayed: true` as response metadata on a replay. This header does not alter the stored Payment Result.
- When an identical request arrives during active processing, wait for a short configurable interval. If the original reaches a terminal state, return its result; otherwise return `409 IDEMPOTENCY_IN_PROGRESS` with a configurable `Retry-After`.
- Store successful and deterministic rejected Payment Results as terminal, replayable outcomes. Permit same-key retry only for a technical failure that is known to have occurred before a Funds Mutation.
- Treat an unknown asset outcome as non-terminal. Query the asset service using the original operation identity before any further action; never infer failure from a timeout.
- Reconcile forward when the asset debit exists but payment completion is missing. Complete the payment receipt and Payment Result from the existing Funds Mutation; do not debit again and do not automatically refund.
- Continue processing an accepted Payment Request independently of the client connection lifecycle. A disconnected HTTP request is not payment cancellation.
- Provide recovery as an invocable single-run application service, with scheduled execution as a thin adapter. Client retries may invoke the same recovery behavior for their Payment Request.
- Coordinate recovery workers with a database-backed, expiring lease acquired through a conditional update. A worker may act only while holding the current lease; another instance may reclaim it after expiry.
- Make the short wait, retry-after duration, processing lease, stuck threshold, scan interval, and recovery batch size configurable with safe defaults.
- Retain terminal Payment Request and Funds Mutation identities and results long term. Archival may move payload data, but it must preserve uniqueness and the ability to resolve delayed replays.
- Add an independently reviewable, additive SQL migration for new tables, columns, indexes, and constraints. Synchronize the repository's complete schema representation without introducing a migration framework in this feature.
- Deploy schema first, then a backward-compatible asset capability, then payment v2 and recovery, then the updated client. Retire v1 only after minimum-version enforcement exists and valid v1 traffic remains absent for 30 consecutive days.
- Add structured metrics for version usage, first requests, replays, conflicts, processing responses, terminal outcomes, recovery claims/results, processing duration, and stuck counts.
- Do not log raw idempotency keys or authorization headers. Use an internal identifier or non-reversible digest for correlation, and avoid high-cardinality raw values in metric labels.
- Preserve the established Result response envelope where practical, while assigning explicit HTTP statuses and stable error codes for missing keys, key conflicts, in-progress operations, deterministic business rejection, and technical failure.
- Verify the effective gateway route to the new endpoint with an automated routing test because the checked-in prefix-stripping configuration may not align with controller paths. Correcting unrelated legacy routing is not part of this feature.

## Testing Decisions

- Tests assert externally visible behavior and durable financial outcomes rather than private method calls, mapper invocation counts, or internal class structure.
- The primary acceptance seam is the v2 payment HTTP endpoint with the real payment and asset modules connected to MySQL. Assertions cover HTTP status and response, payer balance, Payment Request state, Payment Result, Funds Mutation state, and Asset Ledger Entry count.
- The second seam is the single-run Payment Request recovery service with real MySQL. The scheduler adapter is kept thin; tests invoke recovery without waiting for wall-clock scheduling.
- Use MySQL-compatible integration tests for uniqueness, conditional updates, transaction isolation, and concurrent worker behavior. An in-memory database is not accepted as proof of financial concurrency semantics.
- Add a baseline successful-payment test showing one debit, one Payment Result, and exactly one Asset Ledger Entry.
- Add serial replay tests showing that repeated matching requests return the original body and do not change the balance or ledger count.
- Add concurrent replay tests that synchronize request start times and prove at most one debit under contention.
- Add fingerprint-conflict tests for changed amount, target, target type, and business category under the same scoped key.
- Add missing-key and invalid-key contract tests showing rejection before any durable payment or asset effect.
- Add deterministic rejection replay tests, including insufficient balance, proving a stable rejection and no debit.
- Add known pre-mutation infrastructure-failure tests proving that the same key can resume safely.
- Add uncertain-outcome tests in which the asset debit commits but the response or payment completion fails; retry must query and reuse the original Funds Mutation.
- Add forward-recovery tests proving that an existing debit is completed into one Payment Result without refund or second debit.
- Add recovery-lease competition tests with multiple workers proving that only one worker owns and completes a request.
- Add expired-lease takeover tests proving recovery after a worker crash.
- Add client-disconnect simulation where feasible, proving accepted processing is not cancelled and later replay resolves to the original result.
- Add response-stability tests for transaction identifier, timestamp, resulting balance, and Result envelope across replays.
- Add authorization-scope tests proving that one user's key does not collide with another user's key and cannot expose another user's result.
- Add asset-transaction rollback tests proving that balance and Asset Ledger Entry either both commit or both roll back.
- Add gateway routing coverage for the public v2 path and header propagation.
- Add regression tests proving the legacy endpoint behavior remains unchanged during migration.
- Add observability tests at stable boundaries where practical, verifying event classification and redaction without coupling tests to a specific metrics backend.
- The repository currently has no payment-test prior art. The new tests should establish reusable MySQL integration fixtures and concurrency helpers for later top-up, withdrawal, and transit idempotency work.

## Out of Scope

- Idempotency for the legacy payment endpoint.
- Forcing existing clients to upgrade when the backend feature is released.
- Top-up, withdrawal, transit exit charging, transit repayment, or transit entry deduplication.
- Converting scan payment into an atomic bilateral payer-to-recipient transfer.
- Supporting the existing ambiguous income/add-balance branch through the v2 endpoint.
- Automatic compensation or refund after a successful asset debit and incomplete payment orchestration.
- Introducing Flyway, Liquibase, or another migration framework.
- Replacing all existing asset mutation methods or ledger conventions outside the new idempotent debit path.
- Refactoring unrelated gateway routes unless an automated v2 route test proves a blocking defect.
- Treating Redis locks, process-local locks, or request timeouts as the source of idempotency truth.

## Further Notes

- This specification follows the project glossary and the accepted ADR for durable v2 scan-payment idempotency.
- The existing application creates server-side transaction identifiers too late to identify a client replay. The client-provided identity must reach both the payment and asset boundaries unchanged in meaning.
- The existing payment transaction spans synchronous service calls but not a distributed database transaction. The design deliberately uses durable state and forward recovery instead of pretending the local transaction covers the asset service.
- The legacy endpoint remains financially vulnerable until clients migrate. Operators need version-usage metrics and a minimum-client-version mechanism before retirement criteria can be enforced.
- The client repository is not present here. Client implementation must ensure a key is generated once per user-confirmed Payment Request and reused across every retry, including process restarts where applicable.
- Raw idempotency keys must not contain personal or business-sensitive information because request headers may pass through infrastructure logs unless explicitly redacted.
