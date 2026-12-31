import { useCallback, useEffect, useState } from 'react';
import type {
  MemberProfile, MatrixStats, Balance, BonusBreakdown, Transaction,
} from '../types/dashboard';

interface DashboardData {
  profile: MemberProfile | null;
  matrix: MatrixStats | null;
  balance: Balance | null;
  bonuses: BonusBreakdown | null;
  transactions: Transaction[];
}

export function useDashboard() {
  const [data, setData] = useState<DashboardData>({
    profile: null, matrix: null, balance: null, bonuses: null, transactions: [],
  });
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const fetchDashboard = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await fetch('/api/dashboard', {
        headers: {
          Authorization: `Bearer ${localStorage.getItem('token') ?? ''}`,
        },
      });
      if (!res.ok) throw new Error('Erreur lors du chargement du tableau de bord');
      setData(await res.json());
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Erreur inconnue');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { fetchDashboard(); }, [fetchDashboard]);

  return { ...data, loading, error, refresh: fetchDashboard };
}