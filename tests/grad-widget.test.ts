import { test } from 'node:test';
import assert from 'node:assert/strict';
import type { GradMarketView } from '../src/lib/grad-market-server';
import { embedSnippet, pickWidgetMarket, widgetView } from '../src/lib/grad-widget';

const NOW = 1_800_000_000;
const mk = (address: string, pool: string, o: Partial<GradMarketView> & { progress?: number; deadline?: number } = {}): GradMarketView => ({
  binding: {
    address, pool, config: 'C', pmMarket: 'P', opener: 'O', collateralMint: 'M', deadlineTs: o.deadline ?? NOW + 3600,
    thresholdRaw: '10000000000', seedRaw: '50000000', halted: false, resolved: false, settled: false,
  } as GradMarketView['binding'],
  pm: null,
  yesPrice: 0.62,
  phase: 'trading',
  due: null,
  pool: { progress: o.progress ?? 0.5, complete: false, quoteReserveRaw: '0', thresholdRaw: '10000000000' },
  vaultRaw: '50000000',
  feesRaw: '0',
  ...o,
});

test('market address wins over pool', () => {
  const ms = [mk('A', 'p1'), mk('B', 'p2')];
  assert.equal(pickWidgetMarket(ms, { market: 'B', pool: 'p1' })?.binding.address, 'B');
  assert.equal(pickWidgetMarket(ms, { market: 'Z' }), null);
});

test('for a pool, a live market beats a newer resolved one', () => {
  const ms = [mk('old', 'p', { phase: 'resolved-no', deadline: NOW + 9e5 }), mk('live', 'p', { deadline: NOW + 60 }), mk('other', 'q')];
  assert.equal(pickWidgetMarket(ms, { pool: 'p' })?.binding.address, 'live');
});

test('for a pool with only finished markets, the latest deadline', () => {
  const ms = [mk('a', 'p', { phase: 'resolved-no', deadline: NOW - 10 }), mk('b', 'p', { phase: 'resolved-yes', deadline: NOW - 5 })];
  assert.equal(pickWidgetMarket(ms, { pool: 'p' })?.binding.address, 'b');
  assert.equal(pickWidgetMarket(ms, { pool: 'unknown' }), null);
});

test('with no address, the live market closest to graduating', () => {
  const ms = [mk('slow', 'p1', { progress: 0.1 }), mk('hot', 'p2', { progress: 0.96 }), mk('done', 'p3', { phase: 'resolved-yes', progress: 1 })];
  assert.equal(pickWidgetMarket(ms, {})?.binding.address, 'hot');
  assert.equal(pickWidgetMarket([], {}), null);
});

test('view of a trading market', () => {
  const v = widgetView(mk('A', 'p', { progress: 0.9955 }), {}, NOW, 'https://x.test');
  assert.equal(v.status, 'market');
  if (v.status !== 'market') return;
  assert.equal(v.yesCents, 62);
  assert.equal(v.noCents, 38);
  assert.equal(v.progressPct, 99.6);
  assert.equal(v.secondsLeft, 3600);
  assert.equal(v.vaultMusdc, 50);
  assert.equal(v.tradeUrl, 'https://x.test/graduation?market=A');
  assert.equal(v.phaseLabel, 'Trading');
});

test('resolved markets show the settled price, halted ones none', () => {
  const y = widgetView(mk('A', 'p', { phase: 'resolved-yes', yesPrice: null, deadline: NOW - 100 }), {}, NOW);
  assert.ok(y.status === 'market' && y.yesCents === 100 && y.noCents === 0 && y.secondsLeft === 0);
  const h = widgetView(mk('A', 'p', { phase: 'halted', yesPrice: null }), {}, NOW);
  assert.ok(h.status === 'market' && h.yesCents === null && h.noCents === null);
});

test('no market offers to open one on the pool', () => {
  assert.deepEqual(widgetView(null, { pool: 'PooL' }, NOW, 'https://x.test'), { status: 'none', pool: 'PooL', openUrl: 'https://x.test/graduation?open=PooL' });
  assert.deepEqual(widgetView(null, {}, NOW, 'https://x.test'), { status: 'none', pool: null, openUrl: 'https://x.test/graduation' });
});

test('embed snippet', () => {
  assert.equal(embedSnippet('PooL', 'https://x.test'), '<div data-sonar-graduation="PooL"></div>\n<script async src="https://x.test/widget.js"></script>');
});
