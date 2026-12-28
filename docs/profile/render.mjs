import { chromium } from 'playwright-core';
const b = await chromium.launch({ executablePath: '/usr/bin/google-chrome', args: ['--no-sandbox'] });
const p = await b.newPage({ viewport: { width: 1920, height: 1080 } });
await p.goto('file://' + process.cwd() + '/docs/profile/deck.html', { waitUntil: 'networkidle' });
await p.evaluate(() => document.fonts.ready);
const slides = await p.$$('.slide');
for (let i = 0; i < slides.length; i++) await slides[i].screenshot({ path: `../nullcard-pub/deck-${i+1}.png` });
await p.pdf({ path: 'docs/profile/nullcard-pitch-deck.pdf', width: '1920px', height: '1080px', printBackground: true, preferCSSPageSize: true });
await b.close();
