'use client';

import { useId, useState } from 'react';
import { bnDigits, fmtDate } from '@/lib/format';
import type { DailyPoint } from './api';

const W = 720;
const H = 200;
const PAD = { l: 28, r: 4, t: 8, b: 4 };

function niceMax(v: number): number {
  if (v <= 4) return 4;
  const step = Math.pow(10, Math.floor(Math.log10(v)));
  return Math.ceil(v / step) * step;
}

/** 30 days, two bars per day (new users, new committees). Hand-made SVG, no chart library. */
export function SignupChart({ daily }: { daily: DailyPoint[] }) {
  const tipId = useId();
  const [active, setActive] = useState<number | null>(null);
  const max = niceMax(Math.max(1, ...daily.flatMap((d) => [d.users, d.committees])));
  const innerW = W - PAD.l - PAD.r;
  const innerH = H - PAD.t - PAD.b;
  const slot = innerW / daily.length;
  const barW = Math.max(2, (slot - 4) / 2);
  const y = (v: number) => PAD.t + innerH - (v / max) * innerH;
  const totalUsers = daily.reduce((s, d) => s + d.users, 0);
  const totalCommittees = daily.reduce((s, d) => s + d.committees, 0);
  const summary = `গত ${bnDigits(daily.length)} দিনে নতুন ইউজার ${bnDigits(totalUsers)} জন, নতুন কমিটি ${bnDigits(totalCommittees)}টি`;
  const ticks = [0, max / 2, max];
  const a = active === null ? null : daily[active];

  return (
    <div>
      <div className="mb-3 flex flex-wrap gap-4 text-sm text-muted" aria-hidden>
        <span className="inline-flex items-center gap-1.5">
          <span className="size-3 rounded-sm bg-teal" /> নতুন ইউজার
        </span>
        <span className="inline-flex items-center gap-1.5">
          <span className="size-3 rounded-sm bg-warn" /> নতুন কমিটি
        </span>
      </div>
      <div className="relative">
        <svg viewBox={`0 0 ${W} ${H}`} role="group" aria-label={summary} className="h-auto w-full" data-testid="signup-chart">
          {ticks.map((t) => (
            <g key={t}>
              <line x1={PAD.l} x2={W - PAD.r} y1={y(t)} y2={y(t)} className="stroke-line" strokeWidth={1} />
              <text x={PAD.l - 6} y={y(t) + 4} textAnchor="end" className="fill-soft" fontSize={11}>
                {bnDigits(Math.round(t))}
              </text>
            </g>
          ))}
          {daily.map((d, i) => {
            const x = PAD.l + i * slot + (slot - barW * 2 - 1) / 2;
            return (
              <g
                key={d.day}
                tabIndex={0}
                role="img"
                aria-label={`${fmtDate(d.day)}: নতুন ইউজার ${bnDigits(d.users)}, নতুন কমিটি ${bnDigits(d.committees)}`}
                aria-describedby={active === i ? tipId : undefined}
                onMouseEnter={() => setActive(i)}
                onMouseLeave={() => setActive(null)}
                onFocus={() => setActive(i)}
                onBlur={() => setActive(null)}
                className="outline-none"
                data-testid="chart-day"
              >
                <rect x={PAD.l + i * slot} y={PAD.t} width={slot} height={innerH} fill={active === i ? 'var(--color-band)' : 'transparent'} stroke={active === i ? 'var(--color-teal)' : 'none'} strokeWidth={1.5} rx={3} />
                <rect x={x} y={y(d.users)} width={barW} height={PAD.t + innerH - y(d.users)} rx={1.5} fill="var(--color-teal)" />
                <rect x={x + barW + 1} y={y(d.committees)} width={barW} height={PAD.t + innerH - y(d.committees)} rx={1.5} fill="var(--color-warn)" />
              </g>
            );
          })}
        </svg>
        {a && (
          <div
            role="tooltip"
            id={tipId}
            className="pointer-events-none absolute top-0 z-10 -translate-x-1/2 rounded-lg border border-line bg-bg px-3 py-2 text-[13px] shadow-md"
            style={{ left: `${Math.min(88, Math.max(12, ((PAD.l + (active! + 0.5) * slot) / W) * 100))}%` }}
          >
            <p className="font-semibold text-ink">{fmtDate(a.day)}</p>
            <p className="text-muted">নতুন ইউজার: {bnDigits(a.users)}</p>
            <p className="text-muted">নতুন কমিটি: {bnDigits(a.committees)}</p>
          </div>
        )}
      </div>
      <table className="sr-only">
        <caption>{summary}</caption>
        <thead>
          <tr>
            <th>তারিখ</th>
            <th>নতুন ইউজার</th>
            <th>নতুন কমিটি</th>
          </tr>
        </thead>
        <tbody>
          {daily.map((d) => (
            <tr key={d.day}>
              <td>{fmtDate(d.day)}</td>
              <td>{bnDigits(d.users)}</td>
              <td>{bnDigits(d.committees)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
