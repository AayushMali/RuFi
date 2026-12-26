use axum::{
    body::Body,
    http::{header, Method, Request, StatusCode},
};
use http_body_util::BodyExt;
use rufi_backend::{build_app, config::AppConfig, AppState};
use serde_json::{json, Value};
use sqlx::postgres::PgPoolOptions;
use tower::ServiceExt;
use uuid::Uuid;

async fn setup_app() -> (axum::Router, sqlx::PgPool) {
    let db_url = std::env::var("DATABASE_URL")
        .unwrap_or_else(|_| "postgres://aayushmali@localhost:5432/rufi".to_string());
    let pool = PgPoolOptions::new()
        .max_connections(5)
        .connect(&db_url)
        .await
        .expect("Failed to connect to Postgres");
    sqlx::migrate!("./migrations")
        .run(&pool)
        .await
        .expect("Migrations failed");

    let config = AppConfig {
        database_url: db_url,
        jwt_secret: "test-secret-key".to_string(),
        host: "127.0.0.1".to_string(),
        port: 0,
        upload_dir: "/tmp/rufi_test_uploads".to_string(),
    };
    let app = build_app(AppState {
        pool: pool.clone(),
        config,
    });
    (app, pool)
}

async fn req_json(
    app: &axum::Router,
    method: Method,
    path: &str,
    token: Option<&str>,
    body: Option<Value>,
) -> (StatusCode, Value) {
    let mut builder = Request::builder()
        .method(method)
        .uri(path)
        .header(header::CONTENT_TYPE, "application/json");
    if let Some(t) = token {
        builder = builder.header(header::AUTHORIZATION, format!("Bearer {t}"));
    }
    let req_body = match body {
        Some(v) => Body::from(v.to_string()),
        None => Body::empty(),
    };
    let res = app
        .clone()
        .oneshot(builder.body(req_body).unwrap())
        .await
        .unwrap();
    let status = res.status();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    let json_val: Value = if bytes.is_empty() {
        Value::Null
    } else {
        serde_json::from_slice(&bytes).unwrap_or(Value::Null)
    };
    (status, json_val)
}

async fn register_user(app: &axum::Router, prefix: &str) -> (String, String) {
    let id_suffix = Uuid::new_v4().simple().to_string();
    let (status, body) = req_json(
        app,
        Method::POST,
        "/api/v1/auth/register",
        None,
        Some(json!({
            "email": format!("{prefix}_{id_suffix}@test.local"),
            "username": format!("{prefix}_{}", &id_suffix[..8]),
            "display_name": format!("User {prefix}"),
            "password": "Password123!"
        })),
    )
    .await;
    assert_eq!(status, StatusCode::OK, "register failed: {body}");
    (
        body["token"].as_str().unwrap().to_string(),
        body["user"]["id"].as_str().unwrap().to_string(),
    )
}

#[tokio::test]
async fn regression_batch_1_financial_security_and_sms() {
    let (app, _pool) = setup_app().await;

    let (alice_tok, alice_id) = register_user(&app, "alice").await;
    let (bob_tok, bob_id) = register_user(&app, "bob").await;
    let (charlie_tok, charlie_id) = register_user(&app, "charlie").await;
    let (_outsider_tok, outsider_id) = register_user(&app, "outsider").await;

    // ISSUE-012: Empty display_name or invalid accent_color rejected (400), valid update succeeds (200)
    let (st, _) = req_json(
        &app,
        Method::PATCH,
        "/api/v1/profile",
        Some(&alice_tok),
        Some(json!({ "display_name": "   " })),
    )
    .await;
    assert_eq!(st, StatusCode::BAD_REQUEST);

    let (st, _) = req_json(
        &app,
        Method::PATCH,
        "/api/v1/profile",
        Some(&alice_tok),
        Some(json!({ "accent_color": "not-a-hex" })),
    )
    .await;
    assert_eq!(st, StatusCode::BAD_REQUEST);

    let (st, prof) = req_json(
        &app,
        Method::PATCH,
        "/api/v1/profile",
        Some(&alice_tok),
        Some(json!({ "display_name": "Alice Shinobi" })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    assert_eq!(prof["display_name"], "Alice Shinobi");

    // Create 2 bank accounts for Alice
    let (st, acc1) = req_json(
        &app,
        Method::POST,
        "/api/v1/accounts",
        Some(&alice_tok),
        Some(json!({
            "bank_name": "HDFC Bank",
            "nickname": "Salary",
            "masked_account": "XX1234",
            "account_type": "salary",
            "initial_balance": "48649.50",
            "is_primary": true
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let acc1_id = acc1["id"].as_str().unwrap();

    let (st, acc2) = req_json(
        &app,
        Method::POST,
        "/api/v1/accounts",
        Some(&alice_tok),
        Some(json!({
            "bank_name": "SBI",
            "nickname": "Savings",
            "masked_account": "XX5678",
            "account_type": "savings",
            "initial_balance": "10000.00"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let acc2_id = acc2["id"].as_str().unwrap();

    // ISSUE-007: Atomic two-account self-transfer (same account -> 400; valid -> 200 & balances consistent)
    let (st, _) = req_json(
        &app,
        Method::POST,
        "/api/v1/transactions/transfer",
        Some(&alice_tok),
        Some(json!({
            "from_account_id": acc1_id,
            "to_account_id": acc1_id,
            "amount": "500.00"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::BAD_REQUEST);

    let (st, _) = req_json(
        &app,
        Method::POST,
        "/api/v1/transactions/transfer",
        Some(&alice_tok),
        Some(json!({
            "from_account_id": acc1_id,
            "to_account_id": acc2_id,
            "amount": "1000.00",
            "description": "Savings move"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);

    let (_, accts_after_txf) = req_json(&app, Method::GET, "/api/v1/accounts", Some(&alice_tok), None).await;
    let bal1 = accts_after_txf.as_array().unwrap().iter().find(|a| a["id"] == acc1_id).unwrap()["current_balance"].as_str().unwrap();
    let bal2 = accts_after_txf.as_array().unwrap().iter().find(|a| a["id"] == acc2_id).unwrap()["current_balance"].as_str().unwrap();
    assert_eq!(bal1, "47649.50");
    assert_eq!(bal2, "11000.00");

    // ISSUE-010: Cross-user category_id rejected (404)
    let (_, bob_cats) = req_json(&app, Method::GET, "/api/v1/budgets/categories", Some(&bob_tok), None).await;
    let bob_cat_id = bob_cats[0]["id"].as_str().unwrap();
    let (st, _) = req_json(
        &app,
        Method::POST,
        "/api/v1/transactions",
        Some(&alice_tok),
        Some(json!({
            "bank_account_id": acc1_id,
            "category_id": bob_cat_id,
            "amount": "100.00",
            "direction": "debit"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::NOT_FOUND);

    // ISSUE-004: SMS parse & confirm preserves occurred_at date (01-11-2026)
    let (st, parsed) = req_json(
        &app,
        Method::POST,
        "/api/v1/sms/parse",
        Some(&alice_tok),
        Some(json!({
            "raw_text": "HDFC Bank: INR 250.00 debited from A/c XX1234 on 01-11-2026 14:30:00 to Zomato. UPI Ref No 112233445566."
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let cand = &parsed["candidates"][0];
    assert!(cand["occurred_at"].as_str().unwrap().starts_with("2026-11-01"));

    let (st, confirmed) = req_json(
        &app,
        Method::POST,
        "/api/v1/sms/confirm",
        Some(&alice_tok),
        Some(json!({
            "items": [{
                "index": 0,
                "bank_account_id": acc1_id,
                "amount": "250.00",
                "direction": "debit",
                "description": cand["description"],
                "reference_id": cand["reference_id"],
                "occurred_at": cand["occurred_at"],
                "raw_sms_hash": cand["raw_sms_hash"],
                "raw_text": cand["raw_text"]
            }]
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    assert_eq!(confirmed["imported_count"], 1);
    assert!(confirmed["imported_transactions"][0]["occurred_at"].as_str().unwrap().starts_with("2026-11-01"));

    // ISSUE-010 (SMS confirm): Cross-user category_id rejected in /sms/confirm
    let (st, bad_sms_confirm) = req_json(
        &app,
        Method::POST,
        "/api/v1/sms/confirm",
        Some(&alice_tok),
        Some(json!({
            "items": [{
                "index": 0,
                "bank_account_id": acc1_id,
                "category_id": bob_cat_id,
                "amount": "99.00",
                "direction": "debit",
                "description": "Cross-user cat test",
                "raw_sms_hash": format!("hash_{}", Uuid::new_v4()),
                "raw_text": "Rs.99.00 debited"
            }]
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    assert_eq!(bad_sms_confirm["imported_count"], 0);
    assert_eq!(bad_sms_confirm["skipped_count"], 1);

    // Create Squad with Alice, Bob, Charlie
    let (st, grp) = req_json(
        &app,
        Method::POST,
        "/api/v1/groups",
        Some(&alice_tok),
        Some(json!({
            "name": "Test Squad",
            "member_ids": [bob_id, charlie_id]
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let gid = grp["id"].as_str().unwrap();

    // ISSUE-011: Duplicate participant_ids returns 400 (not 409)
    let (st, _) = req_json(
        &app,
        Method::POST,
        &format!("/api/v1/groups/{gid}/expenses"),
        Some(&alice_tok),
        Some(json!({
            "total_amount": "600.00",
            "description": "Dup test",
            "split_method": "equal",
            "participant_ids": [alice_id, alice_id]
        })),
    )
    .await;
    assert_eq!(st, StatusCode::BAD_REQUEST);

    // ISSUE-001 & ISSUE-002: Create bank-linked 1200.00 shared expense (400 each)
    let (st, exp) = req_json(
        &app,
        Method::POST,
        &format!("/api/v1/groups/{gid}/expenses"),
        Some(&alice_tok),
        Some(json!({
            "paid_by_user_id": alice_id,
            "bank_account_id": acc1_id,
            "total_amount": "1200.00",
            "description": "Squad Dinner",
            "split_method": "equal",
            "participant_ids": [alice_id, bob_id, charlie_id],
            "occurred_at": "2026-12-10T12:00:00Z"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let eid = exp["id"].as_str().unwrap();

    // Balance after 47649.50 - 250.00 (SMS) - 1200.00 (shared) = 46199.50
    let (_, accts) = req_json(&app, Method::GET, "/api/v1/accounts", Some(&alice_tok), None).await;
    let bal_after_shared = accts.as_array().unwrap().iter().find(|a| a["id"] == acc1_id).unwrap()["current_balance"].as_str().unwrap();
    assert_eq!(bal_after_shared, "46199.50");

    // ISSUE-002: Budget summary for 2026-12 includes Alice's 400.00 share in personal_spent and 800.00 in shared_receivable
    let (st, bsum) = req_json(
        &app,
        Method::GET,
        "/api/v1/budgets/summary?month=2026-12",
        Some(&alice_tok),
        None,
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    assert_eq!(bsum["total_personal_spent"], "400.00");
    assert_eq!(bsum["total_shared_receivable"], "800.00");

    // ISSUE-006: Non-member split rejected on PATCH (403)
    let (st, _) = req_json(
        &app,
        Method::PATCH,
        &format!("/api/v1/groups/{gid}/expenses/{eid}"),
        Some(&alice_tok),
        Some(json!({
            "total_amount": "1200.00",
            "split_method": "equal",
            "participant_ids": [alice_id, outsider_id]
        })),
    )
    .await;
    assert_eq!(st, StatusCode::FORBIDDEN);

    // ISSUE-001: Non-payer (Bob) cannot edit amount or delete bank-linked expense (403)
    let (st, _) = req_json(
        &app,
        Method::PATCH,
        &format!("/api/v1/groups/{gid}/expenses/{eid}"),
        Some(&bob_tok),
        Some(json!({ "total_amount": "1500.00" })),
    )
    .await;
    assert_eq!(st, StatusCode::FORBIDDEN);

    let (st, _) = req_json(
        &app,
        Method::DELETE,
        &format!("/api/v1/groups/{gid}/expenses/{eid}"),
        Some(&bob_tok),
        None,
    )
    .await;
    assert_eq!(st, StatusCode::FORBIDDEN);

    // Payer (Alice) edits amount 1200 -> 1500 -> balance adjusts by -300 to 45899.50
    let (st, _) = req_json(
        &app,
        Method::PATCH,
        &format!("/api/v1/groups/{gid}/expenses/{eid}"),
        Some(&alice_tok),
        Some(json!({ "total_amount": "1500.00" })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let (_, accts) = req_json(&app, Method::GET, "/api/v1/accounts", Some(&alice_tok), None).await;
    let bal_after_patch = accts.as_array().unwrap().iter().find(|a| a["id"] == acc1_id).unwrap()["current_balance"].as_str().unwrap();
    assert_eq!(bal_after_patch, "45899.50");

    // Payer (Alice) deletes bank-linked expense -> balance reverses +1500 back to 47399.50
    let (st, _) = req_json(
        &app,
        Method::DELETE,
        &format!("/api/v1/groups/{gid}/expenses/{eid}"),
        Some(&alice_tok),
        None,
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let (_, accts) = req_json(&app, Method::GET, "/api/v1/accounts", Some(&alice_tok), None).await;
    let bal_after_del = accts.as_array().unwrap().iter().find(|a| a["id"] == acc1_id).unwrap()["current_balance"].as_str().unwrap();
    assert_eq!(bal_after_del, "47399.50");

    // ISSUE-003: Charlie forging settlement between Bob & Alice -> 403; Bob settling with Alice -> 200
    let (st, _) = req_json(
        &app,
        Method::POST,
        &format!("/api/v1/groups/{gid}/settlements"),
        Some(&charlie_tok),
        Some(json!({
            "from_user_id": bob_id,
            "to_user_id": alice_id,
            "amount": "500.00"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::FORBIDDEN);

    let (st, _) = req_json(
        &app,
        Method::POST,
        &format!("/api/v1/groups/{gid}/settlements"),
        Some(&bob_tok),
        Some(json!({
            "from_user_id": bob_id,
            "to_user_id": alice_id,
            "amount": "100.00"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);

    // ISSUE-008: Custom bucket names expose Unmapped spending so sum == total_personal_spent
    let (_, ba) = req_json(
        &app,
        Method::POST,
        "/api/v1/accounts",
        Some(&bob_tok),
        Some(json!({
            "bank_name": "SBI",
            "nickname": "Main",
            "initial_balance": "5000.00"
        })),
    )
    .await;
    let bob_acc_id = ba["id"].as_str().unwrap();

    let (st, _) = req_json(
        &app,
        Method::POST,
        "/api/v1/transactions",
        Some(&bob_tok),
        Some(json!({
            "bank_account_id": bob_acc_id,
            "amount": "100.00",
            "direction": "debit",
            "kind": "personal",
            "occurred_at": "2026-12-15T10:00:00Z"
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);

    let (st, _) = req_json(
        &app,
        Method::POST,
        "/api/v1/budgets/rules",
        Some(&bob_tok),
        Some(json!({
            "name": "Custom Buckets",
            "is_selected": true,
            "allocations": [
                { "bucket": "Core", "percentage": "50" },
                { "bucket": "Play", "percentage": "30" },
                { "bucket": "Future", "percentage": "20" }
            ]
        })),
    )
    .await;
    assert_eq!(st, StatusCode::OK);

    let (st, bob_sum) = req_json(
        &app,
        Method::GET,
        "/api/v1/budgets/summary?month=2026-12",
        Some(&bob_tok),
        None,
    )
    .await;
    assert_eq!(st, StatusCode::OK);
    let unmapped = bob_sum["buckets"].as_array().unwrap().iter().find(|b| b["bucket"] == "Unmapped").unwrap();
    assert_eq!(unmapped["utilized_amount"], "100.00");

    // ISSUE-009: Two users calling /demo/seed get isolated demo groups (no cross-user leak)
    let (st, d1) = req_json(&app, Method::POST, "/api/v1/demo/seed", Some(&alice_tok), None).await;
    assert_eq!(st, StatusCode::OK);
    let (st, d2) = req_json(&app, Method::POST, "/api/v1/demo/seed", Some(&bob_tok), None).await;
    assert_eq!(st, StatusCode::OK);
    assert_ne!(d1["demo_group_id"], d2["demo_group_id"]);
}
