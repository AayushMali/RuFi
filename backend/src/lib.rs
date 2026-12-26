pub mod auth;
pub mod config;
pub mod error;
pub mod models;
pub mod routes;
pub mod services;

use axum::Router;
use sqlx::PgPool;
use tower_http::{
    cors::{Any, CorsLayer},
    services::ServeDir,
    trace::TraceLayer,
};

use crate::config::AppConfig;

#[derive(Clone)]
pub struct AppState {
    pub pool: PgPool,
    pub config: AppConfig,
}

pub fn build_app(state: AppState) -> Router {
    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(Any)
        .allow_headers(Any);

    let upload_dir = state.config.upload_dir.clone();
    let web_dir = std::env::var("WEB_DIR").unwrap_or_else(|_| "../frontend/build/web".to_string());
    Router::new()
        .nest("/api/v1", routes::api_router())
        .nest_service("/uploads", ServeDir::new(upload_dir))
        .fallback_service(ServeDir::new(web_dir))
        .layer(cors)
        .layer(TraceLayer::new_for_http())
        .with_state(state)
}
