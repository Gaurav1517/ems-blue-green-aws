const express = require('express');
const app = express();
const helmet = require('helmet');
const cors = require('cors');
const path = require('path');

// route imports
const authRoutes = require('./route/authRoutes');
const employeeRoutes = require('./route/employeeRoutes');
const departmentRoutes = require('./route/departmentRoutes');
const attendanceRoutes = require('./route/attendanceRoutes');
const leaveRoutes = require('./route/leaveRoutes');
const leaveTypeRoutes = require('./route/leaveTypeRoutes');
const payrollRoutes = require('./route/payrollRoutes');
const performanceRoutes = require('./route/performanceRoutes');
const reportRoutes = require('./route/reportRoutes');
const uploadRoutes = require('./route/uploadRoutes');

// middleware imports
const passport = require('./config/passport');
const { rateLimiter, authRateLimiter } = require('./middleware/rateLimiterMiddleware');
const errorHandleMiddleware = require('./middleware/errorHandleMiddleware');

// Number of proxies in front of the app, so req.ip is the real client (rate limiting, logs).
// AWS: CloudFront -> ALB = 2, local nginx = 1, direct = 0.
app.set('trust proxy', Number(process.env.TRUST_PROXY || 0));

// body parser
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// one JSON line per request (CloudWatch Logs Insights friendly); successful health checks are skipped
app.use((req, res, next) => {
    const start = process.hrtime.bigint();
    res.on('finish', () => {
        if (req.path === '/api/health' && res.statusCode === 200) return;
        console.log(JSON.stringify({
            type: 'access', method: req.method, path: req.path, status: res.statusCode,
            latency_ms: Number((process.hrtime.bigint() - start) / 1000000n), ip: req.ip,
            version: process.env.APP_VERSION || 'v1',
        }));
    });
    next();
});

// health check — used by the ALB target group (checks DB connectivity too).
// Registered before the rate limiter so load balancer checks never count against it.
app.get('/api/health', async(req, res) => {
    const { sequelize } = require('./model');
    try {
        await sequelize.authenticate();
        res.json({ status: 'ok', version: process.env.APP_VERSION || 'v1', db: 'up' });
    } catch (err) {
        res.status(503).json({ status: 'error', version: process.env.APP_VERSION || 'v1', db: 'down' });
    }
});

// security + middleware order
app.use(helmet());
app.use(cors({
    origin: process.env.CLIENT_URL || 'http://localhost:5173',
    credentials: true
}));
app.use(rateLimiter); // global
app.use(passport.initialize());

// routes
app.use('/api/auth', authRateLimiter, authRoutes);
app.use('/api/employees', employeeRoutes);
app.use('/api/departments', departmentRoutes);
app.use('/api/attendance', attendanceRoutes);
app.use('/api/leaves', leaveRoutes);
app.use('/api/leave-types', leaveTypeRoutes);
app.use('/api/payroll', payrollRoutes);
app.use('/api/performance', performanceRoutes);
app.use('/api/reports', reportRoutes);
app.use('/api/uploads', uploadRoutes);

//express static middleware
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));

// error handler 
app.use(errorHandleMiddleware);


module.exports = app;