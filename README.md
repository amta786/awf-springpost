# AWF Spring Boot PostgreSQL Backend

Upgraded REST API backend based on `amta786/awf-springpost`, built with **Java 21**, **Spring Boot 3.5.16**, **Spring Data JPA**, **Spring Security**, **PostgreSQL (Neon)**, and **Vercel Container Runtime (`Dockerfile.vercel`)**.

## Schema & Endpoints

Matches the exact PostgreSQL tables shared with the main storefront (`users`, `products`, `product_media`, `orders`, `payments`):

- `GET /api/v1/health` — Public service and database health check
- `GET /api/v1/stats` — Record counts (protected)
- `POST /api/v1/auth/register` — Create user with BCrypt password hashing (protected)
- `POST /api/v1/auth/verify` — Verify email/password with BCrypt and automatic legacy-hash upgrade (protected)
- `GET / POST / PUT / DELETE /api/v1/users/**` — User management (protected, never returns passwords)
- `GET / POST / PUT / DELETE /api/v1/products/**` — Product catalog CRUD (protected)
- `GET / POST / DELETE /api/v1/product-media/**` — Product media CRUD (protected)
- `GET / POST / PUT / DELETE /api/v1/orders/**` — Order CRUD (protected)
- `GET / POST / PUT /api/v1/payments/**` — Payment records CRUD (protected)

All protected routes require `Authorization: Bearer <SPRING_BACKEND_API_KEY>` (or `X-API-Key`).

## Deploy to Vercel (Container Runtime)

1. Either push the contents of `spring-backend/` to `https://github.com/amta786/awf-springpost`, **or** import this repository into a separate Vercel project with **Root Directory** set to `spring-backend`.
2. Vercel automatically detects `Dockerfile.vercel` and builds the Java 21 container.
3. Add these **Environment Variables** in the Spring Boot Vercel project:
   - `DATABASE_URL` — your Neon PostgreSQL connection string (`postgresql://...`)
   - `SPRING_BACKEND_API_KEY` — a strong random secret (e.g. `openssl rand -hex 32`)
   - `CORS_ALLOWED_ORIGINS` — optional comma-separated origins (leave empty when called server-to-server)
4. In your main storefront project (AI Studio Secrets and/or Vercel Environment Variables), set:
   - `SPRING_BACKEND_URL=https://awf-springpost.vercel.app` (your deployed Spring Boot URL)
   - `SPRING_BACKEND_API_KEY` — the exact same secret from step 3
