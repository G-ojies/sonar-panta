/**
 * The "Will this graduate?" widget: a launchpad shows it next to its buy button. Given the graduation markets
 * (grad-market-server.ts) and a pool or market address, pick the market to show and reduce it to the few numbers a
 * small card needs. Pure, so the API route, the embed page and the tests share it.
 */
import type { GradMarketView } from './grad-market-server';
import type { MarketPhase } from './grad-market';

export const WIDGET_SITE = 'https://sonar-markets.vercel.app';

export type WidgetQuery = { market?: string; pool?: string };

const LIVE: MarketPhase[] = ['trading', 'known'];
const isLive = (m: GradMarketView) => LIVE.includes(m.phase);

/**
 * The market a widget shows. `market` wins when given. For a `pool`, the live market on it, else the latest one.
 * With neither, the live market closest to graduating, else the market with the latest deadline. Null when the
 * address has no market (the widget then offers to open one).
 */
export function pickWidgetMarket(markets: GradMarketView[], q: WidgetQuery): GradMarketView | null {
  if (q.market) return markets.find((m) => m.binding.address === q.market) ?? null;
  const pool = q.pool ? markets.filter((m) => m.binding.pool === q.pool) : markets;
  if (pool.length === 0) return null;
  const live = pool.filter(isLive);
  if (live.length) return [...live].sort((a, b) => (b.pool?.progress ?? 0) - (a.pool?.progress ?? 0) || b.binding.deadlineTs - a.binding.deadlineTs)[0];
  return [...pool].sort((a, b) => b.binding.deadlineTs - a.binding.deadlineTs)[0];
}

export const WIDGET_PHASE: Record<MarketPhase, string> = {
  trading: 'Trading',
  known: 'Curve filled · closing',
  halted: 'Outcome known',
  expired: 'Deadline passed',
  'resolved-yes': 'Graduated · YES',
  'resolved-no': 'Did not graduate · NO',
};

export type WidgetView =
  | {
      status: 'market';
      market: string;
      pool: string;
      phase: MarketPhase;
      phaseLabel: string;
      /** Whole cents, 0-100; null while halted (no liquidity, no price). */
      yesCents: number | null;
      noCents: number | null;
      /** Curve progress in percent, one decimal; null if the pool could not be read. */
      progressPct: number | null;
      graduated: boolean;
      deadlineTs: number;
      /** Seconds to the deadline, never negative. */
      secondsLeft: number;
      vaultMusdc: number;
      tradeUrl: string;
    }
  | { status: 'none'; pool: string | null; openUrl: string };

export function widgetView(m: GradMarketView | null, q: WidgetQuery, now: number, site = WIDGET_SITE): WidgetView {
  if (!m) {
    const pool = q.pool ?? null;
    return { status: 'none', pool, openUrl: `${site}/graduation${pool ? `?open=${pool}` : ''}` };
  }
  const yes = m.yesPrice === null ? null : Math.round(m.yesPrice * 100);
  const resolved = m.phase === 'resolved-yes' ? 100 : m.phase === 'resolved-no' ? 0 : null;
  const yesCents = resolved ?? yes;
  return {
    status: 'market',
    market: m.binding.address,
    pool: m.binding.pool,
    phase: m.phase,
    phaseLabel: WIDGET_PHASE[m.phase],
    yesCents,
    noCents: yesCents === null ? null : 100 - yesCents,
    progressPct: m.pool ? Math.round(m.pool.progress * 1000) / 10 : null,
    graduated: m.pool?.complete ?? m.phase === 'resolved-yes',
    deadlineTs: m.binding.deadlineTs,
    secondsLeft: Math.max(0, Math.round(m.binding.deadlineTs - now)),
    vaultMusdc: Number(m.vaultRaw) / 1e6,
    tradeUrl: `${site}/graduation?market=${m.binding.address}`,
  };
}

/** The HTML a launchpad pastes. `script` loads widget.js, which swaps each div for the card iframe. */
export function embedSnippet(pool: string, site = WIDGET_SITE): string {
  return `<div data-sonar-graduation="${pool}"></div>\n<script async src="${site}/widget.js"></script>`;
}
