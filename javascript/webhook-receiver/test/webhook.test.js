import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { createApp, sign, verifySignature } from '../app.js';

const SECRET = 'test_secret';
const quiet = { info() {}, warn() {} };
let server, base;

before(async () => {
  server = createApp({ secret: SECRET, log: quiet }).listen(0);
  await new Promise((r) => server.once('listening', r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

const now = () => Math.floor(Date.now() / 1000).toString();

async function post(event, { secret = SECRET, ts = now(), rawOverride } = {}) {
  const body = rawOverride ?? JSON.stringify(event);
  return fetch(`${base}/webhooks/orders`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-lab-timestamp': ts, 'x-lab-signature': sign(body, secret, ts) },
    body,
  });
}

const evt = (id, orderId, status, updatedAt) => ({ id, type: 'order.updated', data: { order_id: orderId, status, updated_at: updatedAt } });
const tick = () => new Promise((r) => setImmediate(r));

test('verifySignature rejects tampered body', () => {
  const ts = now();
  const sig = sign('{"a":1}', SECRET, ts);
  assert.equal(verifySignature('{"a":2}', SECRET, ts, sig).ok, false);
  assert.equal(verifySignature('{"a":1}', SECRET, ts, sig).ok, true);
});

test('accepts a correctly signed event', async () => {
  const res = await post(evt('e1', 'o1', 'paid', '2026-12-18T10:00:00Z'));
  assert.equal(res.status, 202);
});

test('rejects a wrong secret with 401', async () => {
  const res = await post(evt('e2', 'o2', 'paid', '2026-12-18T10:00:00Z'), { secret: 'nope' });
  assert.equal(res.status, 401);
});

test('rejects a stale timestamp (replay protection)', async () => {
  const old = (Math.floor(Date.now() / 1000) - 3600).toString();
  const res = await post(evt('e3', 'o3', 'paid', '2026-12-18T10:00:00Z'), { ts: old });
  assert.equal(res.status, 401);
});

test('duplicate event id is acknowledged but not reprocessed', async () => {
  const e = evt('e4', 'o4', 'paid', '2026-12-18T10:00:00Z');
  assert.equal((await post(e)).status, 202);
  assert.equal((await post(e)).status, 200);
  const stats = await (await fetch(`${base}/stats`)).json();
  assert.ok(stats.duplicates >= 1);
});

test('older update arriving late does not overwrite newer state', async () => {
  await post(evt('e5', 'o5', 'refunded', '2026-12-18T11:00:00Z'));
  await post(evt('e6', 'o5', 'paid', '2026-12-18T10:00:00Z'));
  await tick();
  const order = await (await fetch(`${base}/orders/o5`)).json();
  assert.equal(order.data.status, 'refunded');
});

test('invalid JSON with a valid signature returns 400', async () => {
  const res = await post(null, { rawOverride: '{not json' });
  assert.equal(res.status, 400);
});
