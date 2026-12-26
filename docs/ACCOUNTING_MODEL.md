# RuFi — Transaction & Settlement Accounting Model

## 1. Core Principle: Separate Cash Flow from Shared Obligations

RuFi strictly separates **Bank Cash Flow** (`transactions`) from **Squad Debt Obligations** (`shared_expenses`, `shared_expense_splits`, `settlements`).

Why? Suppose you pay ₹1,200 from your HDFC Salary Account for dinner with 3 friends (₹300 each):
- **Bank Account Impact**: Your HDFC account balance decreases by **₹1,200.00**.
- **Your Personal Budget Impact**: Only **₹300.00** is your personal food expense; the remaining **₹900.00** is a receivable (`on_behalf_of` / shared receivable), NOT your personal spending.
- **Squad Ledger Impact**: Each of the 3 friends owes you **₹300.00** (total owed to you = ₹900.00).

## 2. Transaction Classification

Each `transactions` row has:
- `direction`: `'debit'` | `'credit'`
- `kind`:
  - `'personal'`: Counts toward personal budget utilization (if `debit`) or personal income (if `credit`).
  - `'shared_receivable'`: Money paid on behalf of others; excluded from personal expense utilization (your own share is tracked via `shared_expense_splits`).
  - `'settlement'`: Repayment between friends. **Never counted as new income or new expense** in budget calculations.
  - `'transfer'`: Self-transfer between your own accounts; excluded from income/expense totals.

## 3. Bank Account Balance Calculation

Each `bank_accounts` row tracks:
- `initial_balance NUMERIC(14,2)`
- `current_balance NUMERIC(14,2)`
- `last_reconciled_at TIMESTAMPTZ`

When a transaction is added or imported:
- `credit` adds `amount` to `current_balance`.
- `debit` subtracts `amount` from `current_balance`.
- Manual reconciliation sets `current_balance` to the user-verified amount and updates `last_reconciled_at`.

## 4. Budgeting Rules

A `budget_rules` record contains `allocations` (JSONB array of `{ category_bucket, percentage }`), e.g. `50/30/20`, `60/20/20`, `70/20/10`, or custom rules.
- **Invariant**: Sum of `percentage` across all buckets in a rule MUST equal `100.00`.
- For a given month (`YYYY-MM`):
  - `allocated_amount = monthly_income * (percentage / 100)`
  - `utilized_amount` = sum of `personal` debit transactions in categories mapped to that bucket **plus** the user's own `shared_expense_splits` (`share_amount`) for non-deleted `shared_expenses` in that month (defaulting uncategorized shared splits to `'Wants'`).
  - `remaining_amount = allocated_amount - utilized_amount`
  - Any spending in buckets not present in the active rule is reported under an `"Unmapped"` bucket so `SUM(buckets.utilized_amount) == total_personal_spent`.

## 4.1 Bank-Linked Shared Expenses & Atomic Transfers
- **Bank-linked `shared_expenses`**: When a `shared_expense` is linked to a `bank_account_id` and `transactions` row (`kind = 'shared_receivable'`), only the payer (`paid_by_user_id`) may edit `total_amount` or delete the expense. Edits atomically update the linked transaction amount and adjust `bank_accounts.current_balance` by the delta; deletes atomically reverse the linked debit on `bank_accounts.current_balance` and remove the linked transaction.
- **Atomic Self-Transfers**: `POST /api/v1/transactions/transfer` atomically debits `from_account_id` and credits `to_account_id` within a single database transaction (`kind = 'transfer'`), ensuring neither account balance can drift.

## 5. Squad Balances & Settlements

For a group `G`:
- Every `shared_expenses` entry has `paid_by_user_id` and `total_amount`, plus `shared_expense_splits` (`user_id`, `share_amount`) where `SUM(share_amount) == total_amount`.
- For any user `U` in `G`:
  - `paid_total` = sum of `total_amount` where `paid_by_user_id = U`
  - `share_total` = sum of `share_amount` where `user_id = U`
  - `settlements_paid` = sum of `amount` in `settlements` where `from_user_id = U`
  - `settlements_received` = sum of `amount` in `settlements` where `to_user_id = U`
  - `net_balance(U) = (paid_total - share_total) + settlements_paid - settlements_received`
- Positive `net_balance` means the squad owes `U`; negative means `U` owes the squad.
- Pairwise debts are computed cleanly and can also be simplified into minimal settlement transfers.
- Editing or deleting a `shared_expense` writes an immutable entry to `expense_audit_logs` with `before_state` and `after_state`.
