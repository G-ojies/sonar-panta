'use client';
import { useEffect, useState } from 'react';
import type { WidgetQuery, WidgetView } from '@/lib/grad-widget';
import { ago } from '@/lib/format';

const short = (s: string) => `${s.slice(0, 4)}…${s.slice(-4)}`;

/** The embedded card. Polls /api/graduation/widget every 20 s and counts the deadline down locally. */
export function WidgetLive({ initial, query }: { initial: WidgetView | null; query: WidgetQuery }) {
  const [v, setV] = useState(initial);
  const [now, setNow] = useState<number | null>(null);
  useEffect(() => {
    const qs = new URLSearchParams(Object.entries(query).filter(([, x]) => x) as [string, string][]).toString();
    const load = () => fetch(`/api/graduation/widget${qs ? `?${qs}` : ''}`, { cache: 'no-store' }).then((r) => (r.ok ? r.json() : null)).then((j) => j && setV(j)).catch(() => undefined);
    setNow(Date.now() / 1000);
    const a = setInterval(load, 20_000);
    const b = setInterval(() => setNow(Date.now() / 1000), 1_000);
    return () => { clearInterval(a); clearInterval(b); };
  }, [query]);

  return (
    <div className="flex items-start bg-transparent p-1">
      <article className="w-full max-w-[380px] rounded-2xl border border-line bg-ink-2 p-4 text-paper shadow-card">
        {!v ? (
          <p className="text-sm text-fog">Reading the market…</p>
        ) : v.status === 'none' ? (
          <div className="space-y-3">
            <h1 className="text-sm font-semibold">Will this launch graduate?</h1>
            <p className="text-xs leading-relaxed text-fog">No market on {v.pool ? <span className="mono">{short(v.pool)}</span> : 'this launch'} yet. Anyone can open one: it is priced by pm-AMM and resolves from the pool account itself.</p>
            <a href={v.openUrl} target="_blank" rel="noopener noreferrer" className="btn btn-primary h-9 w-full no-underline hover:no-underline">Open a market ↗</a>
          </div>
        ) : (
          <div className="space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h1 className="text-sm font-semibold">Will this launch graduate?</h1>
              <span className={`chip ${v.phase === 'trading' ? 'bg-ping/15 text-ping' : v.phase === 'resolved-yes' ? 'bg-yes/15 text-yes' : v.phase === 'resolved-no' ? 'bg-no/15 text-no' : 'bg-amber/15 text-amber'}`}>{v.phaseLabel}</span>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <div className="price-tile price-yes !py-2"><span>Yes</span><strong>{v.yesCents === null ? '--' : `${v.yesCents}¢`}</strong></div>
              <div className="price-tile price-no !py-2"><span>No</span><strong>{v.noCents === null ? '--' : `${v.noCents}¢`}</strong></div>
            </div>
            {v.progressPct !== null && (
              <div>
                <div className="flex justify-between text-[11px] text-fog-2"><span>Bonding curve</span><span className="mono">{v.progressPct.toFixed(1)}%{v.graduated ? ' · graduated' : ''}</span></div>
                <div className="mt-1 h-1.5 overflow-hidden rounded-full bg-ink-3"><div className={`h-full ${v.graduated ? 'bg-yes' : 'bg-ping'}`} style={{ width: `${Math.max(2, Math.min(100, v.progressPct))}%` }} /></div>
              </div>
            )}
            <div className="flex items-center justify-between gap-2">
              <span className="mono text-[11px] text-fog-2">
                {v.phase === 'trading' && now !== null ? `${ago(Math.max(0, v.deadlineTs - now))} left · ` : ''}{v.vaultMusdc.toLocaleString('en-GB', { maximumFractionDigits: 0 })} mUSDC pool
              </span>
              <a href={v.tradeUrl} target="_blank" rel="noopener noreferrer" className="btn btn-primary h-8 px-3 text-xs no-underline hover:no-underline">{v.phase === 'trading' ? 'Trade ↗' : 'View ↗'}</a>
            </div>
          </div>
        )}
        <p className="mt-3 border-t border-line pt-2 text-[10px] text-fog-2">
          <a href="https://sonar-markets.vercel.app/graduation" target="_blank" rel="noopener noreferrer" className="text-fog-2">Sonar</a> · pm-AMM · devnet test tokens · no admin resolves it
        </p>
      </article>
    </div>
  );
}
