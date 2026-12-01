import { readGrad } from '@/lib/grad-market-server';
import { pickWidgetMarket, widgetView, type WidgetQuery } from '@/lib/grad-widget';
import { isPubkey } from '@/app/api/_util';
import { WidgetLive } from './WidgetLive';

export const dynamic = 'force-dynamic';
export const metadata = { title: 'Will this graduate? · Sonar', robots: { index: false } };

/**
 * /embed/graduation?pool=<DBC pool> (or ?market=<binding>): the card launchpads frame next to their buy button.
 * widget.js inserts it; see /graduation for the snippet. Framing is allowed from any origin (next.config.mjs).
 */
export default async function EmbedGraduation({ searchParams }: { searchParams: Record<string, string | undefined> }) {
  const q: WidgetQuery = {
    pool: isPubkey(searchParams.pool) ? searchParams.pool : undefined,
    market: isPubkey(searchParams.market) ? searchParams.market : undefined,
  };
  const grad = await readGrad().catch(() => null);
  const view = grad ? widgetView(pickWidgetMarket(grad.markets, q), q, Date.now() / 1000) : null;
  return (
    <>
      {/* the card sits on the launchpad's own page: no site background around its rounded corners */}
      <style>{'html,body{background:transparent!important;min-height:0!important}'}</style>
      <WidgetLive initial={view} query={q} />
    </>
  );
}
