# Matrix Point Focal — Référentiel fonctionnel
Version du 26 décembre 2026 — consolidation des décisions exprimées par le propriétaire. Document de spécification, non validation de production.

## 1. Périmètre
Le modèle envisagé est désormais linéaire à deux lignes L1 et L2, sans seuil de recrutement pour la progression. Les douze niveaux, la structure binaire et les anciennes réserves de montée sont abandonnés dans la spécification. Le code existant n'est pas réputé migré.

## 2. Comptes et invitations
Racine et 50 leaders du prélancement : statut permanent à vie, distinct de l'activation financière. La clôture d'une position ne supprime pas le compte. Le registre privé des 51 UUID était déclaré importé et vérifié le 24 décembre ; la reconnaissance automatique et la correspondance des UUID restent à valider. Inscription sur invitation obligatoire. Compte non financé exclu des files actives. Liens Matrix ordinaire et KM ; après adhésion Point Focal, désactivation du lien Matrix ordinaire, conservation du lien PF et du lien KM.

## 3. Décisions fonctionnelles déclarées
Le propriétaire a retenu deux files FIFO, Follow Me et Roll-Up utilisant ces mêmes files, et le parrainage réel distinct du placement. Il a demandé une entrée de 0,004 BNB (0,0036 de don et 0,0004 de gaz), six gains par ligne, un repositionnement issu de L1 et trois issus de L2, tous vers L1. L1 est la seule source des dons des deux lignes. L2 est terminale. Le propriétaire a également demandé un seul format de pack facultatif de 10 comptes après un parcours complet ; les formats 50 et 100 sont supprimés. Chaque utilisateur est limité à un achat de pack par période glissante de 60 minutes après validation du paiement précédent ; contrôle serveur et protection contre les achats concurrents, la conservation de KM et du surplus de gaz, et la priorité L1 pour les fonds de repositionnement issus de L2. Ces décisions décrivent le modèle demandé et ne constituent ni une promesse de rendement ni une autorisation de mise en production.

## 4. Points financiers à examiner avant toute activation
Le modèle demandé prévoit des paiements entre participants, des ponctions de 9 % et 1 %, et des remboursements KM et surplus. Les obligations financières, leur couverture, la destination exacte des paiements, le traitement des reliquats, le plafond global des achats et les modalités du budget de surplus doivent faire l'objet d'une validation indépendante. Les apports des nouveaux participants et les réinvestissements doivent être distingués ; les repositionnements ne créent pas de fonds. La priorité FIFO ne garantit pas la solvabilité. Les conditions d'arrêt, de remboursement et de protection des participants doivent être définies. Aucun rendement ne doit être présenté comme garanti.

## 5. Architecture et sécurité
Supabase : données et contrôle d'accès ; Render : orchestration sans autorité arbitraire de transfert ; Cloudflare : interface ; BNB Smart Chain : vérification et traçabilité. Portefeuille intelligent à autorisations limitées et révocables envisagé, sans garde arbitraire des fonds des membres. Le déploiement test d'un portefeuille ne prouve pas l'automatisation ni la sécurité des autorisations. Prévenir les doubles paiements et les doubles attributions, vérifier les confirmations, conserver un journal d'audit, prévoir une suspension d'urgence. Aucun transfert réel automatique avant validation indépendante.

## 6. Monitoring administratif
Surveillance en temps réel des comptes non payants, ancienneté, statut de financement, solde gaz, recettes, dépenses, transactions en attente ou échouées, anomalies et état des files. Alertes de solde insuffisant et d'incident. Les interventions doivent être autorisées, traçables et ne pas permettre de détourner les fonds. Les données privées et les clés ne doivent pas être exposées. Supabase Realtime est une piste d'implémentation, non une fonctionnalité vérifiée.

## 7. Interface
Distinguer comptes et positions, états actifs et inactifs, paiements confirmés et en attente, statuts permanents et parrainage réel. Ne pas réintroduire « filleuls majeurs ». Ne pas afficher de rendement garanti.

## 8. Classement hebdomadaire du parrainage
Publication hebdomadaire des meilleurs leaders selon le parrainage réel. Exclusion permanente de la racine et des 50 leaders du prélancement, identifiés par le registre des 51 UUID, sans modification de leurs statuts permanents. Le classement est distinct des compteurs d’éligibilité. Modalités proposées : compter les nouveaux filleuls directs distincts dont le paiement initial est confirmé pendant la semaine UTC, exclure les positions automatiques et les comptes non payants, conserver les historiques et publier à la clôture du dimanche UTC. Ces modalités techniques restent à confirmer. Ne pas publier les UUID ni les données financières privées. Aucun bonus financier associé au classement n’est spécifié.

## 9. Contrôles et état
Tests de contrôle d'accès, intégrité, concurrence, idempotence, interruptions réseau, rapprochement blockchain, alertes et suspension d'urgence à réaliser. La simulation événementielle complète n'a pas été exécutée ; les calculs agrégés ne démontrent pas la viabilité. Les modifications de ce document ne modifient ni le code, ni la base, ni les contrats, ni les déploiements. Conserver l'historique du référentiel dans Git. Contrôle hebdomadaire des écarts et des résultats de tests.

**Blocage de mise en production financière :** validation technique, économique et réglementaire indépendante indispensable avant engagement de fonds réels, compte tenu de la dépendance des paiements aux contributions des participants.
