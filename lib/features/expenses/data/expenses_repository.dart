import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planerz/core/firebase/firebase_functions_region.dart';
import 'package:planerz/features/expenses/data/expense.dart';
import 'package:planerz/features/expenses/data/expense_group.dart';
import 'package:planerz/features/expenses/data/expense_icon_catalog.dart';
import 'package:planerz/features/expenses/data/expense_group_state.dart';
import 'package:planerz/features/expenses/data/expense_group_summary.dart';
import 'package:planerz/features/expenses/data/expenses_states.dart';
import 'package:planerz/features/expenses/data/group_balance.dart';
import 'package:planerz/features/expenses/data/suggested_reimbursement.dart';
import 'package:planerz/features/trips/data/trip.dart';
import 'package:planerz/features/trips/data/trip_permission_helpers.dart';
import 'package:planerz/features/trips/data/trip_permissions.dart';

final expensesRepositoryProvider = Provider<ExpensesRepository>((ref) {
  return ExpensesRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
  );
});

/// Live expense posts for a trip, newest first.
final tripExpenseGroupsStreamProvider =
    StreamProvider.autoDispose.family<List<TripExpenseGroup>, String>(
        (ref, tripId) {
  return ref.watch(expensesRepositoryProvider).watchTripExpenseGroups(tripId);
});

/// Live list of expenses for a trip, newest first.
final tripExpensesStreamProvider =
    StreamProvider.autoDispose.family<List<TripExpense>, String>((ref, tripId) {
  return ref.watch(expensesRepositoryProvider).watchTripExpenses(tripId);
});

typedef ExpenseGroupScope = ({String tripId, String groupId});

final expenseGroupBalancesStreamProvider = StreamProvider.autoDispose
    .family<List<GroupBalance>, ExpenseGroupScope>((ref, scope) {
  return ref
      .watch(expensesRepositoryProvider)
      .watchGroupBalances(scope.tripId, scope.groupId);
});

final expenseGroupSuggestedReimbursementsStreamProvider =
    StreamProvider.autoDispose
        .family<List<SuggestedReimbursement>, ExpenseGroupScope>((ref, scope) {
  return ref.watch(expensesRepositoryProvider).watchGroupSuggestedReimbursements(
        scope.tripId,
        scope.groupId,
      );
});

final expenseGroupSummaryStreamProvider = StreamProvider.autoDispose
    .family<ExpenseGroupSummary?, ExpenseGroupScope>((ref, scope) {
  return ref
      .watch(expensesRepositoryProvider)
      .watchGroupExpenseSummary(scope.tripId, scope.groupId);
});

/// Live trip-wide expense settings (notifications) for a trip.
final tripExpensesStatesStreamProvider =
    StreamProvider.autoDispose.family<TripExpensesStates, String>((ref, tripId) {
  return ref.watch(expensesRepositoryProvider).watchExpensesStates(tripId);
});

/// Live lock state for a single expense post.
final expenseGroupStateStreamProvider = StreamProvider.autoDispose
    .family<TripExpenseGroupState, ExpenseGroupScope>((ref, scope) {
  return ref.watch(expensesRepositoryProvider).watchExpenseGroupState(
        scope.tripId,
        scope.groupId,
      );
});

class ExpensesRepository {
  ExpensesRepository({
    required this.firestore,
    required this.auth,
    FirebaseFunctions? functions,
  }) : _functions = functions ??
            FirebaseFunctions.instanceFor(region: kFirebaseFunctionsRegion);

  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> _expenseGroupsCol(String tripId) {
    return firestore.collection('trips').doc(tripId).collection('expenseGroups');
  }

  CollectionReference<Map<String, dynamic>> _expensesCol(String tripId) {
    return firestore.collection('trips').doc(tripId).collection('expenses');
  }

  DocumentReference<Map<String, dynamic>> _expensesStatesDoc(String tripId) {
    return firestore
        .collection('trips')
        .doc(tripId.trim())
        .collection('expenses_states')
        .doc(kTripExpensesStatesDocId);
  }

  DocumentReference<Map<String, dynamic>> _expenseGroupStateDoc(
    String tripId,
    String groupId,
  ) {
    return _expenseGroupsCol(tripId)
        .doc(groupId.trim())
        .collection('state')
        .doc(kExpenseGroupStateDocId);
  }

  Stream<TripExpensesStates> watchExpensesStates(String tripId) {
    final cleanId = tripId.trim();
    if (cleanId.isEmpty) {
      return Stream.value(TripExpensesStates.defaults);
    }
    return _expensesStatesDoc(cleanId).snapshots().map((snap) {
      if (!snap.exists) return TripExpensesStates.defaults;
      return TripExpensesStates.fromMap(snap.data() ?? const {});
    });
  }

  Stream<TripExpenseGroupState> watchExpenseGroupState(
    String tripId,
    String groupId,
  ) {
    final cleanTripId = tripId.trim();
    final cleanGroupId = groupId.trim();
    if (cleanTripId.isEmpty || cleanGroupId.isEmpty) {
      return Stream.value(TripExpenseGroupState.defaults);
    }
    return _expenseGroupStateDoc(cleanTripId, cleanGroupId).snapshots().map((snap) {
      if (!snap.exists) return TripExpenseGroupState.defaults;
      return TripExpenseGroupState.fromMap(snap.data() ?? const {});
    });
  }

  Future<void> setExpensesUiLocked({
    required String tripId,
    required String groupId,
    required bool locked,
  }) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Utilisateur non connecte');

    final cleanTripId = tripId.trim();
    final cleanGroupId = groupId.trim();
    if (cleanTripId.isEmpty) throw StateError('Voyage invalide');
    if (cleanGroupId.isEmpty) throw StateError('Poste invalide');

    await _expenseGroupStateDoc(cleanTripId, cleanGroupId).set(
      <String, dynamic>{
        'expensesLocked': locked,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': user.uid,
      },
      SetOptions(merge: true),
    );
  }

  Future<void> setExpensesNotificationsEnabled({
    required String tripId,
    required bool enabled,
  }) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Utilisateur non connecte');

    final cleanTripId = tripId.trim();
    if (cleanTripId.isEmpty) throw StateError('Voyage invalide');

    await _expensesStatesDoc(cleanTripId).set(
      <String, dynamic>{
        'expensesNotificationsEnabled': enabled,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': user.uid,
      },
      SetOptions(merge: true),
    );
  }

  Future<Trip> _requireTrip(String tripId) async {
    final snap = await firestore.collection('trips').doc(tripId).get();
    if (!snap.exists) {
      throw StateError('Voyage introuvable');
    }
    final data = snap.data();
    if (data == null) {
      throw StateError('Voyage introuvable');
    }
    return Trip.fromMap(snap.id, data);
  }

  Future<String?> _resolveCurrentUserMemberId(
    String tripId,
    String userId,
  ) async {
    final snap = await firestore
        .collection('trips')
        .doc(tripId)
        .collection('participants')
        .where('userId', isEqualTo: userId)
        .limit(1)
        .get();
    return snap.docs.isEmpty ? null : snap.docs.first.id;
  }

  void _ensureTripMemberExpenseRole({
    required Trip trip,
    required String userId,
    required TripPermissionRole minRole,
  }) {
    final callerRole = resolveTripPermissionRole(
      trip: trip,
      userId: userId,
    );
    final isMember = trip.memberUserIds.contains(userId);
    if (!isMember ||
        !isTripRoleAllowed(currentRole: callerRole, minRole: minRole)) {
      throw StateError('Droits insuffisants pour cette action');
    }
  }

  Stream<List<TripExpenseGroup>> watchTripExpenseGroups(String tripId) {
    final cleanId = tripId.trim();
    if (cleanId.isEmpty) {
      return Stream.value(const <TripExpenseGroup>[]);
    }

    return _expenseGroupsCol(cleanId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(TripExpenseGroup.fromDoc).toList());
  }

  Stream<List<GroupBalance>> watchGroupBalances(String tripId, String groupId) {
    final cleanTripId = tripId.trim();
    final cleanGroupId = groupId.trim();
    if (cleanTripId.isEmpty || cleanGroupId.isEmpty) {
      return Stream.value(const <GroupBalance>[]);
    }
    return _expenseGroupsCol(cleanTripId)
        .doc(cleanGroupId)
        .collection('balances')
        .snapshots()
        .map((snap) => snap.docs.map(GroupBalance.fromDoc).toList());
  }

  Stream<List<SuggestedReimbursement>> watchGroupSuggestedReimbursements(
    String tripId,
    String groupId,
  ) {
    final cleanTripId = tripId.trim();
    final cleanGroupId = groupId.trim();
    if (cleanTripId.isEmpty || cleanGroupId.isEmpty) {
      return Stream.value(const <SuggestedReimbursement>[]);
    }
    return _expenseGroupsCol(cleanTripId)
        .doc(cleanGroupId)
        .collection('suggestedReimbursements')
        .snapshots()
        .map((snap) => snap.docs.map(SuggestedReimbursement.fromDoc).toList());
  }

  Stream<ExpenseGroupSummary?> watchGroupExpenseSummary(
    String tripId,
    String groupId,
  ) {
    final cleanTripId = tripId.trim();
    final cleanGroupId = groupId.trim();
    if (cleanTripId.isEmpty || cleanGroupId.isEmpty) {
      return Stream.value(null);
    }
    return _expenseGroupsCol(cleanTripId)
        .doc(cleanGroupId)
        .collection('summary')
        .doc('current')
        .snapshots()
        .map((snap) {
      if (!snap.exists) return null;
      return ExpenseGroupSummary.fromDoc(snap);
    });
  }

  Stream<List<TripExpense>> watchTripExpenses(String tripId) {
    final cleanId = tripId.trim();
    if (cleanId.isEmpty) {
      return Stream.value(const <TripExpense>[]);
    }

    return _expensesCol(cleanId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(TripExpense.fromDoc).toList());
  }

  Future<void> addExpenseGroup({
    required String tripId,
    required String title,
    required List<String> visibleToMemberIds,
    String icon = kDefaultExpensePostIconKey,
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non connecte');
    }

    final cleanTripId = tripId.trim();
    if (cleanTripId.isEmpty) {
      throw StateError('Voyage invalide');
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw StateError('Nom du poste obligatoire');
    }

    final visibleTo = visibleToMemberIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    if (visibleTo.isEmpty) {
      throw StateError('Au moins une personne doit voir le poste');
    }

    final trip = await _requireTrip(cleanTripId);
    _ensureTripMemberExpenseRole(
      trip: trip,
      userId: user.uid,
      minRole: trip.expensesPermissions.createExpensePostMinRole,
    );

    final cleanIcon = icon.trim().isEmpty ? kDefaultExpensePostIconKey : icon.trim();

    await _expenseGroupsCol(cleanTripId).add({
      'title': cleanTitle,
      'icon': cleanIcon,
      'visibleToMemberIds': visibleTo,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': user.uid,
    });
  }

  Future<void> updateExpenseGroup({
    required String tripId,
    required String groupId,
    required String title,
    required List<String> visibleToMemberIds,
    String icon = kDefaultExpensePostIconKey,
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non connecte');
    }

    final cleanTripId = tripId.trim();
    final cleanGroupId = groupId.trim();
    if (cleanTripId.isEmpty || cleanGroupId.isEmpty) {
      throw StateError('Parametres invalides');
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw StateError('Nom du poste obligatoire');
    }

    final visibleTo = visibleToMemberIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    if (visibleTo.isEmpty) {
      throw StateError('Au moins une personne doit voir le poste');
    }

    final trip = await _requireTrip(cleanTripId);
    final groupSnap = await _expenseGroupsCol(cleanTripId).doc(cleanGroupId).get();
    if (!groupSnap.exists) {
      throw StateError('Poste introuvable');
    }
    final existingGroup = TripExpenseGroup.fromDoc(groupSnap);
    final memberDocId = await _resolveCurrentUserMemberId(cleanTripId, user.uid);
    if (!existingGroup.isVisibleTo(memberDocId)) {
      throw StateError('Poste introuvable ou non visible');
    }
    _ensureTripMemberExpenseRole(
      trip: trip,
      userId: user.uid,
      minRole: trip.expensesPermissions.editExpensePostMinRole,
    );

    final cleanIcon = icon.trim().isEmpty ? kDefaultExpensePostIconKey : icon.trim();

    await _expenseGroupsCol(cleanTripId).doc(cleanGroupId).update({
      'title': cleanTitle,
      'icon': cleanIcon,
      'visibleToMemberIds': visibleTo,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': user.uid,
    });
  }

  Future<void> deleteExpenseGroup({
    required String tripId,
    required String groupId,
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non connecte');
    }

    final cleanTripId = tripId.trim();
    final cleanGroupId = groupId.trim();
    if (cleanTripId.isEmpty || cleanGroupId.isEmpty) {
      throw StateError('Parametres invalides');
    }

    final trip = await _requireTrip(cleanTripId);
    final groupSnap = await _expenseGroupsCol(cleanTripId).doc(cleanGroupId).get();
    if (!groupSnap.exists) {
      throw StateError('Poste introuvable');
    }
    final existingGroup = TripExpenseGroup.fromDoc(groupSnap);
    final memberDocId = await _resolveCurrentUserMemberId(cleanTripId, user.uid);
    if (!existingGroup.isVisibleTo(memberDocId)) {
      throw StateError('Poste introuvable ou non visible');
    }
    _ensureTripMemberExpenseRole(
      trip: trip,
      userId: user.uid,
      minRole: trip.expensesPermissions.deleteExpensePostMinRole,
    );

    final callable = _functions.httpsCallable('deleteExpenseGroup');
    await callable.call<Map<String, dynamic>>({
      'tripId': cleanTripId,
      'groupId': cleanGroupId,
    });
  }

  Future<String> markExpenseReimbursementPaid({
    required String tripId,
    required String groupId,
    required String fromParticipantId,
    required String toParticipantId,
    required double amount,
    required String currency,
  }) async {
    final callable = _functions.httpsCallable('markExpenseReimbursementPaid');
    final result = await callable.call<Map<String, dynamic>>({
      'tripId': tripId.trim(),
      'groupId': groupId.trim(),
      'fromParticipantId': fromParticipantId.trim(),
      'toParticipantId': toParticipantId.trim(),
      'amount': amount,
      'currency': currency.trim().toUpperCase(),
    });
    final expenseId = result.data['expenseId']?.toString().trim() ?? '';
    if (expenseId.isEmpty) {
      throw StateError('Réponse serveur invalide');
    }
    return expenseId;
  }

  Future<void> unmarkExpenseReimbursementPaid({
    required String tripId,
    required String groupId,
    required String expenseId,
  }) async {
    final callable = _functions.httpsCallable('unmarkExpenseReimbursementPaid');
    await callable.call<Map<String, dynamic>>({
      'tripId': tripId.trim(),
      'groupId': groupId.trim(),
      'expenseId': expenseId.trim(),
    });
  }

  Future<void> refreshExpenseGroupSettlement({
    required String tripId,
    required String groupId,
  }) async {
    final callable =
        _functions.httpsCallable('refreshExpenseGroupSettlement');
    await callable.call<Map<String, dynamic>>({
      'tripId': tripId.trim(),
      'groupId': groupId.trim(),
    });
  }

  /// Creates an expense and returns the id of the new document.
  Future<String> addExpense({
    required String tripId,
    required String groupId,
    required String title,
    required double amount,
    required String currency,
    required String paidBy,
    required List<String> participantIds,
    required DateTime expenseDate,
    String icon = kDefaultExpenseIconKey,
    ExpenseSplitMode splitMode = ExpenseSplitMode.equal,
    Map<String, double>? participantShares,
    ExpenseOperationType operationType = ExpenseOperationType.expense,
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non connecte');
    }

    if (operationType == ExpenseOperationType.settlement) {
      throw StateError('Type de ligne non autorise en ecriture client');
    }

    final cleanTripId = tripId.trim();
    if (cleanTripId.isEmpty) {
      throw StateError('Voyage invalide');
    }

    final cleanGroupId = groupId.trim();
    if (cleanGroupId.isEmpty) {
      throw StateError('Poste invalide');
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw StateError('Libelle obligatoire');
    }
    if (amount <= 0) {
      throw StateError('Montant invalide');
    }

    final cleanCurrency = currency.trim().toUpperCase();
    if (!kSupportedExpenseCurrencies.contains(cleanCurrency)) {
      throw StateError('Devise non supportee (EUR ou USD)');
    }

    final cleanPaidBy = paidBy.trim();
    if (cleanPaidBy.isEmpty) {
      throw StateError('Payeur invalide');
    }

    final participants = participantIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    if (participants.isEmpty) {
      throw StateError('Au moins un participant');
    }

    final cleanIcon = icon.trim().isEmpty ? kDefaultExpenseIconKey : icon.trim();
    Map<String, double>? customShares;
    if (splitMode == ExpenseSplitMode.customAmounts) {
      customShares = <String, double>{};
      var sum = 0.0;
      for (final id in participants) {
        final share = (participantShares ?? const {})[id] ?? 0.0;
        if (share < 0) {
          throw StateError('Part invalide');
        }
        customShares[id] = share;
        sum += share;
      }
      if ((sum - amount).abs() > 0.02) {
        throw StateError('Somme des parts invalide');
      }
    }

    final draft = TripExpense(
      id: '',
      groupId: cleanGroupId,
      title: cleanTitle,
      amount: amount,
      currency: cleanCurrency,
      paidBy: cleanPaidBy,
      participantIds: participants,
      icon: cleanIcon,
      createdAt: DateTime.now(),
      expenseDate: DateTime(
        expenseDate.year,
        expenseDate.month,
        expenseDate.day,
      ),
      createdBy: user.uid,
      operationType: operationType,
      splitMode: splitMode,
      participantShares: customShares ?? const {},
    );

    final docRef = await _expensesCol(cleanTripId).add(
      draft.toCreateMap(
        paidBy: cleanPaidBy,
        createdBy: user.uid,
        groupId: cleanGroupId,
      ),
    );
    return docRef.id;
  }

  Future<void> updateExpense({
    required String tripId,
    required String expenseId,
    required String title,
    required double amount,
    required String currency,
    required String paidBy,
    required List<String> participantIds,
    required DateTime expenseDate,
    String icon = kDefaultExpenseIconKey,
    ExpenseSplitMode splitMode = ExpenseSplitMode.equal,
    Map<String, double>? participantShares,
    ExpenseOperationType operationType = ExpenseOperationType.expense,
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non connecte');
    }

    if (operationType == ExpenseOperationType.settlement) {
      throw StateError('Type de ligne non autorise en ecriture client');
    }

    final cleanTripId = tripId.trim();
    final cleanExpenseId = expenseId.trim();
    if (cleanTripId.isEmpty || cleanExpenseId.isEmpty) {
      throw StateError('Parametres invalides');
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw StateError('Libelle obligatoire');
    }
    if (amount <= 0) {
      throw StateError('Montant invalide');
    }

    final cleanCurrency = currency.trim().toUpperCase();
    if (!kSupportedExpenseCurrencies.contains(cleanCurrency)) {
      throw StateError('Devise non supportee (EUR ou USD)');
    }

    final cleanPaidBy = paidBy.trim();
    if (cleanPaidBy.isEmpty) {
      throw StateError('Payeur invalide');
    }

    final participants = participantIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    if (participants.isEmpty) {
      throw StateError('Au moins un participant');
    }

    final cleanIcon = icon.trim().isEmpty ? kDefaultExpenseIconKey : icon.trim();

    final update = <String, dynamic>{
      'title': cleanTitle,
      'amount': amount,
      'currency': cleanCurrency,
      'operationType': operationType == ExpenseOperationType.debt
          ? 'debt'
          : 'expense',
      'paidBy': cleanPaidBy,
      'participantIds': participants,
      'icon': cleanIcon,
      'expenseDate': Timestamp.fromDate(
        DateTime(expenseDate.year, expenseDate.month, expenseDate.day),
      ),
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': user.uid,
    };

    if (splitMode == ExpenseSplitMode.customAmounts) {
      update['splitMode'] = 'custom';
      update['participantShares'] = {
        for (final id in participants)
          id: (participantShares ?? const {})[id] ?? 0.0,
      };
    } else {
      update['splitMode'] = 'equal';
      update['participantShares'] = FieldValue.delete();
    }

    await _expensesCol(cleanTripId).doc(cleanExpenseId).update(update);
  }

  Future<void> deleteExpense({
    required String tripId,
    required String expenseId,
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non connecte');
    }

    final cleanTripId = tripId.trim();
    final cleanExpenseId = expenseId.trim();
    if (cleanTripId.isEmpty || cleanExpenseId.isEmpty) {
      throw StateError('Parametres invalides');
    }

    await _expensesCol(cleanTripId).doc(cleanExpenseId).delete();
  }

}
