use chrono::Utc;
use rust_decimal_macros::dec;
use sqlx::PgPool;
use uuid::Uuid;

use crate::{auth::hash_password, error::AppError, models::BudgetAllocation};

pub async fn seed_defaults_for_user(pool: &PgPool, user_id: Uuid) -> Result<(), AppError> {
    let default_categories = [
        ("Rent & Bills", "Needs", "home", "#38BDF8"),
        ("Groceries & Food", "Needs", "restaurant", "#10B981"),
        ("Transport & Fuel", "Needs", "directions_car", "#0EA5E9"),
        ("Dining & Hangouts", "Wants", "fastfood", "#F59E0B"),
        ("Anime & Gaming", "Wants", "sports_esports", "#EC4899"),
        ("Shopping", "Wants", "shopping_bag", "#A855F7"),
        ("Emergency & SIP", "Savings", "savings", "#22C55E"),
        ("Investments", "Savings", "trending_up", "#14B8A6"),
    ];

    for (name, bucket, icon, color) in default_categories {
        sqlx::query(
            r#"
            INSERT INTO categories (user_id, name, bucket, icon, color, is_default)
            VALUES ($1, $2, $3, $4, $5, TRUE)
            ON CONFLICT (user_id, name) DO NOTHING
            "#,
        )
        .bind(user_id)
        .bind(name)
        .bind(bucket)
        .bind(icon)
        .bind(color)
        .execute(pool)
        .await?;
    }

    let existing_rules: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM budget_rules WHERE user_id = $1")
        .bind(user_id)
        .fetch_one(pool)
        .await?;

    if existing_rules == 0 {
        let presets = [
            (
                "Balanced Shinobi (50/30/20)",
                vec![
                    BudgetAllocation { bucket: "Needs".into(), percentage: dec!(50) },
                    BudgetAllocation { bucket: "Wants".into(), percentage: dec!(30) },
                    BudgetAllocation { bucket: "Savings".into(), percentage: dec!(20) },
                ],
                true,
            ),
            (
                "Focused Saver (60/20/20)",
                vec![
                    BudgetAllocation { bucket: "Needs".into(), percentage: dec!(60) },
                    BudgetAllocation { bucket: "Wants".into(), percentage: dec!(20) },
                    BudgetAllocation { bucket: "Savings".into(), percentage: dec!(20) },
                ],
                false,
            ),
            (
                "Essentialist (70/20/10)",
                vec![
                    BudgetAllocation { bucket: "Needs".into(), percentage: dec!(70) },
                    BudgetAllocation { bucket: "Wants".into(), percentage: dec!(20) },
                    BudgetAllocation { bucket: "Savings".into(), percentage: dec!(10) },
                ],
                false,
            ),
        ];

        for (name, allocs, selected) in presets {
            sqlx::query(
                r#"
                INSERT INTO budget_rules (user_id, name, allocations, is_selected)
                VALUES ($1, $2, $3, $4)
                "#,
            )
            .bind(user_id)
            .bind(name)
            .bind(sqlx::types::Json(allocs))
            .bind(selected)
            .execute(pool)
            .await?;
        }
    }

    Ok(())
}

pub async fn seed_demo_squad(pool: &PgPool, current_user_id: Uuid) -> Result<Uuid, AppError> {
    let demo_friends = [
        ("renji_k", "Renji Kuro", "cyber-shinobi", "#22D3EE", "Tracking ramen & tech gear."),
        ("akira_s", "Akira Sato", "crimson-spirit", "#F59E0B", "Splitting weekend turf & snacks."),
        ("hana_m", "Hana Mori", "sakura-blade", "#FB7185", "Coffee fund & manga hauls."),
        ("kael_v", "Kael Vance", "moonlight-alchemy", "#E879F9", "Midnight gamer & bill splitter."),
        ("sora_t", "Sora Tanaka", "emerald-mecha", "#34D399", "Unit-01 savings mode active."),
        ("yuna_r", "Yuna Rei", "astral-ronin", "#38BDF8", "Zero-debt ronin."),
        ("daichi_n", "Daichi Nori", "cyber-shinobi", "#7C3AED", "Always forgets who paid for chai."),
    ];

    let pw_hash = hash_password("DemoPass123!")?;
    let mut friend_ids = vec![current_user_id];

    for (uname, dname, theme, accent, bio) in demo_friends {
        let email = format!("{uname}@demo.rufi.local");
        let existing: Option<Uuid> = sqlx::query_scalar("SELECT id FROM users WHERE username = $1")
            .bind(uname)
            .fetch_optional(pool)
            .await?;

        let uid = if let Some(id) = existing {
            id
        } else {
            let new_id = sqlx::query_scalar::<_, Uuid>(
                r#"
                INSERT INTO users (email, username, display_name, password_hash, theme_id, accent_color, bio)
                VALUES ($1, $2, $3, $4, $5, $6, $7)
                RETURNING id
                "#,
            )
            .bind(&email)
            .bind(uname)
            .bind(dname)
            .bind(&pw_hash)
            .bind(theme)
            .bind(accent)
            .bind(bio)
            .fetch_one(pool)
            .await?;
            seed_defaults_for_user(pool, new_id).await?;
            new_id
        };
        friend_ids.push(uid);
    }

    // Create a demo group if user doesn't already have one named "Konoha Night Squad (Demo)"
    let existing_group: Option<Uuid> = sqlx::query_scalar(
        "SELECT id FROM groups WHERE name = 'Tokyo Ramen Squad (Demo)' AND is_demo = TRUE LIMIT 1",
    )
    .fetch_optional(pool)
    .await?;

    let group_id = if let Some(gid) = existing_group {
        sqlx::query(
            "INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'member') ON CONFLICT DO NOTHING",
        )
        .bind(gid)
        .bind(current_user_id)
        .execute(pool)
        .await?;
        gid
    } else {
        let gid = sqlx::query_scalar::<_, Uuid>(
            r#"
            INSERT INTO groups (name, banner_color, created_by, is_demo)
            VALUES ('Tokyo Ramen Squad (Demo)', '#7C3AED', $1, TRUE)
            RETURNING id
            "#,
        )
        .bind(current_user_id)
        .fetch_one(pool)
        .await?;

        for (idx, uid) in friend_ids.iter().enumerate() {
            let role = if idx == 0 { "owner" } else { "member" };
            sqlx::query(
                "INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING",
            )
            .bind(gid)
            .bind(uid)
            .bind(role)
            .execute(pool)
            .await?;
        }

        // Seed 2 demo shared expenses
        let exp1 = sqlx::query_scalar::<_, Uuid>(
            r#"
            INSERT INTO shared_expenses (group_id, paid_by_user_id, total_amount, description, split_method, occurred_at, is_demo)
            VALUES ($1, $2, 1600.00, 'Izakaya Ramen Night (Demo)', 'equal', $3, TRUE)
            RETURNING id
            "#,
        )
        .bind(gid)
        .bind(current_user_id)
        .bind(Utc::now())
        .fetch_one(pool)
        .await?;

        for uid in &friend_ids {
            sqlx::query(
                "INSERT INTO shared_expense_splits (expense_id, user_id, share_amount) VALUES ($1, $2, 200.00)",
            )
            .bind(exp1)
            .bind(uid)
            .execute(pool)
            .await?;
        }

        gid
    };

    // Ensure current user has at least one demo bank account if they have none
    let acct_count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM bank_accounts WHERE user_id = $1")
        .bind(current_user_id)
        .fetch_one(pool)
        .await?;

    if acct_count == 0 {
        sqlx::query(
            r#"
            INSERT INTO bank_accounts (user_id, bank_name, nickname, masked_account, account_type, initial_balance, current_balance, is_primary, is_demo)
            VALUES
            ($1, 'HDFC Bank', 'Salary Account', 'XX1234', 'salary', 45000.00, 45000.00, TRUE, TRUE),
            ($1, 'SBI', 'Savings Vault', 'XX5678', 'savings', 18000.00, 18000.00, FALSE, TRUE)
            "#,
        )
        .bind(current_user_id)
        .execute(pool)
        .await?;
    }

    let current_month = Utc::now().format("%Y-%m").to_string();
    sqlx::query(
        r#"
        INSERT INTO monthly_incomes (user_id, month, amount, notes)
        VALUES ($1, $2, 45000.00, 'Demo monthly salary')
        ON CONFLICT (user_id, month) DO NOTHING
        "#,
    )
    .bind(current_user_id)
    .bind(&current_month)
    .execute(pool)
    .await?;

    Ok(group_id)
}
