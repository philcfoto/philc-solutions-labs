const logEl = document.querySelector('#log');
const log = (label, obj) => { logEl.textContent += `${label}\n${JSON.stringify(obj, null, 2)}\n\n`; };

function getCookie(name) {
  return document.cookie.split('; ').find((c) => c.startsWith(`${name}=`))?.split('=')[1];
}

document.querySelector('#buy').addEventListener('click', async () => {
  const value = Number(document.querySelector('#value').value);
  const email = document.querySelector('#email').value;
  const breakDedup = document.querySelector('#breakDedup').checked;

  const eventId = crypto.randomUUID();
  const serverEventId = breakDedup ? crypto.randomUUID() : eventId;

  // 1. Data layer push (what a tag manager would listen for)
  const dl = { event: 'purchase', event_id: eventId, ecommerce: { value, currency: 'GBP' } };
  window.dataLayer.push(dl);
  log('dataLayer.push', dl);

  // 2. Browser Pixel, with eventID for deduplication
  if (window.fbq) {
    window.fbq('track', 'Purchase', { value, currency: 'GBP' }, { eventID: eventId });
    log('fbq Purchase', { eventID: eventId });
  } else {
    log('fbq skipped', 'No META_PIXEL_ID configured: Pixel not loaded');
  }

  // 3. Server-side Conversions API with the same id
  try {
    const res = await fetch('/api/purchase', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ event_id: serverEventId, value, currency: 'GBP', email, event_source_url: location.href, fbp: getCookie('_fbp') }),
    });
    log(`CAPI response (${res.status})`, await res.json());
  } catch (err) {
    log('CAPI request failed', String(err));
  }
});
