use axum::{
    extract::{Path, Query, State},
    Json,
};
use chrono::{DateTime, Utc};
use rust_decimal::Decimal;
use serde::Deserialize;
use uuid::Uuid;

use crate::{auth::AuthUser, error::AppError, models::TransactionRecord, AppState};

#[derive(Deserialize)]
pub struct TransactionFilter {
    pub account_id: Option<Uuid>,
    pub direction: Option<String>,
    pub kind: Option<String>,
    pub month: Option<String>,
}

pub async fn list_transactions(
    auth: AuthUser,
    Query(filter): Query<TransactionFilter>,
    State(state): State<AppState>,
) -> Result<Json<Vec<TransactionRecord>>, AppError> {
    let rows = sqlx::query_as::<_, TransactionRecord>(
        r#"
        SELECT id, user_id, bank_account_id, category_id, amount, direction, kind,
               counterparty, description, reference_id, occurred_at, source,
               raw_sms_hash, available_balance_after, is_demo, created_at
        FROM transactions
        WHERE user_id = $1
          AND ($2::uuid IS NULL OR bank_account_id = $2)
          AND ($3::text IS NULL OR direction = $3)
          AND ($4::text IS NULL OR kind = $4)
          AND ($5::text IS NULL OR to_char(occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $5)
        ORDER BY occurred_at DESC
        LIMIT 250
        "#,
    )
    .bind(auth.user_id)
    .bind(filter.account_id)
    .bind(filter.direction)
    .bind(filter.kind)
    .bind(filter.month)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(rows))
}

#[derive(Deserialize)]
pub struct CreateTransactionRequest {
    pub bank_account_id: Uuid,
    pub category_id: Option<Uuid>,
    pub amount: Decimal,
    pub direction: String,
    pub kind: Option<String>,
    pub counterparty: Option<String>,
    pub description: Option<String>,
    pub reference_id: Option<String>,
    pub occurred_at: Option<DateTime<Utc>>,
}

pub async fn create_transaction(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<CreateTransactionRequest>,
) -> Result<Json<TransactionRecord>, AppError> {
    if req.amount <= Decimal::ZERO {
        return Err(AppError::BadRequest(
            "Amount must be greater than zero".to_string(),
        ));
    }
    if req.direction != "debit" && req.direction != "credit" {
        return Err(AppError::BadRequest(
            "Direction must be 'debit' or 'credit'".to_string(),
        ));
    }
    let kind = req.kind.unwrap_or_else(|| "personal".to_string());
    if !["personal", "shared_receivable", "settlement", "transfer"].contains(&kind.as_str()) {
        return Err(AppError::BadRequest("Invalid transaction kind".to_string()));
    }

    let mut tx = state.pool.begin().await?;

    let acct_exists: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM bank_accounts WHERE id = $1 AND user_id = $2 AND status = 'active')",
    )
    .bind(req.bank_account_id)
    .bind(auth.user_id)
    .fetch_one(&mut *tx)
    .await?;

    if !acct_exists {
        return Err(AppError::NotFound(
            "Active bank account not found".to_string(),
        ));
    }

    if let Some(cat_id) = req.category_id {
        let cat_exists: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM categories WHERE id = $1 AND user_id = $2)",
        )
        .bind(cat_id)
        .bind(auth.user_id)
        .fetch_one(&mut *tx)
        .await?;
        if !cat_exists {
            return Err(AppError::NotFound("Category not found".to_string()));
        }
    }

    let delta = if req.direction == "credit" {
        req.amount
    } else {
        -req.amount
    };

    sqlx::query(
        "UPDATE bank_accounts SET current_balance = current_balance + $2, updated_at = NOW() WHERE id = $1",
    )
    .bind(req.bank_account_id)
    .bind(delta)
    .execute(&mut *tx)
    .await?;

    let record = sqlx::query_as::<_, TransactionRecord>(
        r#"
        INSERT INTO transactions (
            user_id, bank_account_id, category_id, amount, direction, kind,
            counterparty, description, reference_id, occurred_at, source
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 'manual')
        RETURNING id, user_id, bank_account_id, category_id, amount, direction, kind,
                  counterparty, description, reference_id, occurred_at, source,
                  raw_sms_hash, available_balance_after, is_demo, created_at
        "#,
    )
    .bind(auth.user_id)
    .bind(req.bank_account_id)
    .bind(req.category_id)
    .bind(req.amount)
    .bind(&req.direction)
    .bind(&kind)
    .bind(req.counterparty)
    .bind(req.description.unwrap_or_default())
    .bind(req.reference_id)
    .bind(req.occurred_at.unwrap_or_else(Utc::now))
    .fetch_one(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(record))
}

#[derive(Deserialize)]
pub struct UpdateTransactionRequest {
    pub category_id: Option<Uuid>,
    pub kind: Option<String>,
    pub counterparty: Option<String>,
    pub description: Option<String>,
}

pub async fn update_transaction(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
    Json(req): Json<UpdateTransactionRequest>,
) -> Result<Json<TransactionRecord>, AppError> {
    if let Some(ref k) = req.kind {
        if !["personal", "shared_receivable", "settlement", "transfer"].contains(&k.as_str()) {
            return Err(AppError::BadRequest("Invalid transaction kind".to_string()));
        }
    }
    if let Some(cat_id) = req.category_id {
        let cat_exists: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM categories WHERE id = $1 AND user_id = $2)",
        )
        .bind(cat_id)
        .bind(auth.user_id)
        .fetch_one(&state.pool)
        .await?;
        if !cat_exists {
            return Err(AppError::NotFound("Category not found".to_string()));
        }
    }

    let updated = sqlx::query_as::<_, TransactionRecord>(
        r#"
        UPDATE transactions
        SET
            category_id = COALESCE($3, category_id),
            kind = COALESCE($4, kind),
            counterparty = COALESCE($5, counterparty),
            description = COALESCE($6, description),
            updated_at = NOW()
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, bank_account_id, category_id, amount, direction, kind,
                  counterparty, description, reference_id, occurred_at, source,
                  raw_sms_hash, available_balance_after, is_demo, created_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .bind(req.category_id)
    .bind(req.kind)
    .bind(req.counterparty)
    .bind(req.description)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Transaction not found".to_string()))?;

    Ok(Json(updated))
}

pub async fn delete_transaction(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<serde_json::Value>, AppError> {
    let mut tx = state.pool.begin().await?;

    let existing = sqlx::query_as::<_, TransactionRecord>(
        r#"
        DELETE FROM transactions
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, bank_account_id, category_id, amount, direction, kind,
                  counterparty, description, reference_id, occurred_at, source,
                  raw_sms_hash, available_balance_after, is_demo, created_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Transaction not found".to_string()))?;

    let reverse_delta = if existing.direction == "credit" {
        -existing.amount
    } else {
        existing.amount
    };

    sqlx::query(
        "UPDATE bank_accounts SET current_balance = current_balance + $2, updated_at = NOW() WHERE id = $1",
    )
    .bind(existing.bank_account_id)
    .bind(reverse_delta)
    .execute(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(serde_json::json!({ "deleted": true, "id": id })))
}

#[derive(Deserialize)]
pub struct TransferRequest {
    pub from_account_id: Uuid,
    pub to_account_id: Uuid,
    pub amount: Decimal,
    pub description: Option<String>,
    pub occurred_at: Option<DateTime<Utc>>,
}

pub async fn transfer_between_accounts(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<TransferRequest>,
) -> Result<Json<serde_json::Value>, AppError> {
    if req.from_account_id == req.to_account_id {
        return Err(AppError::BadRequest(
            "Source and destination accounts must be different".to_string(),
        ));
    }
    if req.amount <= Decimal::ZERO {
        return Err(AppError::BadRequest(
            "Transfer amount must be greater than zero".to_string(),
        ));
    }

    let mut tx = state.pool.begin().await?;

    let from_ok: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM bank_accounts WHERE id = $1 AND user_id = $2 AND status = 'active')",
    )
    .bind(req.from_account_id)
    .bind(auth.user_id)
    .fetch_one(&mut *tx)
    .await?;
    let to_ok: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM bank_accounts WHERE id = $1 AND user_id = $2 AND status = 'active')",
    )
    .bind(req.to_account_id)
    .bind(auth.user_id)
    .fetch_one(&mut *tx)
    .await?;

    if !from_ok || !to_ok {
        return Err(AppError::NotFound(
            "Both active source and destination accounts are required".to_string(),
        ));
    }

    sqlx::query(
        "UPDATE bank_accounts SET current_balance = current_balance - $2, updated_at = NOW() WHERE id = $1",
    )
    .bind(req.from_account_id)
    .bind(req.amount)
    .execute(&mut *tx)
    .await?;

    sqlx::query(
        "UPDATE bank_accounts SET current_balance = current_balance + $2, updated_at = NOW() WHERE id = $1",
    )
    .bind(req.to_account_id)
    .bind(req.amount)
    .execute(&mut *tx)
    .await?;

    let ts = req.occurred_at.unwrap_or_else(Utc::now);
    let desc = req
        .description
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| "Self transfer".to_string());

    let debit_tx = sqlx::query_as::<_, TransactionRecord>(
        r#"
        INSERT INTO transactions (
            user_id, bank_account_id, amount, direction, kind, description, occurred_at, source
        )
        VALUES ($1, $2, $3, 'debit', 'transfer', $4, $5, 'manual')
        RETURNING id, user_id, bank_account_id, category_id, amount, direction, kind,
                  counterparty, description, reference_id, occurred_at, source,
                  raw_sms_hash, available_balance_after, is_demo, created_at
        "#,
    )
    .bind(auth.user_id)
    .bind(req.from_account_id)
    .bind(req.amount)
    .bind(format!("Transfer out: {desc}"))
    .bind(ts)
    .fetch_one(&mut *tx)
    .await?;

    let credit_tx = sqlx::query_as::<_, TransactionRecord>(
        r#"
        INSERT INTO transactions (
            user_id, bank_account_id, amount, direction, kind, description, occurred_at, source
        )
        VALUES ($1, $2, $3, 'credit', 'transfer', $4, $5, 'manual')
        RETURNING id, user_id, bank_account_id, category_id, amount, direction, kind,
                  counterparty, description, reference_id, occurred_at, source,
                  raw_sms_hash, available_balance_after, is_demo, created_at
        "#,
    )
    .bind(auth.user_id)
    .bind(req.to_account_id)
    .bind(req.amount)
    .bind(format!("Transfer in: {desc}"))
    .bind(ts)
    .fetch_one(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(serde_json::json!({
        "debit_transaction": debit_tx,
        "credit_transaction": credit_tx
    })))
}
