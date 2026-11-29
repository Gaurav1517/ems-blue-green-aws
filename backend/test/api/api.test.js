// API tests: the real Express app against a real MySQL database (a service container in CI).
// Needs DB_* env vars, JWT_SECRET and a database seeded with `node seed.js` using SEED_PASSWORD.
// Run: npm run test:api
const test = require('node:test');
const assert = require('node:assert/strict');

const app = require('../../app');
const { sequelize } = require('../../model');

const PASSWORD = process.env.SEED_PASSWORD;
let server;
let baseUrl;

test.before(async() => {
    assert.ok(PASSWORD, 'SEED_PASSWORD must be set (same value used for node seed.js)');
    server = app.listen(0);
    await new Promise((resolve) => server.once('listening', resolve));
    baseUrl = `http://127.0.0.1:${server.address().port}`;
});

test.after(async() => {
    await new Promise((resolve) => server.close(resolve));
    await sequelize.close();
});

const api = async(method, path, { token, body } = {}) => {
    const res = await fetch(baseUrl + path, {
        method,
        headers: {
            'Content-Type': 'application/json',
            ...(token && { Authorization: `Bearer ${token}` }),
        },
        body: body && JSON.stringify(body),
    });
    return { status: res.status, headers: res.headers, body: await res.json().catch(() => null) };
};

const login = async(email) => {
    const res = await api('POST', '/api/auth/login', { body: { email, password: PASSWORD } });
    assert.equal(res.status, 200, `login ${email}`);
    return res.body;
};

test('GET /api/health -> 200 with db up (what the ALB health check calls)', async() => {
    const res = await api('GET', '/api/health');
    assert.equal(res.status, 200);
    assert.equal(res.body.status, 'ok');
    assert.equal(res.body.db, 'up');
});

test('security headers from helmet are set', async() => {
    const res = await api('GET', '/api/employees');
    assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
    assert.ok(!res.headers.get('x-powered-by'), 'X-Powered-By must be hidden');
});

test('protected route without a token -> 401', async() => {
    assert.equal((await api('GET', '/api/employees')).status, 401);
});

test('protected route with a fake token -> 401', async() => {
    assert.equal((await api('GET', '/api/employees', { token: 'abc.def.ghi' })).status, 401);
});

test('login with an invalid email -> 422 validation error', async() => {
    const res = await api('POST', '/api/auth/login', { body: { email: 'nope', password: 'x' } });
    assert.equal(res.status, 422);
});

test('login with the wrong password -> 401', async() => {
    const res = await api('POST', '/api/auth/login', { body: { email: 'admin@ems.local', password: 'wrong-password-1' } });
    assert.equal(res.status, 401);
});

test('admin: login returns a token, never the password, and can list employees', async() => {
    const { token, data } = await login('admin@ems.local');
    assert.ok(token);
    assert.equal(data.role, 'admin');
    assert.equal(data.password, undefined);

    const res = await api('GET', '/api/employees', { token });
    assert.equal(res.status, 200);
    assert.ok(!JSON.stringify(res.body).includes('$2b$'), 'password hashes must not be returned');
});

test('employee: can read own profile but not the employee list (403)', async() => {
    const { token } = await login('employee@ems.local');
    assert.equal((await api('GET', '/api/employees/me', { token })).status, 200);
    assert.equal((await api('GET', '/api/employees', { token })).status, 403);
});

test('unknown route -> 404', async() => {
    assert.equal((await api('GET', '/api/does-not-exist')).status, 404);
});
