use axum::{extract::State, Json};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::{
    auth::{create_jwt, hash_password, verify_password, AuthUser},
    error::AppError,
    models::UserProfile,
    services::seed::seed_defaults_for_user,
    AppState,
};

#[derive(Deserialize)]
pub struct RegisterRequest {
    pub email: String,
    pub username: String,
    pub display_name: String,
    pub password: String,
    pub theme_id: Option<String>,
}

#[derive(Deserialize)]
pub struct LoginRequest {
    pub email: String,
    pub password: String,
}

#[derive(Serialize)]
pub struct AuthResponse {
    pub token: String,
    pub user: UserProfile,
}

pub async fn register(
    State(state): State<AppState>,
    Json(req): Json<RegisterRequest>,
) -> Result<Json<AuthResponse>, AppError> {
    let email = req.email.trim().to_lowercase();
    let username = req.username.trim().to_lowercase();
    let display_name = req.display_name.trim().to_string();

    if email.is_empty() || !email.contains('@') {
        return Err(AppError::BadRequest("Valid email is required".to_string()));
    }
    if username.len() < 3 {
        return Err(AppError::BadRequest(
            "Username must be at least 3 characters".to_string(),
        ));
    }
    if req.password.len() < 8 {
        return Err(AppError::BadRequest(
            "Password must be at least 8 characters".to_string(),
        ));
    }
    if display_name.is_empty() {
        return Err(AppError::BadRequest("Display name is required".to_string()));
    }

    let password_hash = hash_password(&req.password)?;
    let theme_id = req.theme_id.unwrap_or_else(|| "cyber-shinobi".to_string());

    let user = sqlx::query_as::<_, UserProfile>(
        r#"
        INSERT INTO users (email, username, display_name, password_hash, theme_id)
        VALUES ($1, $2, $3, $4, $5)
        RETURNING id, email, username, display_name, avatar_url, banner_url, theme_id, accent_color, bio, created_at
        "#,
    )
    .bind(&email)
    .bind(&username)
    .bind(&display_name)
    .bind(&password_hash)
    .bind(&theme_id)
    .fetch_one(&state.pool)
    .await?;

    seed_defaults_for_user(&state.pool, user.id).await?;
    let token = create_jwt(user.id, &state.config.jwt_secret)?;

    Ok(Json(AuthResponse { token, user }))
}

pub async fn login(
    State(state): State<AppState>,
    Json(req): Json<LoginRequest>,
) -> Result<Json<AuthResponse>, AppError> {
    let email = req.email.trim().to_lowercase();

    #[derive(sqlx::FromRow)]
    struct LoginRow {
        id: Uuid,
        email: String,
        username: String,
        display_name: String,
        password_hash: String,
        avatar_url: Option<String>,
        banner_url: Option<String>,
        theme_id: String,
        accent_color: String,
        bio: String,
        created_at: chrono::DateTime<chrono::Utc>,
    }

    let row = sqlx::query_as::<_, LoginRow>(
        r#"
        SELECT id, email, username, display_name, password_hash, avatar_url, banner_url, theme_id, accent_color, bio, created_at
        FROM users
        WHERE email = $1
        "#,
    )
    .bind(&email)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::Unauthorized("Invalid email or password".to_string()))?;

    if !verify_password(&req.password, &row.password_hash)? {
        return Err(AppError::Unauthorized("Invalid email or password".to_string()));
    }

    let token = create_jwt(row.id, &state.config.jwt_secret)?;
    let user = UserProfile {
        id: row.id,
        email: row.email,
        username: row.username,
        display_name: row.display_name,
        avatar_url: row.avatar_url,
        banner_url: row.banner_url,
        theme_id: row.theme_id,
        accent_color: row.accent_color,
        bio: row.bio,
        created_at: row.created_at,
    };

    Ok(Json(AuthResponse { token, user }))
}

pub async fn me(
    auth: AuthUser,
    State(state): State<AppState>,
) -> Result<Json<UserProfile>, AppError> {
    let user = sqlx::query_as::<_, UserProfile>(
        r#"
        SELECT id, email, username, display_name, avatar_url, banner_url, theme_id, accent_color, bio, created_at
        FROM users
        WHERE id = $1
        "#,
    )
    .bind(auth.user_id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(|| AppError::NotFound("User not found".to_string()))?;

    Ok(Json(user))
}
