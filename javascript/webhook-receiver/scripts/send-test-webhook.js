// Sends signed test webhooks to the receiver.
// Usage:
//   node scripts/send-test-webhook.js                 one valid event
//   node scripts/send-test-webhook.js --duplicate     same event twice (idempotency)
//   node scripts/send-test-webhook.js --bad-signature wrong secret (expect 401)
//   node scripts/send-test-webhook.js --out-of-order  newer update first, older second
import crypto from 'node:crypto';
import { sign } from '../app.js';

const url = process.env.WEBHOOK_URL || 'http://localhost:3000/webhooks/orders';
const secret = process.env.WEBHOOK_SECRET || 'whsec_lab_secret';
const args = new Set(process.argv.slice(2));

function makeEvent(orderId, status, updatedAt) {
  return { id: `evt_${crypto.randomUUID()}`, type: 'order.updated', data: { order_id: orderId, status, updated_at: updatedAt } };
}

async function send(event, { useSecret = secret } = {}) {
  const body = JSON.stringify(event);
  const ts = Math.floor(Date.now() / 1000).toString();
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-lab-timestamp': ts, 'x-lab-signature': sign(body, useSecret, ts) },
    body,
  });
  console.log(res.status, await res.text(), '<-', event.id, event.data.status);
}

const now = Date.now();
if (args.has('--bad-signature')) {
  await send(makeEvent('ord_1', 'paid', new Date(now).toISOString()), { useSecret: 'wrong' });
} else if (args.has('--duplicate')) {
  const e = makeEvent('ord_2', 'paid', new Date(now).toISOString());
  await send(e);
  await send(e);
} else if (args.has('--out-of-order')) {
  await send(makeEvent('ord_3', 'refunded', new Date(now).toISOString()));
  await send(makeEvent('ord_3', 'paid', new Date(now - 60_000).toISOString()));
  console.log('Check http://localhost:3000/orders/ord_3: status should still be "refunded".');
} else {
  await send(makeEvent('ord_1', 'paid', new Date(now).toISOString()));
}
