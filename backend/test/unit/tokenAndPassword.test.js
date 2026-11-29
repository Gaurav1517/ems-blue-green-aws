const test = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'unit-test-secret';
process.env.JWT_EXPIRES_IN = '1h';
const { generateToken, verifyToken } = require('../../utils/tokenHelper');
const { hashPassword, comparePassword, generateTemporaryPassword } = require('../../utils/passwordHelper');

test('JWT: a generated token verifies and carries the payload', () => {
    const decoded = verifyToken(generateToken({ id: 7, role: 'hr' }));
    assert.equal(decoded.id, 7);
    assert.equal(decoded.role, 'hr');
    assert.ok(decoded.exp > decoded.iat);
});

test('JWT: a token signed with another secret is rejected', () => {
    const forged = jwt.sign({ id: 1, role: 'admin' }, 'attacker-secret');
    assert.throws(() => verifyToken(forged), { name: 'JsonWebTokenError' });
});

test('JWT: a token with an edited payload (employee -> admin) is rejected', () => {
    const [header, , signature] = generateToken({ id: 7, role: 'employee' }).split('.');
    const payload = Buffer.from(JSON.stringify({ id: 7, role: 'admin' })).toString('base64url');
    assert.throws(() => verifyToken([header, payload, signature].join('.')));
});

test('password: bcrypt hash matches only the right password', async() => {
    const hash = await hashPassword('Correct-Horse-9');
    assert.notEqual(hash, 'Correct-Horse-9');
    assert.equal(await comparePassword('Correct-Horse-9', hash), true);
    assert.equal(await comparePassword('wrong-password', hash), false);
});

test('password: temporary password is 8 characters', () => {
    assert.equal(generateTemporaryPassword().length, 8);
});
