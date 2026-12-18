import { createApp } from './app.js';

const port = Number(process.env.WEBHOOK_PORT || 3000);
const app = createApp({ secret: process.env.WEBHOOK_SECRET || 'whsec_lab_secret' });

app.listen(port, () => console.log(`webhook receiver listening on http://localhost:${port}`));
