require('dotenv').config();
const express = require('express');
const cors = require('cors');
const path = require('path');

const migrate = require('./db/migrate');
const seed = require('./db/seed');

const authRoutes = require('./routes/auth');
const plotRoutes = require('./routes/plots');
const customerRoutes = require('./routes/customers');
const saleRoutes = require('./routes/sales');
const paymentRoutes = require('./routes/payments');
const transferRoutes = require('./routes/transfers');
const dashboardRoutes = require('./routes/dashboard');
const verifyRoutes = require('./routes/verify');
const mapRoutes = require('./routes/map');
const reportRoutes = require('./routes/reports');
const auditLogRoutes = require('./routes/auditLogRoute');

const app = express();
app.use(cors());
app.use(express.json({ limit: '2mb' }));

// -------- Static frontend (public + admin HTML live here) -----------------
app.use(express.static(path.join(__dirname, 'public')));

// -------- API routes --------------------------------------------------------
app.use('/api/auth', authRoutes);
app.use('/api/plots', plotRoutes);
app.use('/api/customers', customerRoutes);
app.use('/api/sales', saleRoutes);
app.use('/api/payments', paymentRoutes);
app.use('/api/transfers', transferRoutes);
app.use('/api/dashboard', dashboardRoutes);
app.use('/api/verify', verifyRoutes);
app.use('/api/map', mapRoutes);
app.use('/api/reports', reportRoutes);
app.use('/api/audit-logs', auditLogRoutes);

app.get('/api/health', (req, res) => res.json({ ok: true, time: new Date().toISOString() }));

// Friendly fallback for the admin SPA route
app.get('/admin', (req, res) => res.sendFile(path.join(__dirname, 'public', 'admin.html')));

// Generic error handler
app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ error: 'Internal server error' });
});

const PORT = process.env.PORT || 3000;

async function start() {
  try {
    await migrate();
    if (process.env.AUTO_SEED !== 'false') {
      await seed();
    }
  } catch (e) {
    console.error('Startup migration/seed failed — server will still start, fix DATABASE_URL and redeploy:', e.message);
  }
  app.listen(PORT, () => console.log(`Kehkashan City server listening on port ${PORT}`));
}

start();
