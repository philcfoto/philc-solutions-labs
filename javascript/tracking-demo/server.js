// Week 9: server-side Meta Conversions API (CAPI) for the browser Pixel demo.
// The browser fires the Pixel AND posts the same event here with the same event_id,
// so Meta can deduplicate the pair. DRY_RUN=true (default) logs the payload only.
import crypto from 'node:crypto';
import express from 'express';

const {
  META_PIXEL_ID = '',
  META_ACCESS_TOKEN = '',
  META_TEST_EVENT_CODE = '',
  META_API_VERSION = 'v21.0', // check Meta's changelog for the current Graph API version
  DRY_RUN = 'true',
  PORT = '4000',
} = process.env;

const sha256 = (v) => crypto.createHash('sha256').update(String(v).trim().toLowerCase()).digest('hex');

const app = express();
app.use(express.json());
app.use(express.static(new URL('./public', import.meta.url).pathname));

app.get('/config.js', (_req, res) => {
  res.type('application/javascript').send(`window.LAB_CONFIG = ${JSON.stringify({ pixelId: META_PIXEL_ID })};`);
});

app.post('/api/purchase', async (req, res) => {
  const { event_id, value, currency = 'GBP', email, event_source_url } = req.body || {};
  if (!event_id || typeof value !== 'number') {
    return res.status(400).json({ error: 'event_id and numeric value are required' });
  }

  const payload = {
    data: [
      {
        event_name: 'Purchase',
        event_time: Math.floor(Date.now() / 1000),
        event_id, // MUST match the Pixel's eventID for deduplication
        action_source: 'website',
        event_source_url,
        user_data: {
          em: email ? [sha256(email)] : undefined, // PII is hashed, never sent raw
          client_ip_address: req.ip,
          client_user_agent: req.get('user-agent'),
          fbp: req.body.fbp, // _fbp cookie improves match quality
        },
        custom_data: { value, currency },
      },
    ],
    ...(META_TEST_EVENT_CODE ? { test_event_code: META_TEST_EVENT_CODE } : {}),
  };

  if (DRY_RUN === 'true' || !META_PIXEL_ID || !META_ACCESS_TOKEN) {
    console.log('[CAPI dry run]', JSON.stringify(payload, null, 2));
    return res.json({ dry_run: true, payload });
  }

  try {
    const url = `https://graph.facebook.com/${META_API_VERSION}/${META_PIXEL_ID}/events?access_token=${encodeURIComponent(META_ACCESS_TOKEN)}`;
    const r = await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(payload) });
    const body = await r.json();
    if (!r.ok) {
      // Meta returns { error: { message, type, code, fbtrace_id } }: log fbtrace_id for support tickets
      console.error('[CAPI error]', r.status, body.error);
      return res.status(502).json({ error: body.error?.message, fbtrace_id: body.error?.fbtrace_id });
    }
    console.log('[CAPI ok]', body);
    return res.json(body);
  } catch (err) {
    console.error('[CAPI network error]', err);
    return res.status(502).json({ error: 'network error calling Meta' });
  }
});

app.listen(Number(PORT), () => console.log(`tracking demo on http://localhost:${PORT} (DRY_RUN=${DRY_RUN})`));
