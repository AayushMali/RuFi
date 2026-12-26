# RuFi — REST API Contract (`/api/v1`)

All endpoints (except `/health`, `/auth/register`, `/auth/login`, `/themes`) require `Authorization: Bearer <jwt_token>`.

## Auth & Profiles
- `GET /api/v1/health` — Service & DB health check
- `POST /api/v1/auth/register` — Create user account + default categories + default budget rules
- `POST /api/v1/auth/login` — Authenticate and return JWT + user profile
- `GET /api/v1/auth/me` — Current authenticated user profile
- `PATCH /api/v1/profile` — Update `display_name`, `bio`, `theme_id`, `accent_color`, `banner_url`, `avatar_url`
- `POST /api/v1/profile/avatar` — Upload custom avatar/banner image (base64 or multipart)
- `GET /api/v1/themes` — List built-in anime-inspired color/visual themes

## Bank Accounts
- `GET /api/v1/accounts` — List user's bank accounts
- `POST /api/v1/accounts` — Create a bank account
- `PATCH /api/v1/accounts/:id` — Edit bank account details or archive
- `DELETE /api/v1/accounts/:id` — Delete/archive bank account
- `POST /api/v1/accounts/:id/reconcile` — Manually reconcile current balance
- `POST /api/v1/accounts/:id/primary` — Set as primary account
- `GET /api/v1/accounts/:id/transactions` — Account-specific transaction history

## Transactions & SMS Import
- `GET /api/v1/transactions` — List user's transactions (filter by `account_id`, `direction`, `kind`, `category_id`, `month`)
- `POST /api/v1/transactions` — Create manual transaction
- `POST /api/v1/transactions/transfer` — Atomic two-account self-transfer (`from_account_id` → `to_account_id`)
- `PATCH /api/v1/transactions/:id` — Update category, kind, description, or notes
- `DELETE /api/v1/transactions/:id` — Delete transaction and reverse account balance impact
- `POST /api/v1/sms/parse` — Parse pasted multi-SMS text into candidate transactions with duplicate & account-match hints
- `POST /api/v1/sms/confirm` — Confirm and import reviewed transactions (supports partial import)

## Budgets & Categories
- `GET /api/v1/budgets/rules` — List user's budget rules (50/30/20, 60/20/20, 70/20/10, custom)
- `POST /api/v1/budgets/rules` — Create custom budget rule (validates sum == 100%)
- `PATCH /api/v1/budgets/rules/:id` — Update budget rule
- `POST /api/v1/budgets/rules/:id/select` — Set active budget rule
- `GET /api/v1/budgets/income?month=YYYY-MM` — Get monthly income
- `POST /api/v1/budgets/income` — Set/update monthly income for a month
- `GET /api/v1/budgets/categories` — List user's categories
- `POST /api/v1/budgets/categories` — Create custom category mapped to a budget bucket
- `GET /api/v1/budgets/summary?month=YYYY-MM` — Full budget utilization, remaining budget, savings, and previous-month comparison

## Squads, Shared Expenses & Settlements
- `GET /api/v1/users/search?q=...` — Search users by username/display name (public profile fields only)
- `GET /api/v1/groups` — List groups the user belongs to
- `POST /api/v1/groups` — Create a new squad/group
- `GET /api/v1/groups/:id` — Group details + members (public profiles)
- `POST /api/v1/groups/:id/members` — Add member to group
- `GET /api/v1/groups/:id/expenses` — List shared expenses in group
- `POST /api/v1/groups/:id/expenses` — Create shared expense (equal or custom splits; optionally links to a bank transaction)
- `PATCH /api/v1/groups/:id/expenses/:expense_id` — Edit shared expense (writes audit log)
- `DELETE /api/v1/groups/:id/expenses/:expense_id` — Delete shared expense (writes audit log)
- `GET /api/v1/groups/:id/expenses/:expense_id/audit` — View audit history for an expense
- `GET /api/v1/groups/:id/balances` — Net balances, who owes whom, and simplified settlement suggestions
- `GET /api/v1/groups/:id/settlements` — List settlement records
- `POST /api/v1/groups/:id/settlements` — Record a full or partial repayment (does NOT count as income/expense)

## Demo Seed
- `POST /api/v1/demo/seed` — Populate clearly-tagged `is_demo = true` sample squad/transactions for testing
