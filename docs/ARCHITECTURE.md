# RuFi — System Architecture & Database Design

## 1. High-Level Architecture

RuFi is a **modular monolith** built for a mobile-first experience (Android + responsive Desktop/Web) with strict separation between financial computation and UI presentation.

```
┌─────────────────────────────────────────────────────────────┐
│                   Flutter Client (Mobile / Web)             │
│  Home │ Transactions (SMS Import) │ Squad │ Budgets │ Profile│
└──────────────────────────────┬──────────────────────────────┘
                               │ HTTPS / REST JSON (JWT Bearer)
┌──────────────────────────────▼──────────────────────────────┐
│                  Rust + Axum Modular Monolith               │
│  ┌──────────┐ ┌───────────┐ ┌────────────┐ ┌─────────────┐  │
│  │ Auth &   │ │ Accounts  │ │ SMS Parser │ │ Budgets &   │  │
│  │ Profiles │ │ & Ledger  │ │ (Regex)    │ │ Analytics   │  │
│  └──────────┘ └───────────┘ └────────────┘ └─────────────┘  │
│  ┌───────────────────────────────────────────────────────┐  │
│  │ Squads, Expense Splitting, Settlements & Audit Trail  │  │
│  └───────────────────────────────────────────────────────┘  │
│                           SQLx (Compile/Runtime Checked)    │
└──────────────────────────────┬──────────────────────────────┘
                               │
┌──────────────────────────────▼──────────────────────────────┐
│                      PostgreSQL 16                          │
│  Decimal-safe NUMERIC(14,2) │ Foreign Keys │ Audit Logs     │
└─────────────────────────────────────────────────────────────┘
```

## 2. Project Structure

```
ExpenseMind/
├── .env.example
├── docs/
│   ├── ARCHITECTURE.md
│   ├── ACCOUNTING_MODEL.md
│   ├── API.md
│   └── SETUP.md
├── backend/
│   ├── Cargo.toml
│   ├── migrations/
│   │   ├── 0001_init.sql
│   │   └── 0002_seed_themes.sql
│   └── src/
│       ├── main.rs
│       ├── config.rs
│       ├── error.rs
│       ├── auth.rs
│       ├── models/
│       ├── services/
│       │   ├── sms_parser.rs
│       │   ├── accounting.rs
│       │   └── seed.rs
│       └── routes/
└── frontend/
    ├── pubspec.yaml
    └── lib/
        ├── main.dart
        ├── core/ (theme, api_client, storage)
        ├── models/
        ├── providers/
        ├── screens/
        └── widgets/
```

## 3. Privacy & Security Boundaries

1. **User Data Isolation**: Every `bank_accounts`, `transactions`, `monthly_incomes`, `budget_rules`, and `categories` row is owned by `user_id` and enforced in SQL queries (`WHERE user_id = $1`).
2. **Group Authorization**: Group endpoints verify membership in `group_members` before returning group expenses, balances, or settlements.
3. **Zero Cross-User Leakage**: Group members only see each other's public Discord-style profile (`username`, `display_name`, `avatar_url`, `banner_url`, `theme_id`, `accent_color`, `bio`) and shared group expenses/settlements—never salaries, bank accounts, or private transactions.
4. **Decimal-Safe Money**: All monetary amounts use PostgreSQL `NUMERIC(14,2)` and Rust `rust_decimal::Decimal`. Floating-point arithmetic is never used for currency.
5. **No Hardcoded Group Limit**: Groups and users are backed by normalized relational tables (`groups`, `group_members`) with no 8-user cap.
