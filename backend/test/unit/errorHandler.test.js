const test = require('node:test');
const assert = require('node:assert/strict');
const { AppError, globalErrorHandler } = require('../../utils/errorHandler');

// minimal fake of the Express "res" object
const fakeRes = () => {
    const res = { statusCode: null, body: null };
    res.status = (code) => { res.statusCode = code; return res; };
    res.json = (body) => { res.body = body; return res; };
    return res;
};

test('AppError keeps message and status code and is operational', () => {
    const err = new AppError('Not found', 404);
    assert.equal(err.message, 'Not found');
    assert.equal(err.statusCode, 404);
    assert.equal(err.isOperational, true);
});

test('error handler (production): sends operational errors to the client', () => {
    process.env.NODE_ENV = 'production';
    const res = fakeRes();
    globalErrorHandler(new AppError('Bad input', 400), {}, res, () => {});
    assert.equal(res.statusCode, 400);
    assert.deepEqual(res.body, { status: 'error', message: 'Bad input' });
});

test('error handler (production): hides details of unexpected errors', (t) => {
    process.env.NODE_ENV = 'production';
    t.mock.method(console, 'error', () => {}); // keep test output clean
    const res = fakeRes();
    globalErrorHandler(new Error('DB password is wrong'), {}, res, () => {});
    assert.equal(res.statusCode, 500);
    assert.equal(res.body.message, 'Something went wrong');
    assert.ok(!JSON.stringify(res.body).includes('password'));
});

test('error handler: invalid or expired JWT -> 401', () => {
    process.env.NODE_ENV = 'production';
    for (const name of ['JsonWebTokenError', 'TokenExpiredError']) {
        const err = new Error('jwt');
        err.name = name;
        const res = fakeRes();
        globalErrorHandler(err, {}, res, () => {});
        assert.equal(res.statusCode, 401, name);
    }
});

test('error handler (development): returns the stack for debugging', () => {
    process.env.NODE_ENV = 'development';
    const res = fakeRes();
    globalErrorHandler(new AppError('Oops', 418), {}, res, () => {});
    assert.equal(res.statusCode, 418);
    assert.equal(res.body.message, 'Oops');
    process.env.NODE_ENV = 'test';
});
