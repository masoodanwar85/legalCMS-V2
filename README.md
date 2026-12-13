# LegalCMS

A multi-tenant legal practice management system. Each law firm manages its own
clients, matters, documents, calendar and billing from one shared platform.

- **API:** ColdBox 8 on Adobe ColdFusion 2025, MySQL 8, versioned REST at `/api/v1`
- **Front end:** Vue 3 + Vite + TypeScript + PrimeVue, in [`web/`](web/)

## Running locally

```bash
docker compose -f docker/docker-compose.yml up -d   # MySQL 8 on port 4306
box install
box server start                                    # API on http://127.0.0.1:8500

cd web
npm install
npm run dev                                         # UI on http://localhost:5173
```

Check the API with `GET /api/v1/health`. The dashboard shows its status.

## Where to look

| | |
| --- | --- |
| [AGENTS.md](AGENTS.md) | Rules, commands and CFML traps for anyone changing the code |
| [docs/architecture/overview.md](docs/architecture/overview.md) | Stack, tenancy, auth and module decisions, and the delivery groups |
