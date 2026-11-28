# MobilePay

MobilePay manages user balances and the money-moving activities initiated through mobile payment and transit flows.

## Language

**Payment Request**:
A payer's intent to perform one outgoing scan payment. Retries of the same intent remain the same Payment Request and must not debit the payer more than once.
_Avoid_: Payment attempt, repeated payment

**Funds Mutation**:
A single payer balance debit caused by a Payment Request. One Payment Request may produce at most one Funds Mutation.
_Avoid_: Balance operation, balance update

**Asset Ledger Entry**:
The authoritative financial record of a Funds Mutation. A successful Payment Request produces exactly one Asset Ledger Entry.
_Avoid_: Transfer log, duplicate transaction record

**Payment Result**:
The terminal business outcome of a Payment Request, whether successful or deterministically rejected. Replaying a Payment Request yields its original Payment Result.
_Avoid_: Attempt result, retry result
