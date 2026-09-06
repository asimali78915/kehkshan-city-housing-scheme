# Kehkashan City Housing Scheme — Property Management & Plot Verification System

A complete full-stack web application for Adil Developer (Pvt.) Ltd.'s Kehkashan
City Housing Scheme (Bucheki Road, District Nankana Sahib). Built from, and
validated against, the official LOP (Layout Plan) table you supplied — no
plot dimension, quantity, or area anywhere in this system is invented.

## What's included

```
kehkashan-city/
├── database.sql          # Full PostgreSQL schema (DDL only) — "the database file"
├── db/
│   ├── pool.js            # Postgres connection pool
│   ├── migrate.js         # Applies database.sql (idempotent, runs on every boot)
│   └── seed.js            # Populates official LOP data — blocks, plot types,
│                           #   all 350 residential + 47 commercial/special plots,
│                           #   facilities, land-use stats, default admin user,
│                           #   and a QR verification token for every plot
├── routes/                # Express API route handlers (auth, plots, customers,
│                           #   sales, payments, transfers, dashboard, verify,
│                           #   map, reports, audit log)
├── server.js               # Main Express app — wires routes + serves frontend
├── public/
│   ├── index.html          # Public website — "the html file": hero, live plot
│   │                        #   register, interactive KMZ-based scheme map,
│   │                        #   plot verification tool, facilities, contact
│   ├── admin.html           # Admin Portal SPA — dashboard, plot management,
│   │                        #   customers, sales/allotment, payments, transfers,
│   │                        #   reports (CSV export), audit log, user management
│   └── assets/lop-map.jpg   # Official LOP image, extracted from your Kehakshan.kmz
├── package.json
├── railway.json / Procfile  # Railway deployment config
└── .env.example
```

The **database** (schema + seed data) and the **frontend** (index.html /
admin.html) are kept in completely separate files, as requested. `server.js`
is the thin layer that connects the two — Railway needs a running Node
process to serve dynamic data, so a pure "2-file" static site isn't possible
for a system with a real database, admin login, and audit logging.

## What has been tested (in this environment, against a real Postgres 16 instance)

- ✅ `database.sql` applies cleanly and is safe to re-run
- ✅ `db/seed.js` populates all reference data and **validates exactly** against
  your official LOP figures: Block A = 67, Block B = 117, Block C = 166,
  Grand Total = 350 residential plots
- ✅ Block A commercial plots C/1–C/34 generated with the correct
  20×95 / 20×40 / 24×40 ft categories, and C/34 (Society Office) is locked
  out of the saleable inventory
- ✅ Seed script is idempotent — re-running it does not duplicate data
- ✅ Login → create customer → create sale → record payment → dashboard
  totals, tested end-to-end (outstanding balance calculated correctly)
- ✅ Public plot listing/filtering API
- ✅ Plot verification (QR token and manual block+plot+code lookup) —
  confirmed it returns only masked/public-safe data (first name only, no
  CNIC/mobile/address/payments) and correctly rejects wrong codes
- ✅ KMZ map-overlay data endpoint returns the exact bounds/rotation from
  your uploaded `Kehakshan.kmz`
- ⚠️ The two HTML pages could not be visually screenshotted in this sandbox
  (no internet access for a browser engine), but all API calls they make
  have been verified working, and the files are served correctly (HTTP 200)
  by the live server. Please click through both pages after deployment and
  message me if anything visual needs adjusting — that's easy to fix.

## Local setup

```bash
npm install
cp .env.example .env       # fill in DATABASE_URL for your local/dev Postgres
npm run migrate            # applies database.sql
npm run seed                # populates official LOP data + default admin user
npm start                   # http://localhost:3000  (admin: /admin.html)
```

Default admin login: `admin` / `ChangeMe@2026` (or whatever you set in
`SEED_ADMIN_USERNAME` / `SEED_ADMIN_PASSWORD`). **Change this password on
first login** — use the "Change Password" flow via the `/api/auth/change-password`
endpoint (a settings screen can be added easily if you'd like one in the UI).

## Deploying to Railway

1. **Push this project to a GitHub repo** (Railway deploys from Git).
2. In Railway: **New Project → Deploy from GitHub repo**, select this repo.
3. **Add a PostgreSQL plugin** to the project (Railway → New → Database →
   PostgreSQL). Railway automatically injects `DATABASE_URL` into your app's
   environment — you don't need to set it manually.
4. Set these environment variables on the app service (Railway → Variables):
   - `JWT_SECRET` — any long random string (e.g. generate with
     `openssl rand -hex 32`)
   - `SEED_ADMIN_USERNAME` — your preferred admin username (optional, default `admin`)
   - `SEED_ADMIN_PASSWORD` — your preferred admin password (optional, default `ChangeMe@2026`)
5. Deploy. On first boot, `server.js` automatically runs `database.sql`
   (creates all tables) and then seeds the official LOP data — you'll see
   this in the Railway deploy logs, including the validation lines
   confirming 67/117/166/350.
6. **Connect your domain**: Railway → your service → Settings → Networking →
   Custom Domain, then add the CNAME record it gives you at your domain
   registrar.
7. Visit `https://your-domain/` for the public site and
   `https://your-domain/admin.html` for the admin portal.

If you ever need to re-run the schema or seed manually against the Railway
database, use Railway's `railway run` CLI:
```bash
railway run npm run migrate
railway run npm run seed
```

## Important notes on data accuracy

- **Residential plot numbering**: the LOP table confirms exact counts per
  block and category (e.g. Block A has 14 plots of 12-Marla), but individual
  plot numbers are not reliably legible from the scanned map image at a
  per-plot level. Each residential plot record is created with the *correct,
  confirmed size* but a placeholder plot number, flagged
  `plot_number_status = PENDING_ADMIN_NUMBERING`. Use **Admin Portal → Plot
  Management → Edit** to rename each plot to its true number once you've
  cross-checked it against the LOP map — the size/dimension data is already
  correct and does not need to change.
- **Block B commercial plots**: the LOP confirms 10 plots exist and gives two
  reference measurements (42.6×23 ft and 24×46 ft) but does not state which
  plot gets which size. These 10 are seeded with
  `measurement_status = PENDING_CONFIRMATION` for the same reason — confirm
  and edit them once you've matched them against the map.
- Nothing else was estimated. All other dimensions, counts, and land-use
  figures are stored exactly as given in your LOP table.

## Extending this later

- **QR code images**: verification tokens are already generated and stored
  (`verification_tokens` table); rendering them as scannable QR images (e.g.
  with the `qrcode` npm package) on a printable allotment-letter PDF is a
  straightforward next step — say the word and I'll add it.
- **Per-plot map polygons**: `plots.polygon_geojson` is ready to hold each
  plot's exact boundary once you (or a surveyor) digitize them from the LOP;
  the map can then highlight individual plots on click instead of only
  showing the flat LOP image.
- **Document uploads**: the `documents` table is ready; wiring up file
  storage (e.g. to Railway volumes or S3) for CNIC copies/agreements is
  a small addition.
