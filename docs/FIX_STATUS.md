# RuFi — QA Fix & Verification Log

Source Report: [Tester/TESTER_REPORT.md](file:///Users/aayushmali/Developer/Projects/ExpenseMind/Tester/TESTER_REPORT.md) (audited commit `9ed6ca2`)

| Issue | Severity | Classification | Status | Implementation & Test Evidence |
|---|---|---|---|---|
| `ISSUE-001` | Critical | Confirmed | Implemented — Pending TESTER Verification | Bank-linked `shared_expenses` edit/delete restricted to `paid_by_user_id`; atomically updates/reverses `transactions` and `bank_accounts.current_balance` in `backend/src/routes/squads.rs`. Tested in `regression_suite.rs`. |
| `ISSUE-002` | Critical | Confirmed | Implemented — Pending TESTER Verification | `budget_summary` in `backend/src/routes/budgets.rs` includes `shared_expense_splits` in `total_personal_spent` & `Wants` bucket, and computes net `total_shared_receivable`. Tested in `regression_suite.rs`. |
| `ISSUE-003` | Critical | Confirmed | Implemented — Pending TESTER Verification | `create_settlement` in `backend/src/routes/squads.rs` enforces `auth.user_id == from_user_id \|\| auth.user_id == to_user_id` (`403` otherwise). Tested in `regression_suite.rs`. |
| `ISSUE-004` | High | Confirmed | Implemented — Pending TESTER Verification | `sms_parser.rs` & `sms.rs` parse and persist `occurred_at`; Flutter `SmsImportScreen` forwards `occurred_at` and adds a date picker. Tested in `sms_parser.rs` & `regression_suite.rs`. |
| `ISSUE-005` | High | Confirmed | Implemented — Pending TESTER Verification | `sms_parser.rs` supports `DD-Mon-YY`, `UPI:<digits>`, and `by NEFT from <Party>`. Tested in `sms_parser.rs` unit tests. |
| `ISSUE-006` | High | Confirmed | Implemented — Pending TESTER Verification | `update_group_expense` validates `ensure_group_member` for every participant in `new_splits`. Tested in `regression_suite.rs`. |
| `ISSUE-007` | High | Confirmed | Implemented — Pending TESTER Verification | Added atomic `POST /api/v1/transactions/transfer` in `transactions.rs` + Flutter Self Transfer modal. Tested in `regression_suite.rs`. |
| `ISSUE-008` | High | Confirmed | Implemented — Pending TESTER Verification | `budget_summary` reports unmapped bucket spend under `"Unmapped"` so `SUM(buckets.utilized) == total_personal_spent`. Tested in `regression_suite.rs`. |
| `ISSUE-009` | High | Confirmed | Implemented — Pending TESTER Verification | `seed_demo_squad` in `seed.rs` filters demo group lookup by `created_by = $1`. Tested in `regression_suite.rs`. |
| `ISSUE-010` | Medium | Confirmed | Implemented — Pending TESTER Verification | `create_transaction` and `update_transaction` validate `category_id` ownership (`404` on cross-user ID). Tested in `regression_suite.rs`. |
| `ISSUE-011` | Medium | Confirmed | Implemented — Pending TESTER Verification | `compute_equal_splits` and `validate_custom_splits` reject duplicate participant UUIDs with `400`. Tested in `regression_suite.rs`. |
| `ISSUE-012` | Medium | Confirmed | Implemented — Pending TESTER Verification | `PATCH /profile` rejects empty/whitespace `display_name` with `400`. Tested in `regression_suite.rs`. |
| `ISSUE-013` | Medium | Confirmed | Implemented — Pending TESTER Verification | `AppTheme.hexToColor` in `theme.dart` uses `int.tryParse` with fallback color. Verified via `flutter analyze`. |
| `ISSUE-014` | Medium | Partially confirmed / Mitigated | Documented | Backend uses `rust_decimal::Decimal` + `NUMERIC(14,2)` for all authoritative calculations; Flutter `double` is display-only. |

## Latest Verification Run
- `cargo test` (unit): **7 passed; 0 failed**
- `cargo test` (`regression_suite.rs`): **1 passed; 0 failed**
- `flutter analyze --no-fatal-infos --no-fatal-warnings`: **exit 0**
- `flutter test`: **2 passed; 0 failed**
