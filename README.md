# Acquisitions API — Docker & Neon Setup

This project is an Express.js API using **Neon Serverless Postgres** (`@neondatabase/serverless` + Drizzle ORM). Docker is configured separately for **development** (using [Neon Local](https://neon.com/docs/local/neon-local) with ephemeral branches) and **production** (connecting directly to Neon Cloud).

## Prerequisites

- [Docker](https://docs.docker.com/get-docker/) and Docker Compose v2
- A [Neon](https://neon.tech/) account with:
  - `NEON_API_KEY`
  - `NEON_PROJECT_ID`
  - `PARENT_BRANCH_ID` (e.g. your `main` branch ID)

## Dev vs. Prod Overview

| Aspect | Development (`docker-compose.dev.yml`) | Production (`docker-compose.prod.yml`) |
| --- | --- | --- |
| Dockerfile target | `development` (`npm run dev`, hot reload) | `production` (`npm start`, non-root `node` user) |
| Env file | `.env.development` | `.env.production` (or injected host/CI secrets) |
| Database | `neondatabase/neon_local` proxy container | Managed Neon Cloud serverless DB (no proxy) |
| `DATABASE_URL` | `postgres://neon:npg@neon-local:5432/neondb?sslmode=require` | `postgres://<user>:<password>@<endpoint>.neon.tech/<dbname>?sslmode=require` |
| Branching | Ephemeral branch created on start, deleted on stop (`DELETE_BRANCH=true`) | Persistent production branch |
| `neonConfig` | Routes HTTP SQL queries to `http://neon-local:5432/sql` | Uses default Neon Cloud endpoints |

> Both `.env.development` and `.env.production` are ignored by `.gitignore` (`.env.*`). Never commit real credentials.

## How Environment Switching Works

In `src/config/database.js`:

```js
if (process.env.NODE_ENV === 'development') {
  neonConfig.fetchEndpoint =
    process.env.NEON_LOCAL_FETCH_ENDPOINT || 'http://neon-local:5432/sql';
  neonConfig.useSecureWebSocket = false;
  neonConfig.poolQueryViaFetch = true;
}

const sql = neon(process.env.DATABASE_URL);
```

- When `NODE_ENV=development` (set by `docker-compose.dev.yml` and `.env.development`), `@neondatabase/serverless` sends HTTP queries to the `neon-local` service inside the Docker Compose network.
- When `NODE_ENV=production` (set by `docker-compose.prod.yml` and `.env.production`), those local overrides are skipped and `DATABASE_URL` connects directly to your Neon Cloud endpoint.

## Development (Local with Neon Local)

1. Fill in your Neon credentials in `.env.development`:

   ```env
   NEON_API_KEY=your_neon_api_key_here
   NEON_PROJECT_ID=your_neon_project_id_here
   PARENT_BRANCH_ID=your_parent_branch_id_here
   DELETE_BRANCH=true

   DATABASE_URL=postgres://neon:npg@neon-local:5432/neondb?sslmode=require
   NEON_LOCAL_FETCH_ENDPOINT=http://neon-local:5432/sql
   JWT_SECRET=dev-jwt-secret-change-me
   ARCJET_KEY=your_arcjet_key_here
   ```

2. Start both the app and Neon Local:

   ```bash
   docker compose --env-file .env.development -f docker-compose.dev.yml up --build
   ```

   - Neon Local starts on port `5432` and automatically creates an ephemeral branch from `PARENT_BRANCH_ID`.
   - The app waits for `neon-local` to pass its health check, then starts on `http://localhost:3000` with live reload.

3. (Optional) Run Drizzle migrations against the running container:

   ```bash
   docker compose --env-file .env.development -f docker-compose.dev.yml exec app npm run db:migrate
   ```

4. Stop and clean up (deletes the ephemeral branch when `DELETE_BRANCH=true`):

   ```bash
   docker compose --env-file .env.development -f docker-compose.dev.yml down
   ```

## Production (Neon Cloud Serverless DB)

Production does **not** run a Neon Local container. The app container connects directly to your managed Neon Cloud database.

1. Populate `.env.production` (or inject these environment variables via your hosting platform / secret manager):

   ```env
   NODE_ENV=production
   PORT=3000
   LOG_LEVEL=info
   JWT_SECRET=<strong-random-secret>
   ARCJET_KEY=<your-production-arcjet-key>
   DATABASE_URL=postgres://<user>:<password>@<endpoint>.neon.tech/<dbname>?sslmode=require
   ```

2. Build and start the production container:

   ```bash
   docker compose --env-file .env.production -f docker-compose.prod.yml up --build -d
   ```

3. Verify health:

   ```bash
   curl http://localhost:3000/health
   ```

4. View logs or stop:

   ```bash
   docker compose -f docker-compose.prod.yml logs -f app
   docker compose -f docker-compose.prod.yml down
   ```

## Notes

- **Migrations in production:** Run `npm run db:migrate` from your CI/CD pipeline (or a one-off container) using the production `DATABASE_URL` before rolling out new application code.
- **Health checks:** The app exposes `GET /health` returning `{ status: "OK", timestamp, uptime }`, which is wired into both the `Dockerfile` and `docker-compose.prod.yml`.
- **Single compose file note:** Pass `--env-file` explicitly so Docker Compose substitutes `${NEON_API_KEY}`, `${DATABASE_URL}`, etc. from the matching environment file instead of a root `.env`.
