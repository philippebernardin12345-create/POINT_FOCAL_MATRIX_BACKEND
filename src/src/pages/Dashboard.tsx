import { useDashboard } from '../hooks/useDashboard';
import { KpiCard } from '../components/dashboard/KpiCard';
import { MatrixTree } from '../components/dashboard/MatrixTree';
import { BonusBreakdownCard } from '../components/dashboard/BonusBreakdown';
import { ReferralCard } from '../components/dashboard/ReferralCard';
import { WithdrawForm } from '../components/dashboard/WithdrawForm';
import { TransactionsList } from '../components/dashboard/TransactionsList';
import { DashboardSkeleton, ErrorState } from '../components/dashboard/States';

export default function Dashboard() {
  const { profile, matrix, balance, bonuses, transactions, loading, error, refresh } = useDashboard();

  if (loading) return <DashboardSkeleton />;
  if (error) return <ErrorState message={error} onRetry={refresh} />;
  if (!profile || !matrix || !balance || !bonuses) return null;

  return (
    <div className="min-h-screen bg-slate-950 text-slate-100">
      <header className="sticky top-0 z-10 border-b border-slate-800 bg-slate-950/80 backdrop-blur">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-4 py-3">
          <div className="flex items-center gap-3">
            <div className="flex h-9 w-9 items-center justify-center rounded-lg bg-gradient-to-br from-indigo-500 to-fuchsia-500 text-sm font-bold">
              PF
            </div>
            <div>
              <p className="text-sm font-semibold leading-tight">Point Focal Matrix</p>
              <p className="text-xs text-slate-400">{profile.email}</p>
            </div>
          </div>
          <div className="flex items-center gap-2">
            <span className="hidden rounded-full bg-emerald-500/10 px-3 py-1 text-xs font-medium text-emerald-400 sm:inline-flex">
              ● {profile.rank}
            </span>
            <button className="rounded-lg border border-slate-800 px-3 py-1.5 text-xs font-medium text-slate-300 hover:bg-slate-800">
              Déconnexion
            </button>
          </div>
        </div>
      </header>

      <main className="mx-auto max-w-6xl space-y-6 px-4 py-6">
        <div className="flex flex-col gap-2 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <h1 className="text-2xl font-bold tracking-tight">Tableau de bord</h1>
            <p className="text-sm text-slate-400">
              Bonjour {profile.fullName}, voici l'état de votre matrice.
            </p>
          </div>
          <button
            onClick={refresh}
            className="self-start rounded-lg border border-slate-800 px-3 py-1.5 text-xs font-medium text-slate-300 hover:bg-slate-800 sm:self-auto"
          >
            ↻ Rafraîchir
          </button>
        </div>

        <section className="grid grid-cols-2 gap-3 sm:grid-cols-4">
          <KpiCard label="Solde disponible" value={`${balance.availableBalance.toFixed(4)} ${balance.currency}`} accent="emerald" />
          <KpiCard label="Gains totaux" value={`${balance.totalEarnings.toFixed(4)} ${balance.currency}`} accent="indigo" />
          <KpiCard label="Niveau actuel" value={`${matrix.currentLevel} / ${matrix.totalLevels}`} accent="fuchsia" />
          <KpiCard label="Réseau actif" value={String(matrix.activeDownline)} accent="amber" />
        </section>

        <section className="grid grid-cols-1 gap-4 lg:grid-cols-3">
          <div className="rounded-2xl border border-slate-800 bg-slate-900/60 p-4 lg:col-span-2">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-sm font-semibold uppercase tracking-wider text-slate-400">Votre matrice</h2>
              <span className="text-xs text-slate-500">
                Position #{matrix.matrixPosition} / {matrix.matrixWidth}
              </span>
            </div>
            <MatrixTree
              position={matrix.matrixPosition}
              width={matrix.matrixWidth}
              level={matrix.currentLevel}
              directReferrals={matrix.directReferrals}
              networkSize={matrix.totalNetworkSize}
            />
          </div>
          <div className="rounded-2xl border border-slate-800 bg-slate-900/60 p-4">
            <h2 className="mb-4 text-sm font-semibold uppercase tracking-wider text-slate-400">
              Répartition des bonus
            </h2>
            <BonusBreakdownCard bonuses={bonuses} currency={balance.currency} />
          </div>
        </section>

        <section className="grid grid-cols-1 gap-4 lg:grid-cols-2">
          <ReferralCard code={profile.referralCode} />
          <div className="rounded-2xl border border-slate-800 bg-slate-900/60 p-4">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-sm font-semibold uppercase tracking-wider text-slate-400">Retrait</h2>
              <span className="text-xs text-slate-500">USDT BEP-20</span>
            </div>
            <WithdrawForm
              available={balance.availableBalance}
              currency={balance.currency}
              walletAddress={profile.walletAddress}
              onSuccess={refresh}
            />
          </div>
        </section>

        <section className="rounded-2xl border border-slate-800 bg-slate-900/60 p-4">
          <h2 className="mb-4 text-sm font-semibold uppercase tracking-wider text-slate-400">
            Historique des transactions
          </h2>
          <TransactionsList transactions={transactions} />
        </section>
      </main>
    </div>
  );
}