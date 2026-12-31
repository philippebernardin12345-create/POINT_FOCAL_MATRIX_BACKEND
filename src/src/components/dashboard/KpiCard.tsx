interface Props {
  label: string;
  value: string;
  accent: 'emerald' | 'indigo' | 'fuchsia' | 'amber';
}

const accentMap: Record<Props['accent'], string> = {
  emerald: 'from-emerald-500/20 to-emerald-500/0 text-emerald-400',
  indigo:  'from-indigo-500/20  to-indigo-500/0  text-indigo-400',
  fuchsia: 'from-fuchsia-500/20 to-fuchsia-500/0 text-fuchsia-400',
  amber:   'from-amber-500/20   to-amber-500/0   text-amber-400',
};

export function KpiCard({ label, value, accent }: Props) {
  return (
    <div className="relative overflow-hidden rounded-2xl border border-slate-800 bg-slate-900/60 p-4">
      <div className={`absolute inset-0 bg-gradient-to-br ${accentMap[accent]} opacity-60`} />
      <div className="relative">
        <p className="text-[11px] font-medium uppercase tracking-wider text-slate-400">{label}</p>
        <p className="mt-1.5 text-lg font-bold tracking-tight">{value}</p>
      </div>
    </div>
  );
}