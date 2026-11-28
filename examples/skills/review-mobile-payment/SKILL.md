---
name: review-mobile-payment
description: Review Java mobile-payment changes for money correctness, authentication, idempotency, distributed consistency, sensitive-data exposure, and executable verification. Use when reviewing payment controllers, DTOs, services, persistence, or tests in the MobilePay project.
---

# Review Mobile Payment

Review the requested diff or payment flow. Read the controller, DTO, service, outbound clients, persistence code, and relevant tests before reaching conclusions.

## Process

1. Identify trust boundaries and every externally visible side effect.
2. Trace amount and identity data from input through persistence and remote calls.
3. Read [references/checklist.md](references/checklist.md) and apply only relevant checks.
4. Support each finding with a file and line, a concrete trigger, and its impact.
5. Suggest the smallest verification that can prove or disprove the finding.
6. Run focused tests or compilation when available; distinguish observed evidence from inference.

## Output

List findings first, ordered by severity. Use this shape:

```text
[severity] Short title
Evidence: path:line
Trigger: concrete request, state, or failure sequence
Impact: incorrect financial or security outcome
Verification: focused test or command
```

Then state open questions and the checks performed. If no defect is found, say so and identify remaining test gaps.

Treat style preferences as suggestions, not defects. Do not modify code unless the user asks for a fix.
