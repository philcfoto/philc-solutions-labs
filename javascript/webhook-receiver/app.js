// Week 8: webhook receiver.
// Reliability rules implemented here (and worth explaining in interview):
//  1. Verify the HMAC signature against the RAW body, before JSON parsing.
//  2. Compare signatures in constant time (timingSafeEqual).
//  3. Reject stale timestamps to stop replay attacks.
//  4. Respond 2xx fast; do the work asynchronously.
//  5. Be idempotent: providers retry, so the same event id can arrive twice.
//  6. Handle out-of-order delivery: never let an older update overwrite a newer one.
import crypto from 'node:crypto';
import express from 'express';

const MAX_SKEW_SECONDS = 300;

export function sign(rawBody, secret, timestamp) {
  return crypto.createHmac('sha256', secret).update(`${timestamp}.${rawBody}`).digest('hex');
}

export function verifySignature(rawBody, secret, timestamp, signature) {
  if (!signature || !timestamp) return { ok: false, reason: 'missing signature headers' };
  const age = Math.abs(Date.now() / 1000 - Number(timestamp));
  if (!Number.isFinite(age) || age > MAX_SKEW_SECONDS) return { ok: false, reason: 'timestamp outside tolerance' };

  const expected = Buffer.from(sign(rawBody, secret, timestamp), 'hex');
  const given = Buffer.from(String(signature), 'hex');
  if (expected.length !== given.length) return { ok: false, reason: 'signature length mismatch' };
  return crypto.timingSafeEqual(expected, given) ? { ok: true } : { ok: false, reason: 'signature mismatch' };
}

export function createApp({ secret, log = console } = {}) {
  if (!secret) throw new Error('WEBHOOK_SECRET is required');

  const seenEventIds = new Set();            // idempotency store (use Redis/DB in production)
  const latestByResource = new Map();        // resource id -> { updatedAt, data }
  const stats = { received: 0, duplicates: 0, rejected: 0, staleIgnored: 0, processed: 0 };

  const app = express();

  // express.raw keeps the body as a Buffer so the signature is computed on the exact bytes sent
  app.post('/webhooks/orders', express.raw({ type: 'application/json', limit: '1mb' }), (req, res) => {
    stats.received += 1;
    const raw = req.body instanceof Buffer ? req.body.toString('utf8') : '';
    const check = verifySignature(raw, secret, req.get('x-lab-timestamp'), req.get('x-lab-signature'));
    if (!check.ok) {
      stats.rejected += 1;
      log.warn?.(`[webhook] rejected: ${check.reason}`);
      return res.status(401).json({ error: check.reason });
    }

    let event;
    try {
      event = JSON.parse(raw);
    } catch {
      stats.rejected += 1;
      return res.status(400).json({ error: 'invalid JSON' });
    }
    if (!event.id || !event.data?.order_id || !event.data?.updated_at) {
      stats.rejected += 1;
      return res.status(422).json({ error: 'missing id, data.order_id or data.updated_at' });
    }

    if (seenEventIds.has(event.id)) {
      stats.duplicates += 1;
      return res.status(200).json({ status: 'duplicate ignored' });   // 200 so the provider stops retrying
    }
    seenEventIds.add(event.id);

    res.status(202).json({ status: 'accepted' });   // acknowledge first...
    setImmediate(() => handleEvent(event));             // ...then do the work
  });

  function handleEvent(event) {
    const { order_id: orderId, updated_at: updatedAt } = event.data;
    const current = latestByResource.get(orderId);
    if (current && new Date(current.updatedAt) >= new Date(updatedAt)) {
      stats.staleIgnored += 1;
      log.info?.(`[webhook] stale update ignored for ${orderId}`);
      return;
    }
    latestByResource.set(orderId, { updatedAt, data: event.data });
    stats.processed += 1;
    log.info?.(`[webhook] processed ${event.type} ${orderId} status=${event.data.status}`);
  }

  app.get('/health', (_req, res) => res.json({ status: 'ok' }));
  app.get('/stats', (_req, res) => res.json(stats));
  app.get('/orders/:id', (req, res) => {
    const order = latestByResource.get(req.params.id);
    return order ? res.json(order) : res.status(404).json({ error: 'not found' });
  });

  return app;
}
