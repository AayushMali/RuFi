use chrono::{DateTime, Utc};
use rust_decimal::Decimal;
use serde::{Deserialize, Serialize};
use sqlx::FromRow;
use uuid::Uuid;

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct AnimeTheme {
    pub id: String,
    pub name: String,
    pub tagline: String,
    pub primary_color: String,
    pub accent_color: String,
    pub surface_color: String,
    pub banner_gradient_start: String,
    pub banner_gradient_end: String,
    pub badge_label: String,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct UserProfile {
    pub id: Uuid,
    pub email: String,
    pub username: String,
    pub display_name: String,
    pub avatar_url: Option<String>,
    pub banner_url: Option<String>,
    pub theme_id: String,
    pub accent_color: String,
    pub bio: String,
    pub created_at: DateTime<Utc>,
}

/// Public profile exposed to squad members (no email, no private banking data)
#[derive(Debug, Serialize, FromRow, Clone)]
pub struct PublicUserProfile {
    pub id: Uuid,
    pub username: String,
    pub display_name: String,
    pub avatar_url: Option<String>,
    pub banner_url: Option<String>,
    pub theme_id: String,
    pub accent_color: String,
    pub bio: String,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct BankAccount {
    pub id: Uuid,
    pub user_id: Uuid,
    pub bank_name: String,
    pub nickname: String,
    pub masked_account: String,
    pub account_type: String,
    pub initial_balance: Decimal,
    pub current_balance: Decimal,
    pub status: String,
    pub is_primary: bool,
    pub last_reconciled_at: Option<DateTime<Utc>>,
    pub is_demo: bool,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct Category {
    pub id: Uuid,
    pub user_id: Uuid,
    pub name: String,
    pub bucket: String,
    pub icon: String,
    pub color: String,
    pub is_default: bool,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct TransactionRecord {
    pub id: Uuid,
    pub user_id: Uuid,
    pub bank_account_id: Uuid,
    pub category_id: Option<Uuid>,
    pub amount: Decimal,
    pub direction: String,
    pub kind: String,
    pub counterparty: Option<String>,
    pub description: String,
    pub reference_id: Option<String>,
    pub occurred_at: DateTime<Utc>,
    pub source: String,
    pub raw_sms_hash: Option<String>,
    pub available_balance_after: Option<Decimal>,
    pub is_demo: bool,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct BudgetAllocation {
    pub bucket: String,
    pub percentage: Decimal,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct BudgetRule {
    pub id: Uuid,
    pub user_id: Uuid,
    pub name: String,
    pub allocations: sqlx::types::Json<Vec<BudgetAllocation>>,
    pub is_selected: bool,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct MonthlyIncome {
    pub id: Uuid,
    pub user_id: Uuid,
    pub month: String,
    pub amount: Decimal,
    pub notes: String,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct SquadGroup {
    pub id: Uuid,
    pub name: String,
    pub avatar_url: Option<String>,
    pub banner_color: String,
    pub created_by: Uuid,
    pub is_demo: bool,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct SharedExpense {
    pub id: Uuid,
    pub group_id: Uuid,
    pub paid_by_user_id: Uuid,
    pub bank_account_id: Option<Uuid>,
    pub linked_transaction_id: Option<Uuid>,
    pub total_amount: Decimal,
    pub description: String,
    pub split_method: String,
    pub occurred_at: DateTime<Utc>,
    pub is_deleted: bool,
    pub is_demo: bool,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct SharedExpenseSplit {
    pub id: Uuid,
    pub expense_id: Uuid,
    pub user_id: Uuid,
    pub share_amount: Decimal,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct SettlementRecord {
    pub id: Uuid,
    pub group_id: Uuid,
    pub from_user_id: Uuid,
    pub to_user_id: Uuid,
    pub amount: Decimal,
    pub note: String,
    pub settled_at: DateTime<Utc>,
    pub is_demo: bool,
}

#[derive(Debug, Serialize, FromRow, Clone)]
pub struct ExpenseAuditLog {
    pub id: Uuid,
    pub expense_id: Uuid,
    pub group_id: Uuid,
    pub actor_user_id: Uuid,
    pub action: String,
    pub before_state: Option<serde_json::Value>,
    pub after_state: Option<serde_json::Value>,
    pub created_at: DateTime<Utc>,
}
