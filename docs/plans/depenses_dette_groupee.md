# Plan d'implémentation — Dépense « dette groupée » (« X doit 11,6 € à A, B, C, D, E »)

## Résumé fonctionnel

- Dans le formulaire de création/édition d'une ligne du poste de dépenses, l'utilisateur choisit le **type de ligne** : « Dépense » (comportement actuel) ou **« Dette »**.
- En mode « Dette », le formulaire demande :
  - un **débiteur** (X) — sélecteur unique, rôle tenu aujourd'hui par « payé par » ;
  - un ou plusieurs **créanciers** (A, B, C…) — multi-sélection, rôle tenu aujourd'hui par « participants » ;
  - un **montant total dû** et une **répartition** : égale entre créanciers (défaut) ou montants personnalisés par créancier (réutilise le `splitMode` custom existant) ;
  - libellé, icône, devise, date — inchangés.
- Résultat : **une seule ligne** dans le poste, au lieu de N lignes « A a payé 11,6 € pour X ». Exemple : « X doit 58,00 € à A, B, C, D, E » (11,60 € chacun).
- La ligne s'affiche différemment dans la liste : « X doit … à A, B, C… » au lieu de « A a payé … pour … ».
- **Soldes et remboursements suggérés** : la dette impacte les soldes nets comme N dépenses miroir — X perd le montant total, chaque créancier gagne sa part. Les suggestions de remboursement existantes continuent de fonctionner sans changement.
- Édition/suppression d'une dette : mêmes droits qu'une dépense (membre du voyage, poste non verrouillé).
- Hors scope : dettes hors voyage, récurrence. Le cas « X doit à A mais pas à B » est déjà couvert par la sélection des créanciers.

## Règles métier

- Montant total > 0, au moins 1 créancier.
- Split custom : somme des parts = montant total (tolérance 0,02 €, comme pour les dépenses).
- Une dette ne peut pas être marquée « remboursement effectué » (les `settlement` restent le seul `operationType` interdit en écriture client).

## Partie technique

### Modèle de données (additif, aucune migration)

`lib/features/expenses/data/expense.dart`

- Ajouter `debt` à l'enum `ExpenseOperationType` + parsing/sérialisation (`'debt'`).
- **Réutilisation des champs existants** : pour une dette, `paidBy` = débiteur, `participantIds` = créanciers, `participantShares` = part due à chaque créancier. Aucun nouveau champ Firestore.

### Calcul des soldes (Cloud Functions)

- `functions/expense_settlement.js` — `computeBalances()` : branche `operationType === 'debt'` → `bucket[paidBy] -= amount`, chaque participant `+= share` (miroir de la dépense). `computeGroupSummary()` : décider si les dettes entrent dans le total du poste (recommandé : oui) ou sont ignorées comme les settlements.
- `scripts/expense_settlement.js` : même branche — la synchro avec la copie Functions est imposée par le commentaire en tête de chaque fichier.
- `functions/expense_settlement_recalc.js` : aucun changement de skip — le trigger ne skippe que `settlement` ; une écriture `debt` relance déjà le recalcul des soldes/suggestions du poste.

### Règles Firestore

`firestore.rules`, `match /expenses/{expenseId}` (~ligne 802) : seules les écritures `settlement` sont bloquées → **aucun changement requis** pour `debt`. Vérifier qu'aucune validation de forme stricte des documents n'existe par ailleurs.

### Repository Flutter

`lib/features/expenses/data/expenses_repository.dart`

- `addExpense()` / `updateExpense()` : paramètre `operationType` (défaut `expense`) ; en mode dette, `paidBy` = débiteur et `participantIds` = créanciers (validations identiques, dont la somme des parts).
- `TripExpense.toCreateMap()` : sérialiser `operationType: 'debt'`.

### UI

- `presentation/expense_editor_pages.dart` (`AddExpensePage`, `ExpenseDetailsPage`, `_ExpenseFormBody`) : sélecteur de type Dépense/Dette ; en mode dette, libellés « Doit à / Créanciers » ; `_SplitToggle` et la répartition custom réutilisés tels quels.
- `presentation/trip_expenses_page.dart` (`_ExpenseCard` ~ligne 2282, `_ExpensePostPanel` ~ligne 798) : rendu « X doit … à … » ; part du viewer = part créancière ou montant dû selon son rôle ; exclure les dettes du total « payé par » si `computeGroupSummary` les exclut.
- `presentation/expense_format.dart` : libellé formaté pour une dette.

### Internationalisation

- `lib/l10n/app_fr.arb`, `app_fr_FR.arb`, `app_en.arb`, `app_en_US.arb` : clés « Dette », « Doit à », « Créanciers », messages d'erreur.

### Tests

- `functions/expense_settlement.test.js` : tests unitaires de `computeBalances` avec lignes `debt` (split égal, custom, multi-devises, cumul dépense + dette).
- `test/features/expenses/` : round-trip de parsing `TripExpense` pour `debt`, validations du repository.
- Test manuel : créer « X doit 11,6 € à A..E », vérifier soldes (X −58,00, chaque créancier +11,60) et suggestions de remboursement.

### Ordre de livraison conseillé

1. Modèle Dart + parsing → 2. Cloud Functions + script sync + tests → 3. Repository → 4. UI + i18n → 5. Tests de bout en bout.

### Risques / points d'attention

- Sémantique inversée de `paidBy` selon le type de ligne : à documenter dans le dartdoc de `TripExpense` et à nommer clairement dans l'UI.
- Double implémentation `functions/expense_settlement.js` / `scripts/expense_settlement.js` à synchroniser.
- Traitement des dettes dans les totaux du poste (`computeGroupSummary` exclut tout ce qui n'est pas `expense`) : à trancher explicitement.
- Rétrocompatibilité : les lignes sans `operationType` sont parsées comme `expense` (comportement actuel, inchangé).
