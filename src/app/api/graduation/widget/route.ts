import { NextRequest, NextResponse } from 'next/server';
import { readGrad } from '@/lib/grad-market-server';
import { pickWidgetMarket, widgetView } from '@/lib/grad-widget';
import { fail, isPubkey } from '../../_util';

export const dynamic = 'force-dynamic';

const CORS = { 'Access-Control-Allow-Origin': '*', 'Cache-Control': 'public, max-age=15' };

/**
 * GET /api/graduation/widget?pool=<DBC pool>  or  ?market=<binding>
 * The "Will this graduate?" numbers for one launch, for launchpads that draw their own card: YES/NO in cents, curve
 * progress, phase, time left and a trade link. With no market on the pool, `status: "none"` and a link to open one.
 * With neither parameter, the live market closest to graduating. CORS open; served from the 20 s markets cache.
 */
export async function GET(req: NextRequest) {
  const q = req.nextUrl.searchParams;
  const pool = q.get('pool') ?? undefined;
  const market = q.get('market') ?? undefined;
  for (const v of [pool, market]) if (v !== undefined && !isPubkey(v)) return NextResponse.json({ error: 'BAD_ADDRESS', message: 'pool and market must be public keys' }, { status: 400, headers: CORS });
  try {
    const { markets, updatedAt } = await readGrad();
    const view = widgetView(pickWidgetMarket(markets, { pool, market }), { pool, market }, Date.now() / 1000);
    return NextResponse.json({ ...view, updatedAt }, { headers: CORS });
  } catch (e) { return fail(e); }
}

export function OPTIONS() { return new NextResponse(null, { status: 204, headers: { ...CORS, 'Access-Control-Allow-Methods': 'GET, OPTIONS' } }); }
