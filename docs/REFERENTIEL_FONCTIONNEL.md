Matrix Point Focal : logique fonctionnelle
détaillée
Référentiel actualisé au 24 décembre 2026. Il distingue les règles adoptées des fonctionnalités
effectivement implémentées. Les divergences à arbitrer figurent à la section 23.


## 1. Architecture générale
Architecture hybride : un smart contrat minimal et une application chargée de la logique fonctionnelle.

 Composant               Responsabilité

 Smart contrat           Sécurisation et exécution des transactions

 Backend Render          Calculs, automatisations, orchestration

 Supabase                Comptes, généalogie, registres, suivi des opérations

 Cloudflare              Hébergement de l’interface

 BNB Smart Chain         Exécution et traçabilité des transactions

 Tampon                  Financements, réserves, progression automatique

Après le don initial, les membres n’interviennent plus manuellement dans les paiements. Le tampon est
une entité logique, garantie par les mécanismes de sécurité du smart contrat, sans utilisation arbitraire
des fonds par l’administrateur.


### 1.1 Architecture hybride sécurisée — décision adoptée le 24 décembre 2026

Supabase conserve la logique fonctionnelle et les registres. Render calcule et soumet les demandes de paiement, sans autorité autonome de transfert. Le smart contrat minimal vérifie une autorisation financière indépendante de Render avant toute exécution sur BNB Smart Chain. Une compromission de Render seul ne doit pas permettre de détourner les fonds. L'administrateur ne doit pas disposer d'un retrait arbitraire, y compris indirectement par remplacement de l'opérateur.

Les autorisations doivent lier le bénéficiaire, le montant, la catégorie, l'obligation financière unique, le contrat et la chaîne. Les réserves sont séparées comptablement, les ponctions obligatoires ne peuvent être contournées et une obligation ne peut être payée deux fois sous des identifiants différents. La progression reste automatique sans intervention manuelle des membres après le don initial.

Le mécanisme précis d'autorisation indépendante, la gouvernance des clés, les plafonds, les procédures de récupération et les tests de sécurité restent à définir et valider. Une signature supplémentaire sans vérification indépendante des droits ne suffit pas. La conservation de fonds dans le contrat ne constitue pas à elle seule une garantie de non-garde.

## 2. Catégories de comptes
Racine. Point de départ de toute la généalogie. Compte permanent à vie, propre parrain structurel et
réel. La clôture d’une position ne supprime ni son compte, ni son identité, ni sa généalogie.

50 Leaders du prélancement. Compte permanent à vie, indépendant de la date d’inscription, du niveau
atteint et de la clôture des positions. Ce statut ne dispense pas automatiquement des conditions de
financement ou d’éligibilité (voir section 23).

Membres ordinaires. Règles normales de participation, de placement et de progression. La clôture
d’une position ne supprime pas le compte.


## 3. Registre officiel des 51 UUID
Un registre privé contient les identifiants de la racine et des 50 Leaders : 51/51 importés dans Supabase
Matrix, importation vérifiée, aucun doublon.

L’UUID Point Focal sert à reconnaître un Leader ; l’UUID Matrix identifie son compte dans la nouvelle
application. Une correspondance sécurisée relie les deux. À l’inscription d’un Leader, le système vérifie

son identité Point Focal, consulte le registre et attribue le statut permanent sans intervention manuelle.
Un membre ordinaire ne peut ni consulter le registre, ni s’y ajouter, ni supprimer une inscription.


## 4. Inscription et activation
    •   L’inscription se fait obligatoirement sur invitation.
    •   Un compte reste inactif tant que son don initial n’est pas effectué, et n’apparaît pas dans la
        structure matricielle active.
    •   Le statut de Leader ne vaut pas activation financière.


## 5. Liens d’invitation
 Lien                  Fonction

 Matrix ordinaire      Invitation classique

 Matrix KM             Invitation avec financement par le KM

Après l’adhésion du membre à Point Focal, son lien Matrix ordinaire est désactivé. Il conserve son lien
personnel Point Focal et son lien Matrix KM.


## 6. Structure matricielle
Chaque position a six emplacements sous elle, sur deux lignes : G1 et G2 en première ligne, G3 à G6 en
deuxième ligne. Chaque position occupe un emplacement unique. Les gains sont numérotés par la
place : un don G5 arrivé avant G4 reste G5.


## 7. Règles de placement
FIFO. De gauche à droite et de haut en bas, selon les emplacements disponibles. Un parrain structurel
n’a que deux positions directement sous lui.

Follow Me. Respecte la généalogie et les règles de placement, sans modifier le parrain réel.

Roll-Up. Si le bénéficiaire structurel a clôturé sa position, a déjà reçu le financement concerné ou n’est
pas éligible, le système cherche le premier ancêtre éligible de la même généalogie dont la même place
de gain est libre. Sinon, le don reste en attente jusqu’à ce qu’une destination soit disponible. La racine
reste le point d’ancrage permanent.


## 8. Don initial
Montant : 0,002 BNB, soit 0,0018 BNB de don et 0,0002 BNB de gaz. Il est manuel pour une entrée SELF.
Les progressions suivantes sont automatisées dès que les financements sont disponibles.

## 9. Modes de financement
 Mode                 Destination du D1                                        Gaz initial

 SELF                 Tampon                                                   Tampon

 KM                   Remboursement au financeur selon la règle G1             Tampon

 Surplus de gaz       Remboursement à la racine selon la règle G1              Tampon

    •   SELF : l’utilisateur finance son entrée ; le tampon distribue le D1 aux bénéficiaires prévus.
    •   KM : placement en FIFO. Le KM reste parrain réel et financeur ; son G1 lui revient après
        ponction, au N1 uniquement.
    •   Surplus de gaz : entrée financée par le surplus de la réserve ; le G1 de remboursement revient à
        la racine après ponction.

Le mode de financement et le FIFO ne changent pas le rattachement du filleul.


## 10. Les douze niveaux
La progression est automatique du N1 au N12, sous réserve des financements disponibles et de
l’éligibilité. La montée se déclenche dans la transaction qui remplit la réserve, avec un robot de secours
pour les montées restées en attente.

 Niveau     Nom             Phase              Don (BNB)      Multiplicateur

 N1         Émergence       Fondation          0,0018         Initial

 N2         Ascension       Fondation          0,0054         ×3

 N3         Expansion       Fondation          0,0162         ×3

 N4         Horizon         Fondation          0,0486         ×3

 N5         Bronze          Consolidation      0,1944         ×4

 N6         Argent          Consolidation      0,7776         ×4

 N7         Or              Consolidation      3,1104         ×4

 N8         Platine         Consolidation      12,4416        ×4

 N9         Saphir          Excellence         49,7664        ×4

 N10        Émeraude        Excellence         199,0656       ×4

 N11        Diamant         Excellence         796,2624       ×4

 N12        Couronne        Excellence         3 185,0496     ×4

Ces montants sont des valeurs théoriques, et non des gains garantis.

Identité visuelle
    •   Chaque niveau possède un nom, une couleur et un symbole uniques. Couleurs et symboles : à
        renseigner.
    •   Le tableau de bord affiche le badge du niveau actuel ; les niveaux franchis sont en couleur, les
        non atteints en gris.
    •   Les noms sont traduits dans les langues de l’application. Les identifiants techniques N1 à N12
        restent inchangés.
    •   Les statuts Racine et Leader sont indépendants des badges.
    •   Aucun effet sur le smart contrat ni sur les règles financières.


## 11. Répartition des six dons
 Niveau         Gains personnels         Mise à niveau    Tampon

 N1             G1, G5, G6               G2, G3, G4       Aucun

 N2 et N3       G1, G5                   G2, G3, G4       G6

 N4 à N11       G1                       G2, G3, G4, G5   G6

 N12            G1 à G5                  Aucune           G6

Les dons G2 à G4 destinés aux mises à niveau concernent le parrain du parrain structurel. L’introduction
du tampon ne change pas les bénéficiaires fonctionnels. Au N1, G6 revient à l’utilisateur, sans
repositionnement.


## 12. Ponction
La ponction de 10 % s’applique gain par gain :

 Bénéficiaire            Part

 Membre                  90 %

 Parrain réel            9%

 Réserve de gaz          1%

Elle porte sur G1, G5 et G6 au N1, G1 et G5 aux N2 et N3, G1 aux N4 à N11, G1 à G5 au N12. Les mises à
niveau n’y sont pas soumises. Au N12, les cinq gains représentent 15 925,248 BNB bruts, soit 14
332,7232 BNB nets.

Les remboursements KM et surplus suivent les mêmes modalités. Pour les positions achetées, les 9 %
reviennent à l’acheteur, y compris en cas d’achat manuel anticipé.


## 13. Conditions d’éligibilité
 Passage          Condition

 N4 vers N5       6 filleuls directs actifs

Passage          Condition



 N8 vers N9       12 filleuls directs actifs au total (deux compteurs de
                  6)

Un filleul direct actif est un compte inscrit via le lien personnel du membre et ayant effectué son don
initial. Sans les conditions, la progression reste en attente ; le Roll-Up continue de s’appliquer. Les seuils
s’appliquent dès le départ ; le compteur en direct s’affiche à partir de 500 utilisateurs.


## 14. Rôle du tampon
    •    Entrées : dons SELF, réserves, apports externes.
    •    Affectations : gains personnels, mises à niveau, achats de positions N1, réserve de gaz.

Les réserves sont comptabilisées séparément pour qu’un financement ne serve pas deux fois. Le tampon
n’engage jamais de fonds indisponibles.


## 15. Achat automatique de positions
Du N2 au N12, G6 alimente le tampon. Chaque tranche complète de 0,002 BNB (0,0018 de don et
0,0002 de gaz) finance une nouvelle position N1 ; le reliquat reste dans le tampon. Le membre dont
provient G6 est l’acheteur, le parrain réel et le propriétaire des positions.

L’ancien repositionnement automatique de G6 au N1 est supprimé. Une position achetée ne crée pas de
nouveau compte utilisateur.


## 16. Surplus de gaz
Le traitement quotidien a lieu à 23 h GMT, soit minuit à Kinshasa. Le système examine la réserve
disponible, la consommation de gaz et les demandes en attente. Les comptes financés doivent attendre
depuis au moins sept jours, les plus anciens d’abord. Une affectation de 20 % du budget de gaz prévu
finance cette file, dans le respect des besoins de fonctionnement ; le reliquat prévu revient à la racine.


## 17. Administration
Le tableau de bord de supervision présente les comptes en attente, les réserves, les transactions, les
anomalies et l’état des automatisations. L’administrateur peut ajouter des fonds au tampon pour
résorber les attentes, sans pouvoir modifier les bénéficiaires, détourner les fonds affectés ou contourner
l’éligibilité.


## 18. Tableau de bord utilisateur
Il présente le compte, les positions, la progression, le badge de niveau, les financements, les gains et les
invitations. Il distingue les filleuls directs inscrits des filleuls directs actifs. Les termes « filleuls propres »,
« filleuls personnels » et « filleuls majeurs » sont abandonnés. Les comptes permanents affichent leur
statut : racine ou Leader du prélancement.

## 19. Fin du parcours N12
La position concernée est clôturée, pas le compte. La racine et les 50 Leaders gardent leur statut
permanent. Les autres positions du même utilisateur poursuivent leur parcours.


## 20. Sécurité et intégrité
Le système empêche le double paiement, la double attribution d’un emplacement, la modification des
UUID de référence, le changement arbitraire de généalogie et la création frauduleuse de statuts Leader.
Les opérations financières sont traçables et rapprochées des transactions blockchain. Le backend ne
peut pas contourner les garanties financières du smart contrat.


## 21. Contrôle hebdomadaire de conformité
Chaque semaine, un bilan compare le référentiel aux modifications du code et aux résultats des tests :
FIFO, Follow Me, Roll-Up, invitations, tampon, ponctions, seuils, permanence des comptes et parcours
N1 à N12.


## 22. État de l’implémentation au 24 décembre 2026
 Fonctionnalité                                           État

 Importation des 51 UUID                                  Effectuée et vérifiée

 Registre privé des UUID                                  Sécurisé

 Protection de la racine                                  Implémentée

 Protection des 50 Leaders                                Capacité implémentée en base

 Reconnaissance automatique des Leaders                   À implémenter

 Association des UUID Point Focal et Matrix               À implémenter

 Suppression de « filleuls majeurs »                      Corrigée sur GitHub

 Déploiement de cette correction sur Cloudflare           Non vérifié

 Compteurs de filleuls actifs                             À vérifier

 Parcours hybride complet N1 à N12                        À valider par les tests

 Noms et badges des niveaux                               À implémenter


Architecture hybride sécurisée : adoptée ; implémentation et tests non validés. Aucun déploiement Mainnet avant validation technique, financière et réglementaire.

## 23. Points à confirmer
    1. Leaders et seuils : une règle antérieure exemptait les 50 Leaders des seuils de filleuls ; la version
       actuelle dit que leur statut ne les dispense pas automatiquement.
    2. G1 du N2 au N11 : une règle antérieure prévoyait que G1 achète autant de positions N1 que le
       numéro du niveau, le reste étant un crédit pour le membre. Est-elle maintenue ?

## 3. Règle des 20 % : une version antérieure réservait 20 % de la consommation du jour pour le
      lendemain et finançait la file avec le surplus ; la section 16 affecte les 20 % à la file.
   4. Follow Me : modalités techniques à détailler.
   5. Identité visuelle : couleurs et symboles des douze niveaux.

La progression dépend des financements réellement disponibles. La viabilité économique et la
conformité réglementaire du modèle doivent être évaluées avant tout lancement avec des fonds réels.