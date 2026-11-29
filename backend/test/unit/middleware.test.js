const test = require('node:test');
const assert = require('node:assert/strict');
const roleMiddleware = require('../../middleware/roleMiddleware');
const validationMiddleware = require('../../middleware/validationMiddleware');
const { validateLogin } = require('../../utils/validationHelper');

// runs a middleware and returns what it passed to next() (undefined = request allowed)
const run = (middleware, req) => {
    let result = 'next() not called';
    middleware(req, {}, (err) => { result = err; });
    return result;
};

test('role middleware: allows a permitted role', () => {
    assert.equal(run(roleMiddleware('admin', 'hr'), { employee: { role: 'hr' } }), undefined);
});

test('role middleware: blocks other roles with 403', () => {
    assert.equal(run(roleMiddleware('admin'), { employee: { role: 'employee' } }).statusCode, 403);
});

test('role middleware: no logged-in employee -> 401', () => {
    assert.equal(run(roleMiddleware('admin'), {}).statusCode, 401);
});

// express-validator rules can run directly on a fake request
const validate = async(body) => {
    const req = { body };
    for (const rule of validateLogin) await rule.run(req);
    return run(validationMiddleware, req);
};

test('login validation: a valid email and password pass', async() => {
    assert.equal(await validate({ email: 'admin@ems.local', password: 'x' }), undefined);
});

test('login validation: bad email and empty password -> 422 with both messages', async() => {
    const err = await validate({ email: 'not-an-email', password: '' });
    assert.equal(err.statusCode, 422);
    assert.match(err.message, /valid email/);
    assert.match(err.message, /Password is required/);
});
