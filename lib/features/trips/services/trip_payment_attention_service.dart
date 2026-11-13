import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/trip.dart';
import 'trip_expense_payment_service.dart';
import 'trip_members_service.dart';

/// Watches the user's accessible trip budgets, independently of the active
/// navigation tab. A single unread invitation/payment dot can use this stream.
class TripPaymentAttentionService {
  Stream<bool> watch(Stream<List<Trip>> trips) {
    final db = FirebaseFirestore.instance;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final watches = <String, _TripAttentionWatch>{};
    StreamSubscription<List<Trip>>? tripsSubscription;
    late final StreamController<bool> controller;
    bool? last;
    var stopped = false;

    void emit() {
      if (stopped || controller.isClosed) return;
      final attention = watches.values.any((watch) => watch.hasAttention);
      if (last == attention) return;
      last = attention;
      controller.add(attention);
    }

    void sync(List<Trip> currentTrips) {
      if (stopped) return;
      final eligible = currentTrips.where((trip) => trip.canReadExpenses)
          .map((trip) => trip.id).toSet();
      for (final id in watches.keys.toList()) {
        if (!eligible.contains(id)) {
          watches.remove(id)?.dispose();
        }
      }
      for (final id in eligible) {
        if (!watches.containsKey(id)) {
          final watcher = _TripAttentionWatch(
            ref: db.collection('trips').doc(id),
            uid: uid,
            onChanged: emit,
          );
          watches[id] = watcher;
          watcher.start();
        }
      }
      emit();
    }

    controller = StreamController<bool>(
      onListen: () {
        emit();
        tripsSubscription = trips.listen(sync, onError: (Object error) {
          // A failure must not hide invitations or keep stale payment dots.
          sync(const []);
        });
      },
      onCancel: () async {
        stopped = true;
        for (final watcher in watches.values) {
          watcher.dispose();
        }
        watches.clear();
        await tripsSubscription?.cancel();
      },
    );
    return controller.stream;
  }
}

class _TripAttentionWatch {
  _TripAttentionWatch({
    required this.ref,
    required this.uid,
    required this.onChanged,
  });

  final DocumentReference<Map<String, dynamic>> ref;
  final String? uid;
  final void Function() onChanged;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _tripSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _expenseSub;
  Map<String, dynamic>? _tripData;
  List<Map<String, dynamic>>? _expenses;
  bool hasAttention = false;
  bool _disposed = false;
  int _expenseGeneration = 0;

  void start() {
    _tripSub = ref.snapshots().listen((snapshot) {
      if (_disposed) return;
      final data = snapshot.data();
      if (data == null || !Trip.fromMap(ref.id, data).canReadExpenses) {
        _clear();
        return;
      }
      _tripData = data;
      if (_expenseSub == null) {
        final generation = ++_expenseGeneration;
        _expenseSub = ref.collection('expenses').snapshots().listen((snapshot) {
          if (_disposed || generation != _expenseGeneration) return;
          _expenses = snapshot.docs.map((doc) => doc.data()).toList();
          _recalculate();
        }, onError: (Object error) {
          if (_disposed || generation != _expenseGeneration) return;
          _expenses = null;
          _recalculate();
        });
      }
      _recalculate();
    }, onError: (Object error) {
      if (!_disposed) _clear();
    });
  }

  void _recalculate() {
    if (_disposed) return;
    final data = _tripData;
    final expenses = _expenses;
    if (data == null || expenses == null) {
      hasAttention = false;
    } else {
      final trip = Trip.fromMap(ref.id, data);
      final members = TripMembersService().fromTripData(data);
      hasAttention = trip.canReadExpenses && expenses.any((expense) =>
          needsPaymentAttention(expense, members, uid,
              canConfirm: trip.canEditExpenses));
    }
    onChanged();
  }

  void _clear() {
    _tripData = null;
    _expenses = null;
    _expenseGeneration++;
    _expenseSub?.cancel();
    _expenseSub = null;
    _recalculate();
  }

  void dispose() {
    _disposed = true;
    _tripSub?.cancel();
    _expenseSub?.cancel();
  }
}
