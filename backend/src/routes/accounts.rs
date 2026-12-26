use axum::{
    extract::{Path, State},
    Json,
};
use rust_decimal::Decimal;
use serde::Deserialize;
use uuid::Uuid;

use crate::{
    auth::AuthUser,
    error::AppError,
    models::{BankAccount, TransactionRecord},
    AppState,
};

pub async fn list_accounts(
    auth: AuthUser,
    State(state): State<AppState>,
) -> Result<Json<Vec<BankAccount>>, AppError> {
    let accounts = sqlx::query_as::<_, BankAccount>(
        r#"
        SELECT id, user_id, bank_name, nickname, masked_account, account_type,
               initial_balance, current_balance, status, is_primary, last_reconciled_at,
               is_demo, created_at, updated_at
        FROM bank_accounts
        WHERE user_id = $1 AND status = 'active'
        ORDER BY is_primary DESC, created_at ASC
        "#,
    )
    .bind(auth.user_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(accounts))
}

#[derive(Deserialize)]
pub struct CreateAccountRequest {
    pub bank_name: String,
    pub nickname: String,
    pub masked_account: Option<String>,
    pub account_type: Option<String>,
    pub initial_balance: Decimal,
    pub is_primary: Option<bool>,
}

pub async fn create_account(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<CreateAccountRequest>,
) -> Result<Json<BankAccount>, AppError> {
    if req.bank_name.trim().is_empty() || req.nickname.trim().is_empty() {
        return Err(AppError::BadRequest(
            "Bank name and nickname are required".to_string(),
        ));
    }

    let mut tx = state.pool.begin().await?;
    let is_primary = req.is_primary.unwrap_or(false);
    if is_primary {
        sqlx::query("UPDATE bank_accounts SET is_primary = FALSE WHERE user_id = $1")
            .bind(auth.user_id)
            .execute(&mut *tx)
            .await?;
    }

    let account = sqlx::query_as::<_, BankAccount>(
        r#"
        INSERT INTO bank_accounts (
            user_id, bank_name, nickname, masked_account, account_type,
            initial_balance, current_balance, is_primary, last_reconciled_at
        )
        VALUES ($1, $2, $3, $4, $5, $6, $6, $7, NOW())
        RETURNING id, user_id, bank_name, nickname, masked_account, account_type,
                  initial_balance, current_balance, status, is_primary, last_reconciled_at,
                  is_demo, created_at, updated_at
        "#,
    )
    .bind(auth.user_id)
    .bind(req.bank_name.trim())
    .bind(req.nickname.trim())
    .bind(req.masked_account.unwrap_or_default().trim().to_uppercase())
    .bind(req.account_type.unwrap_or_else(|| "savings".to_string()))
    .bind(req.initial_balance)
    .bind(is_primary)
    .fetch_one(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(account))
}

#[derive(Deserialize)]
pub struct UpdateAccountRequest {
    pub bank_name: Option<String>,
    pub nickname: Option<String>,
    pub masked_account: Option<String>,
    pub account_type: Option<String>,
    pub status: Option<String>,
}

pub async fn update_account(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
    Json(req): Json<UpdateAccountRequest>,
) -> Result<Json<BankAccount>, AppError> {
    if let Some(ref st) = req.status {
        if st != "active" && st != "archived" {
            return Err(AppError::BadRequest(
                "Status must be 'active' or 'archived'".to_string(),
            ));
        }
    }

    let updated = sqlx::query_as::<_, BankAccount>(
        r#"
        UPDATE bank_accounts
        SET
            bank_name = COALESCE($3, bank_name),
            nickname = COALESCE($4, nickname),
            masked_account = COALESCE($5, masked_account),
            account_type = COALESCE($6, account_type),
            status = COALESCE($7, status),
            updated_at = NOW()
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, bank_name, nickname, masked_account, account_type,
                  initial_balance, current_balance, status, is_primary, last_reconciled_at,
                  is_demo, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .bind(req.bank_name.map(|s| s.trim().to_string()))
    .bind(req.nickname.map(|s| s.trim().to_string()))
    .bind(req.masked_account.map(|s| s.trim().to_uppercase()))
    .bind(req.account_type)
    .bind(req.status)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Bank account not found".to_string()))?;

    Ok(Json(updated))
}

pub async fn archive_account(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<BankAccount>, AppError> {
    let archived = sqlx::query_as::<_, BankAccount>(
        r#"
        UPDATE bank_accounts
        SET status = 'archived', is_primary = FALSE, updated_at = NOW()
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, bank_name, nickname, masked_account, account_type,
                  initial_balance, current_balance, status, is_primary, last_reconciled_at,
                  is_demo, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Bank account not found".to_string()))?;

    Ok(Json(archived))
}

#[derive(Deserialize)]
pub struct ReconcileRequest {
    pub current_balance: Decimal,
}

pub async fn reconcile_account(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
    Json(req): Json<ReconcileRequest>,
) -> Result<Json<BankAccount>, AppError> {
    let updated = sqlx::query_as::<_, BankAccount>(
        r#"
        UPDATE bank_accounts
        SET current_balance = $3, last_reconciled_at = NOW(), updated_at = NOW()
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, bank_name, nickname, masked_account, account_type,
                  initial_balance, current_balance, status, is_primary, last_reconciled_at,
                  is_demo, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .bind(req.current_balance)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Bank account not found".to_string()))?;

    Ok(Json(updated))
}

pub async fn set_primary_account(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<BankAccount>, AppError> {
    let mut tx = state.pool.begin().await?;
    sqlx::query("UPDATE bank_accounts SET is_primary = FALSE WHERE user_id = $1")
        .bind(auth.user_id)
        .execute(&mut *tx)
        .await?;

    let updated = sqlx::query_as::<_, BankAccount>(
        r#"
        UPDATE bank_accounts
        SET is_primary = TRUE, updated_at = NOW()
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, bank_name, nickname, masked_account, account_type,
                  initial_balance, current_balance, status, is_primary, last_reconciled_at,
                  is_demo, created_at, updated_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Bank account not found".to_string()))?;

    tx.commit().await?;
    Ok(Json(updated))
}

pub async fn account_transactions(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<Vec<TransactionRecord>>, AppError> {
    let exists: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM bank_accounts WHERE id = $1 AND user_id = $2)",
    )
    .bind(id)
    .bind(auth.user_id)
    .fetch_one(&state.pool)
    .await?;

    if !exists {
        return Err(AppError::NotFound("Bank account not found".to_string()));
    }

    let rows = sqlx::query_as::<_, TransactionRecord>(
        r#"
        SELECT id, user_id, bank_account_id, category_id, amount, direction, kind,
               counterparty, description, reference_id, occurred_at, source,
               raw_sms_hash, available_balance_after, is_demo, created_at
        FROM transactions
        WHERE user_id = $1 AND bank_account_id = $2
        ORDER BY occurred_at DESC
        LIMIT 200
        "#,
    )
    .bind(auth.user_id)
    .bind(id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(rows))
}
