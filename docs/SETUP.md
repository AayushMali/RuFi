# RuFi — Local Setup & Run Instructions

## Prerequisites
- **PostgreSQL 16+** running locally
- **Rust** (`cargo`, `rustc`)
- **Flutter SDK** (`flutter`)

## 1. Database Setup

Start PostgreSQL and create the `rufi` database:
```bash
brew services start postgresql@16
createdb rufi
```

Copy `.env.example` to `backend/.env` and update `DATABASE_URL` and `JWT_SECRET`:
```bash
cp .env.example backend/.env
```

## 2. Run the Rust Backend

Migrations in `backend/migrations/` run automatically on startup.
```bash
cd backend
cargo test
cargo run
```
The API server listens on `http://127.0.0.1:8080/api/v1` (health check: `GET /api/v1/health`).

## 3. Run the Flutter Frontend

```bash
cd frontend
flutter pub get
flutter analyze
flutter run -d macos   # or -d chrome, or -d android
```

> **Note for Android Emulator:** The Flutter client automatically defaults to `http://10.0.2.2:8080/api/v1` on Android so it reaches your host machine's backend. You can also change the URL on the login screen.

## 4. Seed Demo Squad (Optional)
1. Register an account in the app.
2. On the **Home** screen, tap **Seed 8-Friend Demo**.
3. Demo accounts, bank accounts, and the demo squad are clearly tagged with `DEMO` (`is_demo = true`).
