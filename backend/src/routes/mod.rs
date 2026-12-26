pub mod accounts;
pub mod auth;
pub mod budgets;
pub mod profiles;
pub mod sms;
pub mod squads;
pub mod transactions;

use axum::{
    extract::State,
    routing::{get, patch, post},
    Json, Router,
};
use serde_json::{json, Value};

use crate::{auth::AuthUser, error::AppError, services::seed::seed_demo_squad, AppState};

async fn health(State(state): State<AppState>) -> Result<Json<Value>, AppError> {
    sqlx::query_scalar::<_, i32>("SELECT 1")
        .fetch_one(&state.pool)
        .await?;
    Ok(Json(json!({ "status": "ok", "service": "rufi-backend" })))
}

async fn trigger_demo_seed(
    auth: AuthUser,
    State(state): State<AppState>,
) -> Result<Json<Value>, AppError> {
    let group_id = seed_demo_squad(&state.pool, auth.user_id).await?;
    Ok(Json(json!({
        "message": "Demo squad and starter data seeded",
        "demo_group_id": group_id,
        "is_demo": true
    })))
}

pub fn api_router() -> Router<AppState> {
    Router::new()
        .route("/health", get(health))
        .route("/demo/seed", post(trigger_demo_seed))
        // Auth
        .route("/auth/register", post(auth::register))
        .route("/auth/login", post(auth::login))
        .route("/auth/me", get(auth::me))
        // Profiles & Themes
        .route("/themes", get(profiles::list_themes))
        .route("/profile", get(profiles::get_profile).patch(profiles::update_profile))
        .route("/profile/avatar", post(profiles::upload_avatar))
        // Bank Accounts
        .route("/accounts", get(accounts::list_accounts).post(accounts::create_account))
        .route("/accounts/:id", patch(accounts::update_account).delete(accounts::archive_account))
        .route("/accounts/:id/reconcile", post(accounts::reconcile_account))
        .route("/accounts/:id/primary", post(accounts::set_primary_account))
        .route("/accounts/:id/transactions", get(accounts::account_transactions))
        // Transactions
        .route("/transactions", get(transactions::list_transactions).post(transactions::create_transaction))
        .route("/transactions/transfer", post(transactions::transfer_between_accounts))
        .route("/transactions/:id", patch(transactions::update_transaction).delete(transactions::delete_transaction))
        // SMS Import
        .route("/sms/parse", post(sms::parse_sms_batch))
        .route("/sms/confirm", post(sms::confirm_sms_import))
        // Budgets & Categories
        .route("/budgets/rules", get(budgets::list_rules).post(budgets::create_rule))
        .route("/budgets/rules/:id", patch(budgets::update_rule))
        .route("/budgets/rules/:id/select", post(budgets::select_rule))
        .route("/budgets/income", get(budgets::get_income).post(budgets::upsert_income))
        .route("/budgets/categories", get(budgets::list_categories).post(budgets::create_category))
        .route("/budgets/summary", get(budgets::budget_summary))
        // Squads, Shared Expenses, Settlements & Audit
        .route("/users/search", get(squads::search_users))
        .route("/groups", get(squads::list_groups).post(squads::create_group))
        .route("/groups/:id", get(squads::get_group_details))
        .route("/groups/:id/members", post(squads::add_group_member))
        .route("/groups/:id/expenses", get(squads::list_group_expenses).post(squads::create_group_expense))
        .route(
            "/groups/:id/expenses/:expense_id",
            patch(squads::update_group_expense).delete(squads::delete_group_expense),
        )
        .route("/groups/:id/expenses/:expense_id/audit", get(squads::expense_audit_history))
        .route("/groups/:id/balances", get(squads::group_balances))
        .route("/groups/:id/settlements", get(squads::list_settlements).post(squads::create_settlement))
}
