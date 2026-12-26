use axum::{
    extract::{Path, Query, State},
    Json,
};
use chrono::{NaiveDate, Utc};
use rust_decimal::Decimal;
use rust_decimal_macros::dec;
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::{
    auth::AuthUser,
    error::AppError,
    models::{BudgetAllocation, BudgetRule, Category, MonthlyIncome},
    services::accounting::validate_allocations,
    AppState,
};

pub async fn list_rules(
    auth: AuthUser,
    State(state): State<AppState>,
) -> Result<Json<Vec<BudgetRule>>, AppError> {
    let rules = sqlx::query_as::<_, BudgetRule>(
        "SELECT id, user_id, name, allocations, is_selected, created_at FROM budget_rules WHERE user_id = $1 ORDER BY is_selected DESC, created_at ASC",
    )
    .bind(auth.user_id)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(rules))
}

#[derive(Deserialize)]
pub struct UpsertBudgetRuleRequest {
    pub name: String,
    pub allocations: Vec<BudgetAllocation>,
    pub is_selected: Option<bool>,
}

pub async fn create_rule(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<UpsertBudgetRuleRequest>,
) -> Result<Json<BudgetRule>, AppError> {
    if req.name.trim().is_empty() {
        return Err(AppError::BadRequest("Rule name is required".to_string()));
    }
    validate_allocations(&req.allocations)?;

    let mut tx = state.pool.begin().await?;
    let selected = req.is_selected.unwrap_or(false);
    if selected {
        sqlx::query("UPDATE budget_rules SET is_selected = FALSE WHERE user_id = $1")
            .bind(auth.user_id)
            .execute(&mut *tx)
            .await?;
    }

    let rule = sqlx::query_as::<_, BudgetRule>(
        r#"
        INSERT INTO budget_rules (user_id, name, allocations, is_selected)
        VALUES ($1, $2, $3, $4)
        RETURNING id, user_id, name, allocations, is_selected, created_at
        "#,
    )
    .bind(auth.user_id)
    .bind(req.name.trim())
    .bind(sqlx::types::Json(req.allocations))
    .bind(selected)
    .fetch_one(&mut *tx)
    .await?;

    tx.commit().await?;
    Ok(Json(rule))
}

pub async fn update_rule(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
    Json(req): Json<UpsertBudgetRuleRequest>,
) -> Result<Json<BudgetRule>, AppError> {
    if req.name.trim().is_empty() {
        return Err(AppError::BadRequest("Rule name is required".to_string()));
    }
    validate_allocations(&req.allocations)?;

    let updated = sqlx::query_as::<_, BudgetRule>(
        r#"
        UPDATE budget_rules
        SET name = $3, allocations = $4
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, name, allocations, is_selected, created_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .bind(req.name.trim())
    .bind(sqlx::types::Json(req.allocations))
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("Budget rule not found".to_string()))?;

    Ok(Json(updated))
}

pub async fn select_rule(
    auth: AuthUser,
    Path(id): Path<Uuid>,
    State(state): State<AppState>,
) -> Result<Json<BudgetRule>, AppError> {
    let mut tx = state.pool.begin().await?;
    sqlx::query("UPDATE budget_rules SET is_selected = FALSE WHERE user_id = $1")
        .bind(auth.user_id)
        .execute(&mut *tx)
        .await?;

    let selected = sqlx::query_as::<_, BudgetRule>(
        r#"
        UPDATE budget_rules
        SET is_selected = TRUE
        WHERE id = $1 AND user_id = $2
        RETURNING id, user_id, name, allocations, is_selected, created_at
        "#,
    )
    .bind(id)
    .bind(auth.user_id)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(|| AppError::NotFound("Budget rule not found".to_string()))?;

    tx.commit().await?;
    Ok(Json(selected))
}

#[derive(Deserialize)]
pub struct MonthQuery {
    pub month: Option<String>,
}

pub async fn get_income(
    auth: AuthUser,
    Query(q): Query<MonthQuery>,
    State(state): State<AppState>,
) -> Result<Json<Option<MonthlyIncome>>, AppError> {
    let month = q.month.unwrap_or_else(|| Utc::now().format("%Y-%m").to_string());
    let row = sqlx::query_as::<_, MonthlyIncome>(
        "SELECT id, user_id, month, amount, notes FROM monthly_incomes WHERE user_id = $1 AND month = $2",
    )
    .bind(auth.user_id)
    .bind(month)
    .fetch_optional(&state.pool)
    .await?;
    Ok(Json(row))
}

#[derive(Deserialize)]
pub struct UpsertIncomeRequest {
    pub month: String,
    pub amount: Decimal,
    pub notes: Option<String>,
}

pub async fn upsert_income(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<UpsertIncomeRequest>,
) -> Result<Json<MonthlyIncome>, AppError> {
    if req.amount < Decimal::ZERO {
        return Err(AppError::BadRequest(
            "Monthly income cannot be negative".to_string(),
        ));
    }
    let record = sqlx::query_as::<_, MonthlyIncome>(
        r#"
        INSERT INTO monthly_incomes (user_id, month, amount, notes)
        VALUES ($1, $2, $3, $4)
        ON CONFLICT (user_id, month)
        DO UPDATE SET amount = EXCLUDED.amount, notes = EXCLUDED.notes, updated_at = NOW()
        RETURNING id, user_id, month, amount, notes
        "#,
    )
    .bind(auth.user_id)
    .bind(req.month.trim())
    .bind(req.amount)
    .bind(req.notes.unwrap_or_default())
    .fetch_one(&state.pool)
    .await?;

    Ok(Json(record))
}

pub async fn list_categories(
    auth: AuthUser,
    State(state): State<AppState>,
) -> Result<Json<Vec<Category>>, AppError> {
    let cats = sqlx::query_as::<_, Category>(
        "SELECT id, user_id, name, bucket, icon, color, is_default FROM categories WHERE user_id = $1 ORDER BY bucket, name",
    )
    .bind(auth.user_id)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(cats))
}

#[derive(Deserialize)]
pub struct CreateCategoryRequest {
    pub name: String,
    pub bucket: String,
    pub icon: Option<String>,
    pub color: Option<String>,
}

pub async fn create_category(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<CreateCategoryRequest>,
) -> Result<Json<Category>, AppError> {
    if req.name.trim().is_empty() || req.bucket.trim().is_empty() {
        return Err(AppError::BadRequest(
            "Category name and bucket are required".to_string(),
        ));
    }
    let cat = sqlx::query_as::<_, Category>(
        r#"
        INSERT INTO categories (user_id, name, bucket, icon, color)
        VALUES ($1, $2, $3, $4, $5)
        RETURNING id, user_id, name, bucket, icon, color, is_default
        "#,
    )
    .bind(auth.user_id)
    .bind(req.name.trim())
    .bind(req.bucket.trim())
    .bind(req.icon.unwrap_or_else(|| "category".to_string()))
    .bind(req.color.unwrap_or_else(|| "#7C3AED".to_string()))
    .fetch_one(&state.pool)
    .await?;
    Ok(Json(cat))
}

#[derive(Serialize)]
pub struct BucketProgress {
    pub bucket: String,
    pub percentage: Decimal,
    pub allocated_amount: Decimal,
    pub utilized_amount: Decimal,
    pub remaining_amount: Decimal,
}

#[derive(Serialize)]
pub struct BudgetSummaryResponse {
    pub month: String,
    pub monthly_income: Decimal,
    pub active_rule: Option<BudgetRule>,
    pub total_personal_spent: Decimal,
    pub total_shared_receivable: Decimal,
    pub total_remaining_from_income: Decimal,
    pub previous_month: String,
    pub previous_month_spent: Decimal,
    pub buckets: Vec<BucketProgress>,
}

fn previous_month_str(month: &str) -> String {
    if let Ok(d) = NaiveDate::parse_from_str(&format!("{month}-01"), "%Y-%m-%d") {
        let prev = d - chrono::Duration::days(1);
        return prev.format("%Y-%m").to_string();
    }
    month.to_string()
}

pub async fn budget_summary(
    auth: AuthUser,
    Query(q): Query<MonthQuery>,
    State(state): State<AppState>,
) -> Result<Json<BudgetSummaryResponse>, AppError> {
    let month = q.month.unwrap_or_else(|| Utc::now().format("%Y-%m").to_string());
    let prev_month = previous_month_str(&month);

    let income_amt: Decimal = sqlx::query_scalar(
        "SELECT COALESCE((SELECT amount FROM monthly_incomes WHERE user_id = $1 AND month = $2), 0.00)",
    )
    .bind(auth.user_id)
    .bind(&month)
    .fetch_one(&state.pool)
    .await?;

    let active_rule = sqlx::query_as::<_, BudgetRule>(
        "SELECT id, user_id, name, allocations, is_selected, created_at FROM budget_rules WHERE user_id = $1 AND is_selected = TRUE LIMIT 1",
    )
    .bind(auth.user_id)
    .fetch_optional(&state.pool)
    .await?;

    let personal_tx_spent: Decimal = sqlx::query_scalar(
        r#"
        SELECT COALESCE(SUM(amount), 0.00)
        FROM transactions
        WHERE user_id = $1
          AND direction = 'debit'
          AND kind = 'personal'
          AND to_char(occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
        "#,
    )
    .bind(auth.user_id)
    .bind(&month)
    .fetch_one(&state.pool)
    .await?;

    let shared_own_share: Decimal = sqlx::query_scalar(
        r#"
        SELECT COALESCE(SUM(s.share_amount), 0.00)
        FROM shared_expense_splits s
        INNER JOIN shared_expenses e ON e.id = s.expense_id
        WHERE s.user_id = $1
          AND e.is_deleted = FALSE
          AND to_char(e.occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
        "#,
    )
    .bind(auth.user_id)
    .bind(&month)
    .fetch_one(&state.pool)
    .await?;

    let total_personal_spent = (personal_tx_spent + shared_own_share).round_dp(2);

    let gross_shared_receivable: Decimal = sqlx::query_scalar(
        r#"
        SELECT COALESCE(SUM(amount), 0.00)
        FROM transactions
        WHERE user_id = $1
          AND direction = 'debit'
          AND kind = 'shared_receivable'
          AND to_char(occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
        "#,
    )
    .bind(auth.user_id)
    .bind(&month)
    .fetch_one(&state.pool)
    .await?;

    let linked_own_share: Decimal = sqlx::query_scalar(
        r#"
        SELECT COALESCE(SUM(s.share_amount), 0.00)
        FROM shared_expense_splits s
        INNER JOIN shared_expenses e ON e.id = s.expense_id
        WHERE s.user_id = $1
          AND e.paid_by_user_id = $1
          AND e.linked_transaction_id IS NOT NULL
          AND e.is_deleted = FALSE
          AND to_char(e.occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
        "#,
    )
    .bind(auth.user_id)
    .bind(&month)
    .fetch_one(&state.pool)
    .await?;

    let total_shared_receivable = (gross_shared_receivable - linked_own_share)
        .max(Decimal::ZERO)
        .round_dp(2);

    let prev_tx_spent: Decimal = sqlx::query_scalar(
        r#"
        SELECT COALESCE(SUM(amount), 0.00)
        FROM transactions
        WHERE user_id = $1
          AND direction = 'debit'
          AND kind = 'personal'
          AND to_char(occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
        "#,
    )
    .bind(auth.user_id)
    .bind(&prev_month)
    .fetch_one(&state.pool)
    .await?;

    let prev_shared_own: Decimal = sqlx::query_scalar(
        r#"
        SELECT COALESCE(SUM(s.share_amount), 0.00)
        FROM shared_expense_splits s
        INNER JOIN shared_expenses e ON e.id = s.expense_id
        WHERE s.user_id = $1
          AND e.is_deleted = FALSE
          AND to_char(e.occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
        "#,
    )
    .bind(auth.user_id)
    .bind(&prev_month)
    .fetch_one(&state.pool)
    .await?;

    let previous_month_spent = (prev_tx_spent + prev_shared_own).round_dp(2);

    #[derive(sqlx::FromRow)]
    struct BucketSpent {
        bucket: String,
        spent: Decimal,
    }

    let bucket_spents = sqlx::query_as::<_, BucketSpent>(
        r#"
        SELECT bucket, COALESCE(SUM(spent), 0.00) AS spent
        FROM (
            SELECT COALESCE(c.bucket, 'Wants') AS bucket, t.amount AS spent
            FROM transactions t
            LEFT JOIN categories c ON t.category_id = c.id
            WHERE t.user_id = $1
              AND t.direction = 'debit'
              AND t.kind = 'personal'
              AND to_char(t.occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
            UNION ALL
            SELECT 'Wants' AS bucket, s.share_amount AS spent
            FROM shared_expense_splits s
            INNER JOIN shared_expenses e ON e.id = s.expense_id
            WHERE s.user_id = $1
              AND e.is_deleted = FALSE
              AND to_char(e.occurred_at AT TIME ZONE 'UTC', 'YYYY-MM') = $2
        ) combined
        GROUP BY bucket
        "#,
    )
    .bind(auth.user_id)
    .bind(&month)
    .fetch_all(&state.pool)
    .await?;

    let mut buckets = Vec::new();
    if let Some(ref rule) = active_rule {
        for alloc in &rule.allocations.0 {
            let allocated = (income_amt * alloc.percentage / dec!(100)).round_dp(2);
            let utilized = bucket_spents
                .iter()
                .find(|b| b.bucket.eq_ignore_ascii_case(&alloc.bucket))
                .map(|b| b.spent)
                .unwrap_or(Decimal::ZERO);
            buckets.push(BucketProgress {
                bucket: alloc.bucket.clone(),
                percentage: alloc.percentage,
                allocated_amount: allocated,
                utilized_amount: utilized,
                remaining_amount: (allocated - utilized).round_dp(2),
            });
        }

        let unmapped_spent: Decimal = bucket_spents
            .iter()
            .filter(|b| {
                !rule
                    .allocations
                    .0
                    .iter()
                    .any(|a| a.bucket.eq_ignore_ascii_case(&b.bucket))
            })
            .map(|b| b.spent)
            .sum();

        if unmapped_spent > Decimal::ZERO {
            buckets.push(BucketProgress {
                bucket: "Unmapped".to_string(),
                percentage: Decimal::ZERO,
                allocated_amount: Decimal::ZERO,
                utilized_amount: unmapped_spent.round_dp(2),
                remaining_amount: (-unmapped_spent).round_dp(2),
            });
        }
    }

    Ok(Json(BudgetSummaryResponse {
        month,
        monthly_income: income_amt,
        active_rule,
        total_personal_spent,
        total_shared_receivable,
        total_remaining_from_income: (income_amt - total_personal_spent).round_dp(2),
        previous_month: prev_month,
        previous_month_spent,
        buckets,
    }))
}
