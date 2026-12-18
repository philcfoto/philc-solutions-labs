// Week 7: async JavaScript against the FastAPI metrics service.
// Serve this folder on port 5173:  npx serve -l 5173 .
const API = 'http://localhost:8000';
const statusEl = document.querySelector('#status');

function setStatus(msg, isError = false) {
  statusEl.textContent = msg;
  statusEl.classList.toggle('error', isError);
}

// fetch only rejects on network failure (including CORS blocks),
// NOT on 4xx/5xx, so check res.ok explicitly.
async function getJson(path, { timeoutMs = 8000 } = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(`${API}${path}`, { signal: controller.signal });
    if (!res.ok) {
      const body = await res.text();
      throw new Error(`${res.status} ${res.statusText} on ${path}: ${body.slice(0, 200)}`);
    }
    return await res.json();
  } catch (err) {
    if (err.name === 'AbortError') throw new Error(`Timed out after ${timeoutMs} ms on ${path}`);
    if (err instanceof TypeError) {
      // Network error or CORS block: the browser hides the detail from JS. Check the console.
      throw new Error(`Network/CORS error on ${path}. Is the API running, and is this origin in CORS_ORIGINS?`);
    }
    throw err;
  } finally {
    clearTimeout(timer);
  }
}

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

async function showMetrics(campaignId) {
  const detail = document.querySelector('#detail');
  detail.innerHTML = '<p>Loading metrics…</p>';
  try {
    const m = await getJson(`/campaigns/${campaignId}/metrics`);
    const rows = [
      ['Sends', m.sends, null],
      ['Open rate', `${m.open_rate_pct.toFixed(1)}%`, m.open_rate_pct],
      ['Click rate', `${m.click_rate_pct.toFixed(1)}%`, m.click_rate_pct],
      ['Net revenue', `£${m.net_revenue.toLocaleString('en-GB', { minimumFractionDigits: 2 })}`, null],
    ];
    detail.innerHTML = `<h2>${escapeHtml(m.name)}</h2><table>${rows
      .map(([k, v, pct]) => `<tr><th>${k}</th><td>${v}</td><td style="width:50%">${
        pct === null ? '' : `<div class="bar" style="width:${Math.min(pct, 100)}%"></div>`
      }</td></tr>`)
      .join('')}</table>`;
  } catch (err) {
    detail.innerHTML = '';
    setStatus(err.message, true);
    console.error(err);
  }
}

async function init() {
  try {
    const campaigns = await getJson('/campaigns?limit=25');
    const tbody = document.querySelector('#campaigns');
    tbody.innerHTML = campaigns
      .map((c) => `<tr class="campaign" data-id="${c.campaign_id}"><td>${escapeHtml(c.name)}</td><td>${c.channel}</td><td>${new Date(c.sent_at).toLocaleDateString('en-GB')}</td></tr>`)
      .join('');
    // One delegated listener instead of one per row
    tbody.addEventListener('click', (e) => {
      const row = e.target.closest('tr.campaign');
      if (row) showMetrics(row.dataset.id);
    });
    setStatus(`${campaigns.length} campaigns loaded. Click one for metrics.`);
  } catch (err) {
    setStatus(err.message, true);
    console.error(err);
  }
}

// Catch anything that slips through, so silent failures show up in the console.
window.addEventListener('unhandledrejection', (e) => console.error('Unhandled promise rejection:', e.reason));

init();
