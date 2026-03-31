import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FirestoreService {
  final _db = FirebaseFirestore.instance;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference get _receipts =>
      _db.collection('users').doc(_uid).collection('receipts');

  Future<void> saveReceipt({
    required Map<String, String> extractedData,
    required String rawText,
  }) async {
    if (_uid == null) return;
    await _receipts.add({
      'extractedData': extractedData,
      'rawText': rawText,
      'scannedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot> getReceiptsStream() {
    return _receipts.orderBy('scannedAt', descending: true).snapshots();
  }

  Future<void> deleteReceipt(String docId) async {
    await _receipts.doc(docId).delete();
  }
}
