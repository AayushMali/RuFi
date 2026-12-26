use axum::{
    extract::{Path, Query, State},
    Json,
};
use chrono::{DateTime, Utc};
use rust_decimal::Decimal;
use serde::{Deserialize, Serialize};
use sqlx::PgPool;
use uuid::Uuid;

use crate::{
    auth::AuthUser,
    error::AppError,
    models::{
        ExpenseAuditLog, PublicUserProfile, SettlementRecord, SharedExpense, SharedExpenseSplit,
        SquadGroup,
    },
    services::accounting::{
        compute_equal_splits, compute_squad_balances, validate_custom_splits,
        ExpenseBalanceInput, SettlementBalanceInput, SquadBalanceReport,
    },
    AppState,
};

async fn ensure_group_member(pool: &PgPool, group_id: Uuid, user_id: Uuid) -> Result<(), AppError> {
    let is_member: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM group_members WHERE group_id = $1 AND user_id = $2)",
    )
    .bind(group_id)
    .bind(user_id)
    .fetch_one(pool)
    .await?;

    if !is_member {
        return Err(AppError::Forbidden(
            "You are not a member of this squad".to_string(),
        ));
    }
    Ok(())
}

#[derive(Deserialize)]
pub struct UserSearchQuery {
    pub q: Option<String>,
}

pub async fn search_users(
    auth: AuthUser,
    Query(query): Query<UserSearchQuery>,
    State(state): State<AppState>,
) -> Result<Json<Vec<PublicUserProfile>>, AppError> {
    let q = query.q.unwrap_or_default().trim().to_string();
    let pattern = format!("%{q}%");
    let users = sqlx::query_as::<_, PublicUserProfile>(
        r#"
        SELECT id, username, display_name, avatar_url, banner_url, theme_id, accent_color, bio
        FROM users
        WHERE id <> $1
          AND ($2 = '%%' OR username ILIKE $2 OR display_name ILIKE $2)
        ORDER BY display_name ASC
        LIMIT 30
        "#,
    )
    .bind(auth.user_id)
    .bind(&pattern)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(users))
}

pub async fn list_groups(
    auth: AuthUser,
    State(state): State<AppState>,
) -> Result<Json<Vec<SquadGroup>>, AppError> {
    let groups = sqlx::query_as::<_, SquadGroup>(
        r#"
        SELECT g.id, g.name, g.avatar_url, g.banner_color, g.created_by, g.is_demo, g.created_at
        FROM groups g
        INNER JOIN group_members gm ON gm.group_id = g.id
        WHERE gm.user_id = $1
        ORDER BY g.created_at DESC
        "#,
    )
    .bind(auth.user_id)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(groups))
}

#[derive(Deserialize)]
pub struct CreateGroupRequest {
    pub name: String,
    pub banner_color: Option<String>,
    pub member_ids: Option<Vec<Uuid>>,
}

pub async fn create_group(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<CreateGroupRequest>,
) -> Result<Json<SquadGroup>, AppError> {
    if req.name.trim().is_empty() {
        return Err(AppError::BadRequest("Group name is required".to_string()));
    }

    let mut tx = state.pool.begin().await?;
    let group = sqlx::query_as::<_, SquadGroup>(
        r#"
        INSERT INTO groups (name, banner_color, created_by)
        VALUES ($1, $2, $3)
        RETURNING id, name, avatar_url, banner_color, created_by, is_demo, created_at
        "#,
    )
    .bind(req.name.trim())
    .bind(req.banner_color.unwrap_or_else(|| "#7C3AED".to_string()))
    .bind(auth.user_id)
    .fetch_one(&mut *tx)
    .await?;

    sqlx::query("INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'owner')")
        .bind(group.id)
        .bind(auth.user_id)
        .execute(&mut *tx)
        .await?;

    if let Some(member_ids) = req.member_ids {
        for uid in member_ids {
            if uid != auth.user_id {
                sqlx::query(
                    "INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'member') ON CONFLICT DO NOTHING",
                )
                .bind(group.id)
                .bind(uid)
                .execute(&mut *tx)
                .await?;
            }
        }
    }

    tx.commit().await?;
    Ok(Json(group))
}

#[derive(Serialize)]
pub struct GroupDetailsResponse {
    pub group: SquadGroup,
    pub members: Vec<PublicUserProfile>,
}

pub async fn get_group_details(
    auth: AuthUser,
    Path(group_id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<GroupDetailsResponse>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    let group = sqlx::query_as::<_, SquadGroup>(
        "SELECT id, name, avatar_url, banner_color, created_by, is_demo, created_at FROM groups WHERE id = $1",
    )
    .bind(group_id)
    .fetch_one(&state.pool)
    .await?;

    let members = sqlx::query_as::<_, PublicUserProfile>(
        r#"
        SELECT u.id, u.username, u.display_name, u.avatar_url, u.banner_url, u.theme_id, u.accent_color, u.bio
        FROM users u
        INNER JOIN group_members gm ON gm.user_id = u.id
        WHERE gm.group_id = $1
        ORDER BY gm.joined_at ASC
        "#,
    )
    .bind(group_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(GroupDetailsResponse { group, members }))
}

#[derive(Deserialize)]
pub struct AddMemberRequest {
    pub user_id: Uuid,
}

pub async fn add_group_member(
    auth: AuthUser,
    Path(group_id): Path<Uuid>,
    State(state): State<AppState>,
    Json(req): Json<AddMemberRequest>,
) -> Result<Json<serde_json::Value>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    let user_exists: bool = sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM users WHERE id = $1)")
        .bind(req.user_id)
        .fetch_one(&state.pool)
        .await?;
    if !user_exists {
        return Err(AppError::NotFound("User not found".to_string()));
    }

    sqlx::query(
        "INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'member') ON CONFLICT DO NOTHING",
    )
    .bind(group_id)
    .bind(req.user_id)
    .execute(&state.pool)
    .await?;

    Ok(Json(serde_json::json!({ "added": true, "user_id": req.user_id })))
}

#[derive(Serialize)]
pub struct SharedExpenseWithSplits {
    #[serde(flatten)]
    pub expense: SharedExpense,
    pub splits: Vec<SharedExpenseSplit>,
}

pub async fn list_group_expenses(
    auth: AuthUser,
    Path(group_id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<Vec<SharedExpenseWithSplits>>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    let expenses = sqlx::query_as::<_, SharedExpense>(
        r#"
        SELECT id, group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
               total_amount, description, split_method, occurred_at, is_deleted, is_demo, created_at
        FROM shared_expenses
        WHERE group_id = $1 AND is_deleted = FALSE
        ORDER BY occurred_at DESC
        "#,
    )
    .bind(group_id)
    .fetch_all(&state.pool)
    .await?;

    let mut out = Vec::with_capacity(expenses.len());
    for exp in expenses {
        let splits = sqlx::query_as::<_, SharedExpenseSplit>(
            "SELECT id, expense_id, user_id, share_amount FROM shared_expense_splits WHERE expense_id = $1",
        )
        .bind(exp.id)
        .fetch_all(&state.pool)
        .await?;
        out.push(SharedExpenseWithSplits { expense: exp, splits });
    }

    Ok(Json(out))
}

#[derive(Deserialize)]
pub struct CustomSplitInput {
    pub user_id: Uuid,
    pub share_amount: Decimal,
}

#[derive(Deserialize)]
pub struct CreateGroupExpenseRequest {
    pub paid_by_user_id: Option<Uuid>,
    pub bank_account_id: Option<Uuid>,
    pub linked_transaction_id: Option<Uuid>,
    pub total_amount: Decimal,
    pub description: String,
    pub split_method: String, // "equal" | "custom"
    pub participant_ids: Option<Vec<Uuid>>,
    pub custom_splits: Option<Vec<CustomSplitInput>>,
    pub occurred_at: Option<DateTime<Utc>>,
}

pub async fn create_group_expense(
    auth: AuthUser,
    Path(group_id): Path<Uuid>,
    State(state): State<AppState>,
    Json(req): Json<CreateGroupExpenseRequest>,
) -> Result<Json<SharedExpenseWithSplits>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    if req.description.trim().is_empty() {
        return Err(AppError::BadRequest(
            "Expense description is required".to_string(),
        ));
    }

    let paid_by = req.paid_by_user_id.unwrap_or(auth.user_id);
    ensure_group_member(&state.pool, group_id, paid_by).await?;

    let resolved_splits: Vec<(Uuid, Decimal)> = match req.split_method.as_str() {
        "equal" => {
            let participants = req.participant_ids.unwrap_or_default();
            compute_equal_splits(req.total_amount, &participants)?
        }
        "custom" => {
            let custom = req.custom_splits.unwrap_or_default();
            let pairs: Vec<(Uuid, Decimal)> =
                custom.into_iter().map(|c| (c.user_id, c.share_amount)).collect();
            validate_custom_splits(req.total_amount, &pairs)?;
            pairs
        }
        _ => {
            return Err(AppError::BadRequest(
                "split_method must be 'equal' or 'custom'".to_string(),
            ))
        }
    };

    for (uid, _) in &resolved_splits {
        ensure_group_member(&state.pool, group_id, *uid).await?;
    }

    let mut tx = state.pool.begin().await?;

    // If paid_by is the authenticated user and they selected a bank_account_id without an already-linked SMS tx,
    // record the bank account debit as 'shared_receivable' so private bank balance stays accurate without inflating personal budget.
    let mut linked_tx_id = req.linked_transaction_id;
    if paid_by == auth.user_id && linked_tx_id.is_none() {
        if let Some(acct_id) = req.bank_account_id {
            let acct_ok: bool = sqlx::query_scalar(
                "SELECT EXISTS(SELECT 1 FROM bank_accounts WHERE id = $1 AND user_id = $2 AND status = 'active')",
            )
            .bind(acct_id)
            .bind(auth.user_id)
            .fetch_one(&mut *tx)
            .await?;
            if !acct_ok {
                return Err(AppError::NotFound("Selected bank account not found".to_string()));
            }
            sqlx::query(
                "UPDATE bank_accounts SET current_balance = current_balance - $2, updated_at = NOW() WHERE id = $1",
            )
            .bind(acct_id)
            .bind(req.total_amount)
            .execute(&mut *tx)
            .await?;

            let new_tx_id = sqlx::query_scalar::<_, Uuid>(
                r#"
                INSERT INTO transactions (
                    user_id, bank_account_id, amount, direction, kind,
                    description, occurred_at, source
                )
                VALUES ($1, $2, $3, 'debit', 'shared_receivable', $4, $5, 'manual')
                RETURNING id
                "#,
            )
            .bind(auth.user_id)
            .bind(acct_id)
            .bind(req.total_amount)
            .bind(format!("Squad: {}", req.description.trim()))
            .bind(req.occurred_at.unwrap_or_else(Utc::now))
            .fetch_one(&mut *tx)
            .await?;
            linked_tx_id = Some(new_tx_id);
        }
    } else if let Some(tx_id) = linked_tx_id {
        // Mark existing imported transaction as shared_receivable
        sqlx::query(
            "UPDATE transactions SET kind = 'shared_receivable', updated_at = NOW() WHERE id = $1 AND user_id = $2",
        )
        .bind(tx_id)
        .bind(auth.user_id)
        .execute(&mut *tx)
        .await?;
    }

    let expense = sqlx::query_as::<_, SharedExpense>(
        r#"
        INSERT INTO shared_expenses (
            group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
            total_amount, description, split_method, occurred_at
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
        RETURNING id, group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
                  total_amount, description, split_method, occurred_at, is_deleted, is_demo, created_at
        "#,
    )
    .bind(group_id)
    .bind(paid_by)
    .bind(req.bank_account_id)
    .bind(linked_tx_id)
    .bind(req.total_amount)
    .bind(req.description.trim())
    .bind(&req.split_method)
    .bind(req.occurred_at.unwrap_or_else(Utc::now))
    .fetch_one(&mut *tx)
    .await?;

    let mut saved_splits = Vec::with_capacity(resolved_splits.len());
    for (uid, share) in &resolved_splits {
        let split = sqlx::query_as::<_, SharedExpenseSplit>(
            r#"
            INSERT INTO shared_expense_splits (expense_id, user_id, share_amount)
            VALUES ($1, $2, $3)
            RETURNING id, expense_id, user_id, share_amount
            "#,
        )
        .bind(expense.id)
        .bind(uid)
        .bind(share)
        .fetch_one(&mut *tx)
        .await?;
        saved_splits.push(split);
    }

    let after_json = serde_json::json!({
        "description": expense.description,
        "total_amount": expense.total_amount,
        "split_method": expense.split_method,
        "splits": saved_splits,
    });

    sqlx::query(
        r#"
        INSERT INTO expense_audit_logs (expense_id, group_id, actor_user_id, action, after_state)
        VALUES ($1, $2, $3, 'create', $4)
        "#,
    )
    .bind(expense.id)
    .bind(group_id)
    .bind(auth.user_id)
    .bind(after_json)
    .execute(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(SharedExpenseWithSplits {
        expense,
        splits: saved_splits,
    }))
}

#[derive(Deserialize)]
pub struct UpdateGroupExpenseRequest {
    pub description: Option<String>,
    pub total_amount: Option<Decimal>,
    pub split_method: Option<String>,
    pub participant_ids: Option<Vec<Uuid>>,
    pub custom_splits: Option<Vec<CustomSplitInput>>,
}

pub async fn update_group_expense(
    auth: AuthUser,
    Path((group_id, expense_id)): Path<(Uuid, Uuid)>,
    State(state): State<AppState>,
    Json(req): Json<UpdateGroupExpenseRequest>,
) -> Result<Json<SharedExpenseWithSplits>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    let mut tx = state.pool.begin().await?;

    let existing = sqlx::query_as::<_, SharedExpense>(
        r#"
        SELECT id, group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
               total_amount, description, split_method, occurred_at, is_deleted, is_demo, created_at
        FROM shared_expenses
        WHERE id = $1 AND group_id = $2 AND is_deleted = FALSE
        "#,
    )
    .bind(expense_id)
    .bind(group_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Shared expense not found".to_string()))?;

    let old_splits = sqlx::query_as::<_, SharedExpenseSplit>(
        "SELECT id, expense_id, user_id, share_amount FROM shared_expense_splits WHERE expense_id = $1",
    )
    .bind(expense_id)
    .fetch_all(&mut *tx)
    .await?;

    let before_json = serde_json::json!({
        "description": existing.description,
        "total_amount": existing.total_amount,
        "split_method": existing.split_method,
        "splits": old_splits,
    });

    let new_total = req.total_amount.unwrap_or(existing.total_amount);
    if new_total != existing.total_amount
        && (existing.bank_account_id.is_some() || existing.linked_transaction_id.is_some())
        && auth.user_id != existing.paid_by_user_id
    {
        return Err(AppError::Forbidden(
            "Only the payer can change the amount of a bank-linked shared expense".to_string(),
        ));
    }

    let new_desc = req
        .description
        .map(|s| s.trim().to_string())
        .unwrap_or_else(|| existing.description.clone());
    let new_method = req.split_method.unwrap_or_else(|| existing.split_method.clone());

    let new_splits: Vec<(Uuid, Decimal)> = if req.participant_ids.is_some() || req.custom_splits.is_some() || req.total_amount.is_some() {
        match new_method.as_str() {
            "equal" => {
                let participants = req.participant_ids.unwrap_or_else(|| {
                    old_splits.iter().map(|s| s.user_id).collect()
                });
                compute_equal_splits(new_total, &participants)?
            }
            "custom" => {
                let custom = req.custom_splits.unwrap_or_default();
                let pairs: Vec<(Uuid, Decimal)> =
                    custom.into_iter().map(|c| (c.user_id, c.share_amount)).collect();
                validate_custom_splits(new_total, &pairs)?;
                pairs
            }
            _ => return Err(AppError::BadRequest("Invalid split_method".to_string())),
        }
    } else {
        old_splits.iter().map(|s| (s.user_id, s.share_amount)).collect()
    };

    for (uid, _) in &new_splits {
        ensure_group_member(&state.pool, group_id, *uid).await?;
    }

    if new_total != existing.total_amount {
        if let Some(linked_tx_id) = existing.linked_transaction_id {
            let delta = new_total - existing.total_amount;
            let acct_id: Option<Uuid> = sqlx::query_scalar(
                "UPDATE transactions SET amount = $3, updated_at = NOW() WHERE id = $1 AND user_id = $2 RETURNING bank_account_id",
            )
            .bind(linked_tx_id)
            .bind(existing.paid_by_user_id)
            .bind(new_total)
            .fetch_optional(&mut *tx)
            .await?;

            if let Some(aid) = acct_id.or(existing.bank_account_id) {
                sqlx::query(
                    "UPDATE bank_accounts SET current_balance = current_balance - $3, updated_at = NOW() WHERE id = $1 AND user_id = $2",
                )
                .bind(aid)
                .bind(existing.paid_by_user_id)
                .bind(delta)
                .execute(&mut *tx)
                .await?;
            }
        }
    }

    let updated = sqlx::query_as::<_, SharedExpense>(
        r#"
        UPDATE shared_expenses
        SET description = $3, total_amount = $4, split_method = $5, updated_at = NOW()
        WHERE id = $1 AND group_id = $2
        RETURNING id, group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
                  total_amount, description, split_method, occurred_at, is_deleted, is_demo, created_at
        "#,
    )
    .bind(expense_id)
    .bind(group_id)
    .bind(&new_desc)
    .bind(new_total)
    .bind(&new_method)
    .fetch_one(&mut *tx)
    .await?;

    sqlx::query("DELETE FROM shared_expense_splits WHERE expense_id = $1")
        .bind(expense_id)
        .execute(&mut *tx)
        .await?;

    let mut saved_splits = Vec::with_capacity(new_splits.len());
    for (uid, share) in &new_splits {
        let split = sqlx::query_as::<_, SharedExpenseSplit>(
            "INSERT INTO shared_expense_splits (expense_id, user_id, share_amount) VALUES ($1, $2, $3) RETURNING id, expense_id, user_id, share_amount",
        )
        .bind(expense_id)
        .bind(uid)
        .bind(share)
        .fetch_one(&mut *tx)
        .await?;
        saved_splits.push(split);
    }

    let after_json = serde_json::json!({
        "description": updated.description,
        "total_amount": updated.total_amount,
        "split_method": updated.split_method,
        "splits": saved_splits,
    });

    sqlx::query(
        r#"
        INSERT INTO expense_audit_logs (expense_id, group_id, actor_user_id, action, before_state, after_state)
        VALUES ($1, $2, $3, 'update', $4, $5)
        "#,
    )
    .bind(expense_id)
    .bind(group_id)
    .bind(auth.user_id)
    .bind(before_json)
    .bind(after_json)
    .execute(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(SharedExpenseWithSplits {
        expense: updated,
        splits: saved_splits,
    }))
}

pub async fn delete_group_expense(
    auth: AuthUser,
    Path((group_id, expense_id)): Path<(Uuid, Uuid)>,
    State(state): State<AppState>,
) -> Result<Json<serde_json::Value>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    let mut tx = state.pool.begin().await?;
    let current = sqlx::query_as::<_, SharedExpense>(
        r#"
        SELECT id, group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
               total_amount, description, split_method, occurred_at, is_deleted, is_demo, created_at
        FROM shared_expenses
        WHERE id = $1 AND group_id = $2 AND is_deleted = FALSE
        "#,
    )
    .bind(expense_id)
    .bind(group_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Shared expense not found".to_string()))?;

    if (current.bank_account_id.is_some() || current.linked_transaction_id.is_some())
        && auth.user_id != current.paid_by_user_id
    {
        return Err(AppError::Forbidden(
            "Only the payer can delete a bank-linked shared expense".to_string(),
        ));
    }

    let existing = sqlx::query_as::<_, SharedExpense>(
        r#"
        UPDATE shared_expenses
        SET is_deleted = TRUE, linked_transaction_id = NULL, updated_at = NOW()
        WHERE id = $1 AND group_id = $2 AND is_deleted = FALSE
        RETURNING id, group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
                  total_amount, description, split_method, occurred_at, is_deleted, is_demo, created_at
        "#,
    )
    .bind(expense_id)
    .bind(group_id)
    .fetch_one(&mut *tx)
    .await?;

    if let Some(linked_tx_id) = current.linked_transaction_id {
        let deleted_tx = sqlx::query_as::<_, (Uuid, Decimal, String)>(
            "DELETE FROM transactions WHERE id = $1 AND user_id = $2 RETURNING bank_account_id, amount, direction",
        )
        .bind(linked_tx_id)
        .bind(current.paid_by_user_id)
        .fetch_optional(&mut *tx)
        .await?;

        if let Some((aid, amt, dir)) = deleted_tx {
            let reverse_delta = if dir == "credit" { -amt } else { amt };
            sqlx::query(
                "UPDATE bank_accounts SET current_balance = current_balance + $3, updated_at = NOW() WHERE id = $1 AND user_id = $2",
            )
            .bind(aid)
            .bind(current.paid_by_user_id)
            .bind(reverse_delta)
            .execute(&mut *tx)
            .await?;
        }
    }

    let before_json = serde_json::json!({
        "description": existing.description,
        "total_amount": existing.total_amount,
    });

    sqlx::query(
        r#"
        INSERT INTO expense_audit_logs (expense_id, group_id, actor_user_id, action, before_state)
        VALUES ($1, $2, $3, 'delete', $4)
        "#,
    )
    .bind(expense_id)
    .bind(group_id)
    .bind(auth.user_id)
    .bind(before_json)
    .execute(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(serde_json::json!({ "deleted": true, "expense_id": expense_id })))
}

pub async fn expense_audit_history(
    auth: AuthUser,
    Path((group_id, expense_id)): Path<(Uuid, Uuid)>,
    State(state): State<AppState>,
) -> Result<Json<Vec<ExpenseAuditLog>>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    let logs = sqlx::query_as::<_, ExpenseAuditLog>(
        r#"
        SELECT id, expense_id, group_id, actor_user_id, action, before_state, after_state, created_at
        FROM expense_audit_logs
        WHERE group_id = $1 AND expense_id = $2
        ORDER BY created_at DESC
        "#,
    )
    .bind(group_id)
    .bind(expense_id)
    .fetch_all(&state.pool)
    .await?;

    Ok(Json(logs))
}

pub async fn group_balances(
    auth: AuthUser,
    Path(group_id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<SquadBalanceReport>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;

    let member_ids: Vec<Uuid> =
        sqlx::query_scalar("SELECT user_id FROM group_members WHERE group_id = $1")
            .bind(group_id)
            .fetch_all(&state.pool)
            .await?;

    let expenses = sqlx::query_as::<_, SharedExpense>(
        r#"
        SELECT id, group_id, paid_by_user_id, bank_account_id, linked_transaction_id,
               total_amount, description, split_method, occurred_at, is_deleted, is_demo, created_at
        FROM shared_expenses
        WHERE group_id = $1 AND is_deleted = FALSE
        "#,
    )
    .bind(group_id)
    .fetch_all(&state.pool)
    .await?;

    let mut exp_inputs = Vec::with_capacity(expenses.len());
    for exp in expenses {
        let splits = sqlx::query_as::<_, SharedExpenseSplit>(
            "SELECT id, expense_id, user_id, share_amount FROM shared_expense_splits WHERE expense_id = $1",
        )
        .bind(exp.id)
        .fetch_all(&state.pool)
        .await?;
        exp_inputs.push(ExpenseBalanceInput {
            paid_by_user_id: exp.paid_by_user_id,
            total_amount: exp.total_amount,
            splits: splits.into_iter().map(|s| (s.user_id, s.share_amount)).collect(),
        });
    }

    let settlements = sqlx::query_as::<_, SettlementRecord>(
        "SELECT id, group_id, from_user_id, to_user_id, amount, note, settled_at, is_demo FROM settlements WHERE group_id = $1",
    )
    .bind(group_id)
    .fetch_all(&state.pool)
    .await?;

    let stl_inputs: Vec<SettlementBalanceInput> = settlements
        .into_iter()
        .map(|s| SettlementBalanceInput {
            from_user_id: s.from_user_id,
            to_user_id: s.to_user_id,
            amount: s.amount,
        })
        .collect();

    Ok(Json(compute_squad_balances(
        &member_ids,
        &exp_inputs,
        &stl_inputs,
    )))
}

pub async fn list_settlements(
    auth: AuthUser,
    Path(group_id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<Vec<SettlementRecord>>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;
    let rows = sqlx::query_as::<_, SettlementRecord>(
        r#"
        SELECT id, group_id, from_user_id, to_user_id, amount, note, settled_at, is_demo
        FROM settlements
        WHERE group_id = $1
        ORDER BY settled_at DESC
        "#,
    )
    .bind(group_id)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(rows))
}

#[derive(Deserialize)]
pub struct CreateSettlementRequest {
    pub from_user_id: Uuid,
    pub to_user_id: Uuid,
    pub amount: Decimal,
    pub note: Option<String>,
}

pub async fn create_settlement(
    auth: AuthUser,
    Path(group_id): Path<Uuid>,
    State(state): State<AppState>,
    Json(req): Json<CreateSettlementRequest>,
) -> Result<Json<SettlementRecord>, AppError> {
    ensure_group_member(&state.pool, group_id, auth.user_id).await?;
    ensure_group_member(&state.pool, group_id, req.from_user_id).await?;
    ensure_group_member(&state.pool, group_id, req.to_user_id).await?;

    if auth.user_id != req.from_user_id && auth.user_id != req.to_user_id {
        return Err(AppError::Forbidden(
            "You can only record settlements involving yourself".to_string(),
        ));
    }

    if req.from_user_id == req.to_user_id {
        return Err(AppError::BadRequest(
            "Sender and recipient cannot be the same user".to_string(),
        ));
    }
    if req.amount <= Decimal::ZERO {
        return Err(AppError::BadRequest(
            "Settlement amount must be greater than zero".to_string(),
        ));
    }

    // Note: Settlements NEVER create income or expense budget entries.
    let record = sqlx::query_as::<_, SettlementRecord>(
        r#"
        INSERT INTO settlements (group_id, from_user_id, to_user_id, amount, note)
        VALUES ($1, $2, $3, $4, $5)
        RETURNING id, group_id, from_user_id, to_user_id, amount, note, settled_at, is_demo
        "#,
    )
    .bind(group_id)
    .bind(req.from_user_id)
    .bind(req.to_user_id)
    .bind(req.amount)
    .bind(req.note.unwrap_or_default())
    .fetch_one(&state.pool)
    .await?;

    Ok(Json(record))
}
