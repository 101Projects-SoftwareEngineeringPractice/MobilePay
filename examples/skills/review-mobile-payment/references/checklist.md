# Payment Review Checklist

Apply the checks that match the reviewed flow. Do not report a theoretical risk without tracing it to reachable code.

## Amount correctness

- Parse amounts with `BigDecimal`, never binary floating point.
- Reject null, zero, negative, excessive-scale, and out-of-range values.
- Define rounding explicitly when calculation is required.
- Ensure the amount authorized, deducted, recorded, and returned is identical.

## Identity and authorization

- Derive the payer from a verified credential, not client-controlled fields.
- Validate the authorization scheme before removing a prefix.
- Confirm the payer may transact with the target and requested transaction type.
- Keep user-controlled names descriptive; do not treat them as trusted identity.

## Idempotency and concurrency

- Scope idempotency keys by authenticated principal.
- Bind a key to all fields that affect the financial result.
- Make claim/check/write behavior atomic under concurrent requests.
- Return the original successful result for a genuine retry.
- Reject reuse of a key with different financial parameters.
- Define expiry, in-progress, failure, and recovery behavior.

## Distributed consistency

- List the order of remote balance changes and local/remote record writes.
- Examine every failure point after the first irreversible side effect.
- Do not assume a local database transaction rolls back a remote service call.
- Require an explicit compensation, outbox/saga, or reconciliation path where needed.
- Check whether retries can duplicate remote side effects.

## Data and error handling

- Do not expose internal exception text, tokens, or sensitive payment payloads.
- Use structured logging with a safe correlation identifier.
- Check nullable remote results and wrapper booleans without unsafe unboxing.
- Preserve enough failure state for operations and reconciliation.

## Verification

- Cover normal, invalid, boundary, duplicate, concurrent, and partial-failure cases.
- Assert side-effect call counts as well as returned values.
- Prefer deterministic concurrency tests with latches or barriers over sleeps.
- Run the narrowest relevant test first, then the payment module suite.
