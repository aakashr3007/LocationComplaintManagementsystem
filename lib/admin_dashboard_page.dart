import 'dart:io';
import 'package:LBDC/home_page.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// -----------------------------------------------------------
//  Computer Science Department Complaint Data Model
// -----------------------------------------------------------
class Complaint {
  final String id;
  final String title;
  final String description;
  final String status;
  final String? imagePath;
  final String? location;
  final String submittedBy;
  final DateTime submittedAt;
  final String? roomNumber;
  final String? building;
  final List<ComplaintResponse>? responses;

  Complaint({
    required this.id,
    required this.title,
    required this.description,
    this.status = 'Pending',
    this.imagePath,
    this.location,
    required this.submittedBy,
    required this.submittedAt,
    this.roomNumber,
    this.building,
    this.responses,
  });

  factory Complaint.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

    // Parse responses if they exist
    List<ComplaintResponse> responses = [];
    if (data['responses'] != null) {
      responses = (data['responses'] as List)
          .map((response) => ComplaintResponse.fromMap(response))
          .toList();
    }

    return Complaint(
      id: doc.id,
      title: data['title'] ?? '',
      description: data['description'] ?? '',
      status: data['status'] ?? 'Pending',
      imagePath: data['imagePath'],
      location: data['location'],
      submittedBy: data['submittedBy'] ?? 'Unknown User',
      submittedAt: (data['submittedAt'] as Timestamp).toDate(),
      roomNumber: data['roomNumber'],
      building: data['building'],
      responses: responses,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'description': description,
      'status': status,
      'imagePath': imagePath,
      'location': location,
      'submittedBy': submittedBy,
      'submittedAt': submittedAt,
      'roomNumber': roomNumber,
      'building': building,
      'responses': responses?.map((response) => response.toMap()).toList(),
    };
  }
}

// -----------------------------------------------------------
//  Complaint Response Data Model
// -----------------------------------------------------------
class ComplaintResponse {
  final String id;
  final String responseText;
  final String respondedBy;
  final DateTime respondedAt;
  final String? adminNote;

  ComplaintResponse({
    required this.id,
    required this.responseText,
    required this.respondedBy,
    required this.respondedAt,
    this.adminNote,
  });

  factory ComplaintResponse.fromMap(Map<String, dynamic> data) {
    return ComplaintResponse(
      id: data['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      responseText: data['responseText'] ?? '',
      respondedBy: data['respondedBy'] ?? 'Unknown Admin',
      respondedAt: (data['respondedAt'] as Timestamp).toDate(),
      adminNote: data['adminNote'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'responseText': responseText,
      'respondedBy': respondedBy,
      'respondedAt': respondedAt,
      'adminNote': adminNote,
    };
  }
}

// -----------------------------------------------------------
//  Feedback Data Model
// -----------------------------------------------------------
class UserFeedback {
  final String id;
  final String feedbackText;
  final String submittedBy;
  final DateTime submittedAt;
  final String category;
  final double rating;
  final String? userEmail;
  final String? userRole;
  final String status;

  UserFeedback({
    required this.id,
    required this.feedbackText,
    required this.submittedBy,
    required this.submittedAt,
    this.category = 'General',
    this.rating = 0.0,
    this.userEmail,
    this.userRole,
    this.status = 'New',
  });

  factory UserFeedback.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

    return UserFeedback(
      id: doc.id,
      feedbackText: data['feedbackText'] ?? '',
      submittedBy: data['submittedBy'] ?? 'Anonymous',
      submittedAt: (data['submittedAt'] as Timestamp).toDate(),
      category: data['category'] ?? 'General',
      rating: (data['rating'] ?? 0.0).toDouble(),
      userEmail: data['userEmail'],
      userRole: data['userRole'],
      status: data['status'] ?? 'New',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'feedbackText': feedbackText,
      'submittedBy': submittedBy,
      'submittedAt': submittedAt,
      'category': category,
      'rating': rating,
      'userEmail': userEmail,
      'userRole': userRole,
      'status': status,
    };
  }
}

// -----------------------------------------------------------
//  Firestore Service for CS Department Complaints & Feedback
// -----------------------------------------------------------
class CSFirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Stream for all CS department complaints
  Stream<QuerySnapshot> getComplaintsStream() {
    return _firestore
        .collection('cs_department_complaints')
        .orderBy('submittedAt', descending: true)
        .snapshots();
  }

  // Stream for complaint counts by status
  Stream<Map<String, int>> getComplaintCountsStream() {
    return _firestore.collection('cs_department_complaints').snapshots().map((
      snapshot,
    ) {
      final allComplaints = snapshot.docs
          .map((doc) => Complaint.fromFirestore(doc))
          .toList();

      return {
        'total': allComplaints.length,
        'pending': allComplaints.where((c) => c.status == 'Pending').length,
        'inProgress': allComplaints
            .where((c) => c.status == 'In Progress')
            .length,
        'resolved': allComplaints.where((c) => c.status == 'Resolved').length,
      };
    });
  }

  // Add response to complaint (Admin only)
  Future<void> addComplaintResponse(
    String complaintId,
    ComplaintResponse response,
  ) async {
    await _firestore
        .collection('cs_department_complaints')
        .doc(complaintId)
        .update({
          'responses': FieldValue.arrayUnion([response.toMap()]),
          'updatedAt': FieldValue.serverTimestamp(),
        });
  }

  // Update complaint status (Admin only)
  Future<void> updateComplaintStatus(
    String complaintId,
    String newStatus,
  ) async {
    await _firestore
        .collection('cs_department_complaints')
        .doc(complaintId)
        .update({
          'status': newStatus,
          'updatedAt': FieldValue.serverTimestamp(),
        });
  }

  // Feedback Methods
  Future<void> submitFeedback(UserFeedback feedback) async {
    await _firestore.collection('cs_feedback').add(feedback.toFirestore());
  }

  // Stream for all feedback (Admin only)
  Stream<QuerySnapshot> getFeedbackStream() {
    return _firestore
        .collection('cs_feedback')
        .orderBy('submittedAt', descending: true)
        .snapshots();
  }

  // Update feedback status (Admin only)
  Future<void> updateFeedbackStatus(String feedbackId, String newStatus) async {
    await _firestore.collection('cs_feedback').doc(feedbackId).update({
      'status': newStatus,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
  }

  // Delete feedback (Admin only)
  Future<void> deleteFeedback(String feedbackId) async {
    await _firestore.collection('cs_feedback').doc(feedbackId).delete();
  }
}

// -----------------------------------------------------------
//  Admin Dashboard for CS Department
// -----------------------------------------------------------
class CSAdminDashboardPage extends StatefulWidget {
  const CSAdminDashboardPage({super.key});

  @override
  _CSAdminDashboardPageState createState() => _CSAdminDashboardPageState();
}

class _CSAdminDashboardPageState extends State<CSAdminDashboardPage> {
  final CSFirestoreService _firestoreService = CSFirestoreService();
  int _selectedIndex = 0;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkAdminStatus();
  }

  void _checkAdminStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final isAdmin = prefs.getBool('isAdmin') ?? false;
    setState(() {
      _isAdmin = isAdmin;
    });
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('isAdmin');
    await FirebaseAuth.instance.signOut();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const HomePage()),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final List<Widget> _widgetOptions = <Widget>[
      CSAdminDashboardView(
        firestoreService: _firestoreService,
        isAdmin: _isAdmin,
      ),
      CSAllComplaintsView(
        firestoreService: _firestoreService,
        isAdmin: _isAdmin,
      ),
      CSSettingsView(
        onLogout: _logout,
        isAdmin: _isAdmin,
        firestoreService: _firestoreService,
      ),
    ];

    return MultiProvider(
      providers: [
        StreamProvider<Map<String, int>>.value(
          value: _firestoreService.getComplaintCountsStream(),
          initialData: const {},
        ),
        StreamProvider<QuerySnapshot?>.value(
          value: _firestoreService.getComplaintsStream(),
          initialData: null,
        ),
      ],
      child: Scaffold(
        backgroundColor: colorScheme.background,
        appBar: AppBar(
          title: const Text(
            'CS Department Admin',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.blue.shade700,
          foregroundColor: Colors.white,
          automaticallyImplyLeading: false,
        ),
        body: _widgetOptions.elementAt(_selectedIndex),
        bottomNavigationBar: BottomNavigationBar(
          items: const <BottomNavigationBarItem>[
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard),
              label: 'Dashboard',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.list_alt),
              label: 'Complaints',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
          currentIndex: _selectedIndex,
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.white70,
          backgroundColor: Colors.blue.shade700,
          type: BottomNavigationBarType.fixed,
          onTap: _onItemTapped,
        ),
      ),
    );
  }
}

// -----------------------------------------------------------
//  CS Admin Dashboard View
// -----------------------------------------------------------
class CSAdminDashboardView extends StatelessWidget {
  final CSFirestoreService firestoreService;
  final bool isAdmin;

  const CSAdminDashboardView({
    required this.firestoreService,
    required this.isAdmin,
    super.key,
  });

  void _showComplaintDialog(Complaint complaint, BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return CSAdminComplaintDetailsDialog(
          complaint: complaint,
          firestoreService: firestoreService,
          isAdmin: isAdmin,
        );
      },
    );
  }

  void _showAllComplaints(
    BuildContext context,
    List<Complaint> complaints,
    String status,
  ) {
    final filteredComplaints = status == 'All'
        ? complaints
        : complaints.where((c) => c.status == status).toList();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('$status Complaints'),
          content: Container(
            width: double.maxFinite,
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              children: [
                Text(
                  'Total ${status.toLowerCase()} complaints: ${filteredComplaints.length}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade700,
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: filteredComplaints.isEmpty
                      ? Center(
                          child: Text(
                            'No $status complaints found.',
                            style: TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          itemCount: filteredComplaints.length,
                          itemBuilder: (context, index) {
                            final complaint = filteredComplaints[index];
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                leading: Icon(
                                  _getComplaintIcon(complaint.title),
                                  color: Colors.blue.shade700,
                                ),
                                title: Text(
                                  complaint.title,
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('By: ${complaint.submittedBy}'),
                                    Text(
                                      DateFormat(
                                        'MMM dd, yyyy - HH:mm',
                                      ).format(complaint.submittedAt),
                                    ),
                                  ],
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getStatusColor(complaint.status),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    complaint.status,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  _showComplaintDialog(complaint, context);
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  IconData _getComplaintIcon(String title) {
    String lowerTitle = title.toLowerCase();
    if (lowerTitle.contains('computer') ||
        lowerTitle.contains('pc') ||
        lowerTitle.contains('laptop')) {
      return Icons.computer;
    } else if (lowerTitle.contains('wifi') ||
        lowerTitle.contains('internet') ||
        lowerTitle.contains('network')) {
      return Icons.wifi;
    } else if (lowerTitle.contains('projector') ||
        lowerTitle.contains('display') ||
        lowerTitle.contains('screen')) {
      return Icons.videocam;
    } else if (lowerTitle.contains('printer') ||
        lowerTitle.contains('print') ||
        lowerTitle.contains('scanner')) {
      return Icons.print;
    } else if (lowerTitle.contains('software') ||
        lowerTitle.contains('program') ||
        lowerTitle.contains('application')) {
      return Icons.code;
    }
    return Icons.build;
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return Colors.green;
      case 'in progress':
        return Colors.orange;
      case 'pending':
      default:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = Theme.of(context).colorScheme;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Consumer2<Map<String, int>, QuerySnapshot?>(
      builder: (context, counts, snapshot, child) {
        final allComplaints =
            snapshot?.docs
                .map((doc) => Complaint.fromFirestore(doc))
                .toList() ??
            [];

        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDarkMode
                  ? [Colors.black, Colors.blue.shade900]
                  : [Colors.blue.shade800, Colors.blue.shade400],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ListView(
              children: [
                Text(
                  'CS Department Admin Dashboard',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),

                // Admin Access Warning
                if (!isAdmin)
                  Card(
                    elevation: 4,
                    color: Colors.orange.shade700,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          Icon(Icons.warning, color: Colors.white, size: 40),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              'Admin access required to view complaints',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Total Complaints Card with View Button
                _buildStatusCardWithView(
                  context,
                  'Total Complaints',
                  counts['total'] ?? 0,
                  Colors.blue.shade700,
                  Icons.computer,
                  allComplaints,
                  'All',
                ),

                _buildStatusCardWithView(
                  context,
                  'Pending',
                  counts['pending'] ?? 0,
                  Colors.red,
                  Icons.access_time,
                  allComplaints,
                  'Pending',
                ),

                _buildStatusCardWithView(
                  context,
                  'In Progress',
                  counts['inProgress'] ?? 0,
                  Colors.orange,
                  Icons.build,
                  allComplaints,
                  'In Progress',
                ),

                _buildStatusCardWithView(
                  context,
                  'Resolved',
                  counts['resolved'] ?? 0,
                  Colors.green,
                  Icons.check_circle,
                  allComplaints,
                  'Resolved',
                ),

                const SizedBox(height: 24),
                _buildQuickActions(context),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusCardWithView(
    BuildContext context,
    String title,
    int count,
    Color color,
    IconData icon,
    List<Complaint> complaints,
    String status,
  ) {
    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 40, color: Colors.white),
                    const SizedBox(width: 16),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                Text(
                  count.toString(),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (count > 0 && isAdmin)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () =>
                      _showAllComplaints(context, complaints, status),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: color,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text(
                    'View Complaints',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ),
            if (count > 0 && !isAdmin)
              SizedBox(
                width: double.infinity,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Admin Access Required',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return Card(
      elevation: 4,
      color: Colors.white.withOpacity(0.9),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quick Actions',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade800,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildActionButton(Icons.refresh, 'Refresh', Colors.blue, () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Data refreshed!')),
                  );
                }),
                _buildActionButton(
                  Icons.feedback,
                  'View Feedback',
                  Colors.purple,
                  () {
                    if (!isAdmin) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Admin access required!')),
                      );
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => CSFeedbackView(
                          firestoreService: firestoreService,
                          isAdmin: isAdmin,
                        ),
                      ),
                    );
                  },
                ),
                _buildActionButton(Icons.report, 'Reports', Colors.green, () {
                  if (!isAdmin) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Admin access required!')),
                    );
                    return;
                  }
                  // Generate reports
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton(
    IconData icon,
    String label,
    Color color,
    VoidCallback onPressed,
  ) {
    return Column(
      children: [
        CircleAvatar(
          backgroundColor: color,
          radius: 30,
          child: IconButton(
            icon: Icon(icon, color: Colors.white, size: 24),
            onPressed: onPressed,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Colors.grey.shade700,
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------
//  CS All Complaints View
// -----------------------------------------------------------
class CSAllComplaintsView extends StatefulWidget {
  final CSFirestoreService firestoreService;
  final bool isAdmin;

  const CSAllComplaintsView({
    required this.firestoreService,
    required this.isAdmin,
    super.key,
  });

  @override
  _CSAllComplaintsViewState createState() => _CSAllComplaintsViewState();
}

class _CSAllComplaintsViewState extends State<CSAllComplaintsView> {
  String _selectedStatus = 'All';
  late List<String> _statusFilters;

  @override
  void initState() {
    super.initState();
    _statusFilters = ['All', 'Pending', 'In Progress', 'Resolved'];
  }

  IconData _getComplaintIcon(String title) {
    String lowerTitle = title.toLowerCase();

    if (lowerTitle.contains('computer') ||
        lowerTitle.contains('pc') ||
        lowerTitle.contains('laptop')) {
      return Icons.computer;
    } else if (lowerTitle.contains('wifi') ||
        lowerTitle.contains('internet') ||
        lowerTitle.contains('network')) {
      return Icons.wifi;
    } else if (lowerTitle.contains('projector') ||
        lowerTitle.contains('display') ||
        lowerTitle.contains('screen')) {
      return Icons.videocam;
    } else if (lowerTitle.contains('printer') ||
        lowerTitle.contains('print') ||
        lowerTitle.contains('scanner')) {
      return Icons.print;
    } else if (lowerTitle.contains('software') ||
        lowerTitle.contains('program') ||
        lowerTitle.contains('application')) {
      return Icons.code;
    } else if (lowerTitle.contains('lab') ||
        lowerTitle.contains('equipment') ||
        lowerTitle.contains('device')) {
      return Icons.science;
    } else if (lowerTitle.contains('chair') ||
        lowerTitle.contains('table') ||
        lowerTitle.contains('furniture')) {
      return Icons.chair;
    } else if (lowerTitle.contains('ac') ||
        lowerTitle.contains('heating') ||
        lowerTitle.contains('ventilation')) {
      return Icons.ac_unit;
    } else if (lowerTitle.contains('light') ||
        lowerTitle.contains('bulb') ||
        lowerTitle.contains('electric')) {
      return Icons.lightbulb_outline;
    } else if (lowerTitle.contains('power') ||
        lowerTitle.contains('electricity') ||
        lowerTitle.contains('outlet')) {
      return Icons.power;
    } else if (lowerTitle.contains('sound') ||
        lowerTitle.contains('audio') ||
        lowerTitle.contains('speaker')) {
      return Icons.volume_up;
    } else if (lowerTitle.contains('keyboard') ||
        lowerTitle.contains('mouse') ||
        lowerTitle.contains('peripheral')) {
      return Icons.keyboard;
    } else if (lowerTitle.contains('server') ||
        lowerTitle.contains('network') ||
        lowerTitle.contains('rack')) {
      return Icons.storage;
    } else if (lowerTitle.contains('clean') ||
        lowerTitle.contains('sanitize') ||
        lowerTitle.contains('hygiene')) {
      return Icons.cleaning_services;
    } else if (lowerTitle.contains('water') ||
        lowerTitle.contains('drink') ||
        lowerTitle.contains('dispenser')) {
      return Icons.water_drop;
    } else if (lowerTitle.contains('door') ||
        lowerTitle.contains('window') ||
        lowerTitle.contains('lock')) {
      return Icons.door_front_door;
    } else if (lowerTitle.contains('whiteboard') ||
        lowerTitle.contains('board') ||
        lowerTitle.contains('marker')) {
      return Icons.notes;
    }
    // Default icons for general issues
    return Icons.build;
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return Colors.green;
      case 'in progress':
        return Colors.orange;
      case 'pending':
      default:
        return Colors.red;
    }
  }

  List<Complaint> _filterComplaints(List<Complaint> allComplaints) {
    if (_selectedStatus == 'All') {
      return allComplaints;
    } else {
      return allComplaints
          .where((complaint) => complaint.status == _selectedStatus)
          .toList();
    }
  }

  void _showAdminComplaintDialog(Complaint complaint) {
    if (!widget.isAdmin) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Admin access required!')));
      return;
    }

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return CSAdminComplaintDetailsDialog(
          complaint: complaint,
          firestoreService: widget.firestoreService,
          isAdmin: widget.isAdmin,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDarkMode
              ? [Colors.black, Colors.blue.shade900]
              : [Colors.blue.shade800, Colors.blue.shade400],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Admin Access Warning
            if (!widget.isAdmin)
              Card(
                elevation: 4,
                color: Colors.orange.shade700,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    children: [
                      Icon(Icons.warning, color: Colors.white, size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Admin access required to view complaints',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 16),

            // Status Filter
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 8.0,
              ),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Filter by Status:',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.blue.shade800,
                    ),
                  ),
                  DropdownButton<String>(
                    value: _selectedStatus,
                    icon: Icon(Icons.filter_list, color: Colors.blue.shade800),
                    style: TextStyle(color: Colors.blue.shade800),
                    dropdownColor: Colors.white,
                    underline: const SizedBox(),
                    onChanged: widget.isAdmin
                        ? (String? newValue) {
                            if (newValue != null) {
                              setState(() {
                                _selectedStatus = newValue;
                              });
                            }
                          }
                        : null,
                    items: _statusFilters.map<DropdownMenuItem<String>>((
                      String value,
                    ) {
                      return DropdownMenuItem<String>(
                        value: value,
                        child: Text(value),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Complaints List
            Expanded(
              child: Consumer<QuerySnapshot?>(
                builder: (context, snapshot, child) {
                  if (snapshot == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.docs.isEmpty) {
                    return Center(
                      child: Text(
                        'No CS Department complaints found.',
                        style: TextStyle(fontSize: 18, color: Colors.white70),
                      ),
                    );
                  }

                  final allComplaints = snapshot.docs
                      .map((doc) => Complaint.fromFirestore(doc))
                      .toList();

                  final filteredComplaints = _filterComplaints(allComplaints);

                  if (filteredComplaints.isEmpty) {
                    return Center(
                      child: Text(
                        'No $_selectedStatus complaints found.',
                        style: TextStyle(fontSize: 18, color: Colors.white70),
                      ),
                    );
                  }

                  return ListView.builder(
                    itemCount: filteredComplaints.length,
                    itemBuilder: (context, index) {
                      final complaint = filteredComplaints[index];
                      return CSAdminComplaintCard(
                        complaint: complaint,
                        icon: _getComplaintIcon(complaint.title),
                        statusColor: _getStatusColor(complaint.status),
                        onTap: () => _showAdminComplaintDialog(complaint),
                        isAdmin: widget.isAdmin,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------
//  CS Admin Complaint Card
// -----------------------------------------------------------
class CSAdminComplaintCard extends StatelessWidget {
  final Complaint complaint;
  final IconData icon;
  final Color statusColor;
  final VoidCallback onTap;
  final bool isAdmin;

  const CSAdminComplaintCard({
    required this.complaint,
    required this.icon,
    required this.statusColor,
    required this.onTap,
    required this.isAdmin,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: Colors.white.withOpacity(0.9),
      child: ListTile(
        leading: Icon(icon, size: 40, color: Colors.blue.shade700),
        title: Text(
          complaint.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Submitted by: ${complaint.submittedBy}'),
            if (complaint.building != null && complaint.roomNumber != null)
              Text(
                'Location: ${complaint.building!}, ${complaint.roomNumber!}',
              ),
            Text(
              'Date: ${DateFormat('MMM dd, yyyy - HH:mm').format(complaint.submittedAt)}',
            ),
          ],
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: statusColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            complaint.status.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
        onTap: isAdmin ? onTap : null,
      ),
    );
  }
}

// -----------------------------------------------------------
//  CS Admin Complaint Details Dialog with Update and Response Features
// -----------------------------------------------------------
class CSAdminComplaintDetailsDialog extends StatefulWidget {
  final Complaint complaint;
  final CSFirestoreService firestoreService;
  final bool isAdmin;

  const CSAdminComplaintDetailsDialog({
    required this.complaint,
    required this.firestoreService,
    required this.isAdmin,
    super.key,
  });

  @override
  _CSAdminComplaintDetailsDialogState createState() =>
      _CSAdminComplaintDetailsDialogState();
}

class _CSAdminComplaintDetailsDialogState
    extends State<CSAdminComplaintDetailsDialog> {
  final TextEditingController _responseController = TextEditingController();
  final TextEditingController _statusController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _statusController.text = widget.complaint.status;
  }

  @override
  void dispose() {
    _responseController.dispose();
    _statusController.dispose();
    super.dispose();
  }

  Future<void> _addResponse() async {
    if (_responseController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter a response')));
      return;
    }

    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final response = ComplaintResponse(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        responseText: _responseController.text.trim(),
        respondedBy: FirebaseAuth.instance.currentUser?.email ?? 'Admin',
        respondedAt: DateTime.now(),
      );

      await widget.firestoreService.addComplaintResponse(
        widget.complaint.id,
        response,
      );

      _responseController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Response added successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to add response: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updateStatus() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await widget.firestoreService.updateComplaintStatus(
        widget.complaint.id,
        _statusController.text,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Status updated successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to update status: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.complaint.title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.blue.shade700,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Basic Information
            _buildDetailRow('Submitted by:', widget.complaint.submittedBy),
            _buildDetailRow(
              'Date:',
              DateFormat(
                'MMM dd, yyyy - HH:mm',
              ).format(widget.complaint.submittedAt),
            ),

            if (widget.complaint.building != null)
              _buildDetailRow('Building:', widget.complaint.building!),

            if (widget.complaint.roomNumber != null)
              _buildDetailRow('Room/Lab:', widget.complaint.roomNumber!),

            // Status Update Section (Admin only)
            if (widget.isAdmin) ...[
              const SizedBox(height: 16),
              const Text(
                'Update Status:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _statusController.text,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      items: ['Pending', 'In Progress', 'Resolved']
                          .map<DropdownMenuItem<String>>((String value) {
                            return DropdownMenuItem<String>(
                              value: value,
                              child: Text(value),
                            );
                          })
                          .toList(),
                      onChanged: _isLoading
                          ? null
                          : (String? newValue) {
                              if (newValue != null) {
                                setState(() {
                                  _statusController.text = newValue;
                                });
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _updateStatus,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade700,
                      foregroundColor: Colors.white,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Update'),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 16),

            // Description (Read-only)
            const Text(
              'Description:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Text(
                widget.complaint.description,
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
            ),

            // Admin Response Section
            if (widget.isAdmin) ...[
              const SizedBox(height: 16),
              const Text(
                'Admin Response:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _responseController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Enter your response...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _addResponse,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Add Response'),
                ),
              ),
            ],

            // Responses Table
            if (widget.complaint.responses != null &&
                widget.complaint.responses!.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Response History:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    // Table Header
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(8),
                          topRight: Radius.circular(8),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Response',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Admin',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Date',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Table Rows
                    ...widget.complaint.responses!.map((response) {
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Colors.grey.shade200),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(
                                response.responseText,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                response.respondedBy,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                DateFormat(
                                  'MMM dd, HH:mm',
                                ).format(response.respondedAt),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                ),
              ),
            ],

            // Image if available
            if (widget.complaint.imagePath != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  const Text(
                    'Attached Image:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Image.file(
                      File(widget.complaint.imagePath!),
                      height: 200,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
              ),

            // Location if available
            if (widget.complaint.location != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  const Text(
                    'Location:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.complaint.location!,
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
                  ),
                ],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: Colors.blue.shade700),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label ',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------
//  CS Settings View
// -----------------------------------------------------------
class CSSettingsView extends StatelessWidget {
  final VoidCallback onLogout;
  final bool isAdmin;
  final CSFirestoreService firestoreService;

  const CSSettingsView({
    required this.onLogout,
    required this.isAdmin,
    required this.firestoreService,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final currentUser = FirebaseAuth.instance.currentUser;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDarkMode
              ? [Colors.black, Colors.blue.shade900]
              : [Colors.blue.shade800, Colors.blue.shade400],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            Card(
              elevation: 4,
              color: Colors.white.withOpacity(0.9),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Admin Information',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      leading: const Icon(Icons.person),
                      title: const Text('Admin User'),
                      subtitle: Text(currentUser?.email ?? 'Not logged in'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.admin_panel_settings),
                      title: const Text('Role'),
                      subtitle: Text(
                        isAdmin
                            ? 'CS Department Administrator'
                            : 'Limited Access - Admin Rights Required',
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.date_range),
                      title: const Text('Last Login'),
                      subtitle: Text(
                        DateFormat(
                          'MMM dd, yyyy - HH:mm',
                        ).format(DateTime.now()),
                      ),
                    ),

                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: onLogout,
                        icon: const Icon(Icons.logout),
                        label: const Text('Logout'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------
//  CS Feedback View for Admin
// -----------------------------------------------------------
class CSFeedbackView extends StatefulWidget {
  final CSFirestoreService firestoreService;
  final bool isAdmin;

  const CSFeedbackView({
    required this.firestoreService,
    required this.isAdmin,
    super.key,
  });

  @override
  _CSFeedbackViewState createState() => _CSFeedbackViewState();
}

class _CSFeedbackViewState extends State<CSFeedbackView> {
  String _selectedFilter = 'All';
  final List<String> _filters = ['All', 'New', 'Reviewed', 'Low Rating'];

  Color _getRatingColor(double rating) {
    if (rating >= 4) return Colors.green;
    if (rating >= 3) return Colors.orange;
    return Colors.red;
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'New':
        return Colors.blue;
      case 'Reviewed':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Future<void> _updateFeedbackStatus(
    String feedbackId,
    String newStatus,
  ) async {
    try {
      await widget.firestoreService.updateFeedbackStatus(feedbackId, newStatus);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Feedback marked as $newStatus')));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to update: $e')));
    }
  }

  Future<void> _deleteFeedback(String feedbackId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Feedback'),
        content: const Text('Are you sure you want to delete this feedback?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await widget.firestoreService.deleteFeedback(feedbackId);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Feedback deleted successfully')),
        );
      } catch (e) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
      }
    }
  }

  List<UserFeedback> _filterFeedback(List<UserFeedback> allFeedback) {
    switch (_selectedFilter) {
      case 'New':
        return allFeedback.where((f) => f.status == 'New').toList();
      case 'Reviewed':
        return allFeedback.where((f) => f.status == 'Reviewed').toList();
      case 'Low Rating':
        return allFeedback.where((f) => f.rating <= 2).toList();
      case 'All':
      default:
        return allFeedback;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDarkMode ? Colors.grey.shade900 : Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('User Feedback'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.dashboard),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter Section
          Container(
            padding: const EdgeInsets.all(16.0),
            color: Colors.white,
            child: Row(
              children: [
                const Text(
                  'Filter:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _selectedFilter,
                  items: _filters.map((String filter) {
                    return DropdownMenuItem<String>(
                      value: filter,
                      child: Text(filter),
                    );
                  }).toList(),
                  onChanged: (String? newValue) {
                    if (newValue != null) {
                      setState(() {
                        _selectedFilter = newValue;
                      });
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Feedback List
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: widget.firestoreService.getFeedbackStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.feedback, size: 64, color: Colors.grey),
                        const SizedBox(height: 16),
                        const Text(
                          'No feedback submitted yet.',
                          style: TextStyle(fontSize: 16, color: Colors.grey),
                        ),
                      ],
                    ),
                  );
                }

                final feedbackDocs = snapshot.data!.docs;
                final allFeedback = feedbackDocs
                    .map((doc) => UserFeedback.fromFirestore(doc))
                    .toList();

                final filteredFeedback = _filterFeedback(allFeedback);

                if (filteredFeedback.isEmpty) {
                  return Center(
                    child: Text(
                      'No $_selectedFilter feedback found.',
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: filteredFeedback.length,
                  itemBuilder: (context, index) {
                    final feedback = filteredFeedback[index];
                    final docId = feedbackDocs[index].id;

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 4.0,
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16.0),
                        leading: CircleAvatar(
                          backgroundColor: _getRatingColor(feedback.rating),
                          child: Text(
                            feedback.rating.toStringAsFixed(1),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              feedback.feedbackText.length > 100
                                  ? '${feedback.feedbackText.substring(0, 100)}...'
                                  : feedback.feedbackText,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Chip(
                                  label: Text(feedback.category),
                                  backgroundColor: Colors.blue.shade50,
                                  labelStyle: const TextStyle(fontSize: 12),
                                ),
                                const SizedBox(width: 8),
                                Chip(
                                  label: Text(feedback.status),
                                  backgroundColor: _getStatusColor(
                                    feedback.status,
                                  ),
                                  labelStyle: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 8),
                            Text('By: ${feedback.submittedBy}'),
                            if (feedback.userEmail != null)
                              Text('Email: ${feedback.userEmail}'),
                            Text(
                              DateFormat(
                                'MMM dd, yyyy - HH:mm',
                              ).format(feedback.submittedAt),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'mark_reviewed') {
                              _updateFeedbackStatus(docId, 'Reviewed');
                            } else if (value == 'mark_new') {
                              _updateFeedbackStatus(docId, 'New');
                            } else if (value == 'delete') {
                              _deleteFeedback(docId);
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'mark_reviewed',
                              child: Text('Mark as Reviewed'),
                            ),
                            const PopupMenuItem(
                              value: 'mark_new',
                              child: Text('Mark as New'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Delete',
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        ),
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Feedback Details'),
                              content: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      feedback.feedbackText,
                                      style: const TextStyle(fontSize: 16),
                                    ),
                                    const SizedBox(height: 16),
                                    _buildDetailRow(
                                      'Category:',
                                      feedback.category,
                                    ),
                                    _buildDetailRow(
                                      'Rating:',
                                      '${feedback.rating}/5',
                                    ),
                                    _buildDetailRow('Status:', feedback.status),
                                    _buildDetailRow(
                                      'Submitted by:',
                                      feedback.submittedBy,
                                    ),
                                    if (feedback.userEmail != null)
                                      _buildDetailRow(
                                        'Email:',
                                        feedback.userEmail!,
                                      ),
                                    _buildDetailRow(
                                      'Date:',
                                      DateFormat(
                                        'MMM dd, yyyy - HH:mm',
                                      ).format(feedback.submittedAt),
                                    ),
                                  ],
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('Close'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label ',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}
