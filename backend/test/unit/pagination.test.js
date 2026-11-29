const test = require('node:test');
const assert = require('node:assert/strict');
const { parsePaginationParams, buildPaginationMeta } = require('../../utils/pagination');
const paginationMiddleware = require('../../middleware/paginationMiddleware');

test('pagination: defaults to page 1, limit 20', () => {
    assert.deepEqual(parsePaginationParams({}), { page: 1, limit: 20, offset: 0 });
});

test('pagination: calculates offset from page and limit', () => {
    assert.deepEqual(parsePaginationParams({ page: '3', limit: '10' }), { page: 3, limit: 10, offset: 20 });
});

test('pagination: clamps bad values (page < 1, limit > 100, text)', () => {
    assert.deepEqual(parsePaginationParams({ page: '-5', limit: '500' }), { page: 1, limit: 100, offset: 0 });
    assert.deepEqual(parsePaginationParams({ page: 'abc', limit: 'xyz' }), { page: 1, limit: 20, offset: 0 });
});

test('pagination: builds metadata for the response', () => {
    assert.deepEqual(buildPaginationMeta(45, 2, 20),
        { total: 45, page: 2, limit: 20, totalPages: 3, hasNextPage: true, hasPrevPage: true });
    assert.equal(buildPaginationMeta(5, 1, 20).hasNextPage, false);
});

test('pagination middleware: puts parsed values on req.pagination', () => {
    const req = { query: { page: '2', limit: '5' } };
    let called = false;
    paginationMiddleware(req, {}, () => { called = true; });
    assert.ok(called);
    assert.deepEqual(req.pagination, { page: 2, limit: 5, offset: 5 });
});
