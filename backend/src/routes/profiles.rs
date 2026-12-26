use axum::{
    extract::{Multipart, State},
    Json,
};
use serde::Deserialize;
use std::path::PathBuf;
use tokio::fs;
use uuid::Uuid;

use crate::{
    auth::AuthUser,
    error::AppError,
    models::{AnimeTheme, UserProfile},
    AppState,
};

pub async fn list_themes(State(state): State<AppState>) -> Result<Json<Vec<AnimeTheme>>, AppError> {
    let themes = sqlx::query_as::<_, AnimeTheme>(
        "SELECT id, name, tagline, primary_color, accent_color, surface_color, banner_gradient_start, banner_gradient_end, badge_label FROM anime_themes ORDER BY name",
    )
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(themes))
}

pub async fn get_profile(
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
    .fetch_one(&state.pool)
    .await?;
    Ok(Json(user))
}

#[derive(Deserialize)]
pub struct UpdateProfileRequest {
    pub display_name: Option<String>,
    pub bio: Option<String>,
    pub theme_id: Option<String>,
    pub accent_color: Option<String>,
    pub avatar_url: Option<String>,
    pub banner_url: Option<String>,
}

pub async fn update_profile(
    auth: AuthUser,
    State(state): State<AppState>,
    Json(req): Json<UpdateProfileRequest>,
) -> Result<Json<UserProfile>, AppError> {
    let trimmed_display_name = match req.display_name {
        Some(ref name) => {
            let trimmed = name.trim().to_string();
            if trimmed.is_empty() {
                return Err(AppError::BadRequest(
                    "Display name cannot be empty".to_string(),
                ));
            }
            Some(trimmed)
        }
        None => None,
    };

    if let Some(ref accent) = req.accent_color {
        let trimmed = accent.trim();
        let valid_hex = (trimmed.len() == 7 || trimmed.len() == 9)
            && trimmed.starts_with('#')
            && trimmed[1..].chars().all(|c| c.is_ascii_hexdigit());
        if !valid_hex {
            return Err(AppError::BadRequest(
                "accent_color must be a valid hex color like #7C3AED".to_string(),
            ));
        }
    }

    if let Some(ref theme_id) = req.theme_id {
        let exists: bool =
            sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM anime_themes WHERE id = $1)")
                .bind(theme_id)
                .fetch_one(&state.pool)
                .await?;
        if !exists {
            return Err(AppError::BadRequest(format!("Unknown theme_id: {theme_id}")));
        }
    }

    let updated = sqlx::query_as::<_, UserProfile>(
        r#"
        UPDATE users
        SET
            display_name = COALESCE($2, display_name),
            bio = COALESCE($3, bio),
            theme_id = COALESCE($4, theme_id),
            accent_color = COALESCE($5, accent_color),
            avatar_url = COALESCE($6, avatar_url),
            banner_url = COALESCE($7, banner_url),
            updated_at = NOW()
        WHERE id = $1
        RETURNING id, email, username, display_name, avatar_url, banner_url, theme_id, accent_color, bio, created_at
        "#,
    )
    .bind(auth.user_id)
    .bind(trimmed_display_name)
    .bind(req.bio)
    .bind(req.theme_id)
    .bind(req.accent_color)
    .bind(req.avatar_url)
    .bind(req.banner_url)
    .fetch_one(&state.pool)
    .await?;

    Ok(Json(updated))
}

pub async fn upload_avatar(
    auth: AuthUser,
    State(state): State<AppState>,
    mut multipart: Multipart,
) -> Result<Json<UserProfile>, AppError> {
    fs::create_dir_all(&state.config.upload_dir)
        .await
        .map_err(|e| AppError::Internal(format!("Failed to create upload dir: {e}")))?;

    let mut kind = "avatar".to_string();
    let mut saved_url: Option<String> = None;

    while let Some(field) = multipart
        .next_field()
        .await
        .map_err(|e| AppError::BadRequest(format!("Invalid multipart payload: {e}")))?
    {
        let name = field.name().unwrap_or("").to_string();
        if name == "kind" {
            if let Ok(val) = field.text().await {
                if val == "banner" {
                    kind = "banner".to_string();
                }
            }
            continue;
        }
        if name == "file" {
            let content_type = field.content_type().unwrap_or("image/png").to_string();
            let ext = match content_type.as_str() {
                "image/jpeg" | "image/jpg" => "jpg",
                "image/webp" => "webp",
                _ => "png",
            };
            let bytes = field
                .bytes()
                .await
                .map_err(|e| AppError::BadRequest(format!("Failed reading upload bytes: {e}")))?;
            if bytes.len() > 5 * 1024 * 1024 {
                return Err(AppError::BadRequest(
                    "Uploaded image must be under 5MB".to_string(),
                ));
            }
            let filename = format!("{}_{}_{}.{}", auth.user_id, kind, Uuid::new_v4(), ext);
            let full_path = PathBuf::from(&state.config.upload_dir).join(&filename);
            fs::write(&full_path, &bytes)
                .await
                .map_err(|e| AppError::Internal(format!("Failed writing file: {e}")))?;
            saved_url = Some(format!("/uploads/{filename}"));
        }
    }

    let url = saved_url.ok_or_else(|| AppError::BadRequest("No file field provided".to_string()))?;

    let updated = if kind == "banner" {
        sqlx::query_as::<_, UserProfile>(
            r#"
            UPDATE users SET banner_url = $2, updated_at = NOW()
            WHERE id = $1
            RETURNING id, email, username, display_name, avatar_url, banner_url, theme_id, accent_color, bio, created_at
            "#,
        )
        .bind(auth.user_id)
        .bind(&url)
        .fetch_one(&state.pool)
        .await?
    } else {
        sqlx::query_as::<_, UserProfile>(
            r#"
            UPDATE users SET avatar_url = $2, updated_at = NOW()
            WHERE id = $1
            RETURNING id, email, username, display_name, avatar_url, banner_url, theme_id, accent_color, bio, created_at
            "#,
        )
        .bind(auth.user_id)
        .bind(&url)
        .fetch_one(&state.pool)
        .await?
    };

    Ok(Json(updated))
}
