import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
const paths = ['orders','refunds','receipts'].map((f) => `examples/synthetic/${f}.csv`);
const args = process.argv[2];
if (!args) throw new Error('Pass path to packaged .cjs entry point');
const invoke = (p = paths) => spawnSync(process.execPath, [args, ...p], {encoding: 'utf8'});
const r = invoke();
assert.equal(r.status, 0, r.stderr);
assert.equal(r.stderr, '');
const report = JSON.parse(r.stdout);
assert.equal(invoke().stdout, r.stdout, 'output is deterministic');
assert.deepEqual(report.rows.map((row) => [row.order_id, row.status, row.difference_cents]), [
  ['O-001', 'balanced', 0],
  ['O-002', 'short', -500],
  ['O-003', 'over', 100],
  ['O-004', 'needs_review', -500],
]);
assert.deepEqual(report.rows[0].receipt_rows, [2,3,4]);
const issue = (code) => report.issues.find((item) => item.code === code);
assert.deepEqual(issue('exact_duplicate').rows, [3,4]);
assert.deepEqual(issue('conflicting_duplicate').rows, [4,5]);
assert.deepEqual(issue('orphan_receipt').order_ids, ['MISSING']);
assert.equal(invoke(['no-such-orders.csv', ...paths.slice(1)]).status, 2);
console.log('packaged CLI synthetic smoke passed');
