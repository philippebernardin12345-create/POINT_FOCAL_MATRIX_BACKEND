export type MemberRank = 'STARTER' | 'BRONZE' | 'SILVER' | 'GOLD' | 'PLATINUM';

export interface MemberProfile {
  id: string;
  email: string;
  fullName: string;
  walletAddress: string;      // USDT BEP-20
  referralCode: string;
  sponsorId: string | null;
  joinedAt: string;
  isActive: boolean;
  rank: MemberRank;
}

export interface MatrixStats {
  currentLevel: number;
  totalLevels: number;
  matrixPosition: number;     // 1-based
  matrixWidth: number;        // largeur de la matrice (ex. 2 en binaire)
  directReferrals: number;
  totalNetworkSize: number;
  activeDownline: number;
}

export interface Balance {
  totalEarnings: number;
  availableBalance: number;
  pendingBalance: number;
  totalWithdrawn: number;
  currency: string;           // ex. "BNB" ou "USDT"
}

export interface BonusBreakdown {
  directBonus: number;
  levelBonus: number;
  matchingBonus: number;
  poolBonus: number;
}

export interface Transaction {
  id: string;
  type: 'DEPOSIT' | 'WITHDRAWAL' | 'BONUS' | 'FEE';
  amount: number;
  currency: string;
  status: 'PENDING' | 'CONFIRMED' | 'FAILED';
  txHash?: string;
  createdAt: string;
  description: string;
}