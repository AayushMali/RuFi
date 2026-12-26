use axum::{extract::State, Json};
use chrono::{DateTime, Utc};
use rust_decimal::Decimal;
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::{
    auth::AuthUser,
    error::AppError,
    models::{BankAccount, TransactionRecord},
    services::sms_parser::{parse_multi_sms, parse_single_sms, ParsedSmsCandidate},
    AppState,
};

#[derive(Deserialize)]
pub struct ParseSmsRequest {
    pub raw_text: String,
}

#[derive(Serialize)]
pub struct ParseSmsCandidateResponse {
    #[serde(flatten)]
    pub parsed: ParsedSmsCandidate,
    pub matched_account_id: Option<Uuid>,
    pub is_duplicate: bool,
    pub duplicate_reason: Option<String>,
}

#[derive(Serialize)]
pub struct ParseSmsResponse {
    pub total_messages: usize,
    pub candidates: Vec<ParseSmsCandidateResponse>,
}

fn digits_tail(s: &str) -> String {
    s.chars().filter(|c| c.is_ascii_digit()).collect()
}

pub async fn parse_sms_batch(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<ParseSmsRequest>,
) -> Result<Json<ParseSmsResponse>, AppError> {
    if req.raw_text.trim().is_empty() {
        return Err(AppError::BadRequest(
            "Paste at least one bank SMS message".to_string(),
        ));
    }

    let parsed_list = parse_multi_sms(&req.raw_text);
    let accounts = sqlx::query_as::<_, BankAccount>(
        r#"
        SELECT id, user_id, bank_name, nickname, masked_account, account_type,
               initial_balance, current_balance, status, is_primary, last_reconciled_at,
               is_demo, created_at, updated_at
        FROM bank_accounts
        WHERE user_id = $1 AND status = 'active'
        "#,
    )
    .bind(auth.user_id)
    .fetch_all(&state.pool)
    .await?;

    let mut candidates = Vec::with_capacity(parsed_list.len());
    for item in parsed_list {
        let mut is_duplicate = false;
        let mut duplicate_reason = None;

        let hash_exists: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM transactions WHERE user_id = $1 AND raw_sms_hash = $2)",
        )
        .bind(auth.user_id)
        .bind(&item.raw_sms_hash)
        .fetch_one(&state.pool)
        .await?;

        if hash_exists {
            is_duplicate = true;
            duplicate_reason = Some("Identical SMS was already imported".to_string());
        } else if let (Some(ref ref_id), Some(amt), Some(ref dir)) =
            (&item.reference_id, item.amount, &item.direction)
        {
            let ref_exists: bool = sqlx::query_scalar(
                "SELECT EXISTS(SELECT 1 FROM transactions WHERE user_id = $1 AND reference_id = $2 AND amount = $3 AND direction = $4)",
            )
            .bind(auth.user_id)
            .bind(ref_id)
            .bind(amt)
            .bind(dir)
            .fetch_one(&state.pool)
            .await?;

            if ref_exists {
                is_duplicate = true;
                duplicate_reason = Some(format!("Reference ID {ref_id} already exists"));
            }
        }

        // Match bank account by masked digits tail or bank name
        let matched_account_id = item.masked_account.as_ref().and_then(|masked| {
            let tail = digits_tail(masked);
            accounts
                .iter()
                .find(|a| {
                    let acct_tail = digits_tail(&a.masked_account);
                    !tail.is_empty() && !acct_tail.is_empty() && acct_tail.ends_with(&tail)
                })
                .map(|a| a.id)
        }).or_else(|| {
            item.bank_name.as_ref().and_then(|bn| {
                let lower_bn = bn.to_lowercase();
                accounts
                    .iter()
                    .find(|a| a.bank_name.to_lowercase().contains(&lower_bn))
                    .map(|a| a.id)
            })
        });

        candidates.push(ParseSmsCandidateResponse {
            parsed: item,
            matched_account_id,
            is_duplicate,
            duplicate_reason,
        });
    }

    Ok(Json(ParseSmsResponse {
        total_messages: candidates.len(),
        candidates,
    }))
}

#[derive(Deserialize)]
pub struct ConfirmSmsItem {
    pub index: usize,
    pub bank_account_id: Uuid,
    pub category_id: Option<Uuid>,
    pub amount: Decimal,
    pub direction: String,
    pub kind: Option<String>,
    pub counterparty: Option<String>,
    pub description: String,
    pub reference_id: Option<String>,
    pub occurred_at: Option<DateTime<Utc>>,
    pub raw_sms_hash: String,
    pub raw_text: String,
    pub available_balance_after: Option<Decimal>,
}

#[derive(Deserialize)]
pub struct ConfirmSmsImportRequest {
    pub items: Vec<ConfirmSmsItem>,
}

#[derive(Serialize)]
pub struct FailedImportItem {
    pub index: usize,
    pub reason: String,
}

#[derive(Serialize)]
pub struct ConfirmSmsImportResponse {
    pub imported_count: usize,
    pub skipped_count: usize,
    pub imported_transactions: Vec<TransactionRecord>,
    pub failed_items: Vec<FailedImportItem>,
}

pub async fn confirm_sms_import(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<ConfirmSmsImportRequest>,
) -> Result<Json<ConfirmSmsImportResponse>, AppError> {
    if req.items.is_empty() {
        return Err(AppError::BadRequest(
            "No confirmed SMS items provided".to_string(),
        ));
    }

    let mut imported_transactions = Vec::new();
    let mut failed_items = Vec::new();

    for item in req.items {
        if item.amount <= Decimal::ZERO {
            failed_items.push(FailedImportItem {
                index: item.index,
                reason: "Amount must be greater than zero".to_string(),
            });
            continue;
        }
        if item.direction != "debit" && item.direction != "credit" {
            failed_items.push(FailedImportItem {
                index: item.index,
                reason: "Direction must be 'debit' or 'credit'".to_string(),
            });
            continue;
        }
        let kind = item.kind.clone().unwrap_or_else(|| "personal".to_string());
        if !["personal", "shared_receivable", "settlement", "transfer"].contains(&kind.as_str()) {
            failed_items.push(FailedImportItem {
                index: item.index,
                reason: "Invalid transaction kind".to_string(),
            });
            continue;
        }

        let mut tx = match state.pool.begin().await {
            Ok(t) => t,
            Err(e) => {
                failed_items.push(FailedImportItem {
                    index: item.index,
                    reason: format!("Transaction start failed: {e}"),
                });
                continue;
            }
        };

        let acct_ok: bool = sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM bank_accounts WHERE id = $1 AND user_id = $2 AND status = 'active')",
        )
        .bind(item.bank_account_id)
        .bind(auth.user_id)
        .fetch_one(&mut *tx)
        .await
        .unwrap_or(false);

        if !acct_ok {
            failed_items.push(FailedImportItem {
                index: item.index,
                reason: "Selected bank account does not exist or is archived".to_string(),
            });
            continue;
        }

        if let Some(cat_id) = item.category_id {
            let cat_ok: bool = sqlx::query_scalar(
                "SELECT EXISTS(SELECT 1 FROM categories WHERE id = $1 AND user_id = $2)",
            )
            .bind(cat_id)
            .bind(auth.user_id)
            .fetch_one(&mut *tx)
            .await
            .unwrap_or(false);

            if !cat_ok {
                failed_items.push(FailedImportItem {
                    index: item.index,
                    reason: "Selected category does not exist".to_string(),
                });
                continue;
            }
        }

        let resolved_occurred_at = item
            .occurred_at
            .or_else(|| parse_single_sms(item.index, &item.raw_text).occurred_at)
            .unwrap_or_else(Utc::now);

        let inserted = sqlx::query_as::<_, TransactionRecord>(
            r#"
            INSERT INTO transactions (
                user_id, bank_account_id, category_id, amount, direction, kind,
                counterparty, description, reference_id, occurred_at, source,
                raw_sms_hash, raw_sms_text, available_balance_after
            )
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 'sms_import', $11, $12, $13)
            RETURNING id, user_id, bank_account_id, category_id, amount, direction, kind,
                      counterparty, description, reference_id, occurred_at, source,
                      raw_sms_hash, available_balance_after, is_demo, created_at
            "#,
        )
        .bind(auth.user_id)
        .bind(item.bank_account_id)
        .bind(item.category_id)
        .bind(item.amount)
        .bind(&item.direction)
        .bind(&kind)
        .bind(&item.counterparty)
        .bind(&item.description)
        .bind(&item.reference_id)
        .bind(resolved_occurred_at)
        .bind(&item.raw_sms_hash)
        .bind(&item.raw_text)
        .bind(item.available_balance_after)
        .fetch_one(&mut *tx)
        .await;

        match inserted {
            Ok(rec) => {
                let delta = if item.direction == "credit" {
                    item.amount
                } else {
                    -item.amount
                };
                if let Err(e) = sqlx::query(
                    "UPDATE bank_accounts SET current_balance = current_balance + $2, updated_at = NOW() WHERE id = $1",
                )
                .bind(item.bank_account_id)
                .bind(delta)
                .execute(&mut *tx)
                .await
                {
                    failed_items.push(FailedImportItem {
                        index: item.index,
                        reason: format!("Failed updating bank balance: {e}"),
                    });
                    continue;
                }
                if let Err(e) = tx.commit().await {
                    failed_items.push(FailedImportItem {
                        index: item.index,
                        reason: format!("Commit failed: {e}"),
                    });
                    continue;
                }
                imported_transactions.push(rec);
            }
            Err(e) => {
                let msg = if let Some(db_err) = e.as_database_error() {
                    if db_err.code().as_deref() == Some("23505") {
                        "Duplicate SMS or reference ID already imported".to_string()
                    } else {
                        format!("Database error: {db_err}")
                    }
                } else {
                    format!("Insert error: {e}")
                };
                failed_items.push(FailedImportItem {
                    index: item.index,
                    reason: msg,
                });
            }
        }
    }

    Ok(Json(ConfirmSmsImportResponse {
        imported_count: imported_transactions.len(),
        skipped_count: failed_items.len(),
        imported_transactions,
        failed_items,
    }))
}
