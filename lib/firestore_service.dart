import 'package:cloud_firestore/cloud_firestore.dart';

class FirestoreService {
  final _db = FirebaseFirestore.instance;

  /// STREAM 1: Returns a stream of complaint counts, categorized by status.
  /// Used for the dashboard/summary page.
  Stream<Map<String, int>> getComplaintCountsStream() {
    return _db.collection('complaints').snapshots().map((snapshot) {
      int total = 0, pending = 0, inProgress = 0, resolved = 0;
      for (var doc in snapshot.docs) {
        final status = doc.data()['status'] as String?;
        total++;
        switch (status) {
          case 'Pending': pending++; break;
          case 'In Progress': inProgress++; break;
          case 'Resolved': resolved++; break;
        }
      }
      return {
        'total': total, 'pending': pending, 'In Progress': inProgress, 'resolved': resolved,
      };
    });
  }

  /// STREAM 2: Returns a stream of all complaint documents.
  /// Used for the page that lists all the actual complaints.
  Stream<QuerySnapshot> getComplaintsStream() {
    return _db.collection('complaints').orderBy('submittedAt', descending: true).snapshots();
  }
}