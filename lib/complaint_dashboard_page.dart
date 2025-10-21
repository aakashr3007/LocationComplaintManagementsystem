import 'dart:io';
import 'package:LBDC/home_page.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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
  final String category;
  final List<ComplaintResponse>? responses;
  final bool hasNewResponse;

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
    required this.category,
    this.responses,
    this.hasNewResponse = false,
  });

  factory Complaint.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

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
      category: data['category'] ?? 'General',
      responses: responses,
      hasNewResponse: data['hasNewResponse'] ?? false,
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
      'category': category,
      'responses': responses?.map((response) => response.toMap()).toList(),
      'hasNewResponse': hasNewResponse,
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
  final bool isRead;

  ComplaintResponse({
    required this.id,
    required this.responseText,
    required this.respondedBy,
    required this.respondedAt,
    this.adminNote,
    this.isRead = false,
  });

  factory ComplaintResponse.fromMap(Map<String, dynamic> data) {
    return ComplaintResponse(
      id: data['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      responseText: data['responseText'] ?? '',
      respondedBy: data['respondedBy'] ?? 'Unknown Admin',
      respondedAt: (data['respondedAt'] as Timestamp).toDate(),
      adminNote: data['adminNote'],
      isRead: data['isRead'] ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'responseText': responseText,
      'respondedBy': respondedBy,
      'respondedAt': respondedAt,
      'adminNote': adminNote,
      'isRead': isRead,
    };
  }
}

// -----------------------------------------------------------
//  Notification Data Model
// -----------------------------------------------------------
class ComplaintNotification {
  final String id;
  final String complaintId;
  final String complaintTitle;
  final String responseText;
  final String adminName;
  final DateTime respondedAt;
  final bool isRead;
  final String submittedBy;

  ComplaintNotification({
    required this.id,
    required this.complaintId,
    required this.complaintTitle,
    required this.responseText,
    required this.adminName,
    required this.respondedAt,
    this.isRead = false,
    required this.submittedBy,
  });

  Map<String, dynamic> toFirestore() {
    return {
      'complaintId': complaintId,
      'complaintTitle': complaintTitle,
      'responseText': responseText,
      'adminName': adminName,
      'respondedAt': respondedAt,
      'isRead': isRead,
      'submittedBy': submittedBy,
    };
  }

  factory ComplaintNotification.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return ComplaintNotification(
      id: doc.id,
      complaintId: data['complaintId'] ?? '',
      complaintTitle: data['complaintTitle'] ?? '',
      responseText: data['responseText'] ?? '',
      adminName: data['adminName'] ?? 'Admin',
      respondedAt: (data['respondedAt'] as Timestamp).toDate(),
      isRead: data['isRead'] ?? false,
      submittedBy: data['submittedBy'] ?? '',
    );
  }
}

// -----------------------------------------------------------
//  Notification Service
// -----------------------------------------------------------
class NotificationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Create notification when admin adds response
  Future<void> createResponseNotification({
    required String complaintId,
    required String complaintTitle,
    required String responseText,
    required String adminName,
    required String submittedBy,
  }) async {
    try {
      final notification = ComplaintNotification(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        complaintId: complaintId,
        complaintTitle: complaintTitle,
        responseText: responseText,
        adminName: adminName,
        respondedAt: DateTime.now(),
        submittedBy: submittedBy,
      );

      await _firestore
          .collection('complaint_notifications')
          .add(notification.toFirestore());

      // Mark complaint as having new response
      await _firestore
          .collection('cs_department_complaints')
          .doc(complaintId)
          .update({
            'hasNewResponse': true,
            'updatedAt': FieldValue.serverTimestamp(),
          });
    } catch (e) {
      print('Error creating notification: $e');
    }
  }

  // Get notifications for current user (client-side sorting to avoid index)
  Stream<List<ComplaintNotification>> getUserNotifications(String userEmail) {
    return _firestore
        .collection('complaint_notifications')
        .where('submittedBy', isEqualTo: userEmail)
        .snapshots()
        .map((snapshot) {
          final notifications = snapshot.docs
              .map((doc) => ComplaintNotification.fromFirestore(doc))
              .toList();
          // Sort by respondedAt descending on client side
          notifications.sort((a, b) => b.respondedAt.compareTo(a.respondedAt));
          return notifications;
        });
  }

  // Mark notification as read
  Future<void> markNotificationAsRead(String notificationId) async {
    await _firestore
        .collection('complaint_notifications')
        .doc(notificationId)
        .update({'isRead': true});
  }

  // Mark all notifications as read for user
  Future<void> markAllNotificationsAsRead(String userEmail) async {
    final snapshot = await _firestore
        .collection('complaint_notifications')
        .where('submittedBy', isEqualTo: userEmail)
        .where('isRead', isEqualTo: false)
        .get();

    final batch = _firestore.batch();
    for (final doc in snapshot.docs) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }

  // Get unread notification count
  Stream<int> getUnreadNotificationCount(String userEmail) {
    return _firestore
        .collection('complaint_notifications')
        .where('submittedBy', isEqualTo: userEmail)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }
}

// -----------------------------------------------------------
//  Feedback Data Model
// -----------------------------------------------------------
class Feedback {
  final String id;
  final String userId;
  final String userEmail;
  final String feedbackText;
  final int rating;
  final DateTime submittedAt;
  final String? suggestion;

  Feedback({
    required this.id,
    required this.userId,
    required this.userEmail,
    required this.feedbackText,
    required this.rating,
    required this.submittedAt,
    this.suggestion,
  });

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'userEmail': userEmail,
      'feedbackText': feedbackText,
      'rating': rating,
      'submittedAt': submittedAt,
      'suggestion': suggestion,
    };
  }
}

// -----------------------------------------------------------
//  Computer Science Department Complaint Dashboard
// -----------------------------------------------------------
class ComplaintDashboardPage extends StatefulWidget {
  final VoidCallback toggleTheme;
  const ComplaintDashboardPage({required this.toggleTheme, super.key});

  @override
  _ComplaintDashboardPageState createState() => _ComplaintDashboardPageState();
}

class _ComplaintDashboardPageState extends State<ComplaintDashboardPage> {
  final _currentUser = FirebaseAuth.instance.currentUser!.email;
  String _selectedStatus = 'All';
  String _selectedCategory = 'All';
  late List<String> _statusFilters;
  late List<String> _categoryFilters;
  final NotificationService _notificationService = NotificationService();

  final List<String> _complaintCategories = [
    'All',
    'Infrastructure Complaints',
    'Academic Complaints',
    'Network & Wi-Fi Complaints',
    'General',
  ];

  @override
  void initState() {
    super.initState();
    _statusFilters = ['All', 'Pending', 'In Progress', 'Resolved'];
    _categoryFilters = _complaintCategories;
  }

  void _submitComplaint(Complaint complaint) async {
    try {
      await FirebaseFirestore.instance
          .collection('cs_department_complaints')
          .add(complaint.toFirestore());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Complaint submitted successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting complaint: $e')),
        );
      }
    }
  }

  void _showComplaintDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return CSComplaintSubmissionDialog(
          onSubmit: _submitComplaint,
          currentUser: _currentUser!,
          categories: _complaintCategories
              .where((category) => category != 'All')
              .toList(),
        );
      },
    );
  }

  void _showFeedbackDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return FeedbackDialog();
      },
    );
  }

  void _showNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => NotificationsPage(
          userEmail: _currentUser!,
          notificationService: _notificationService,
        ),
      ),
    );
  }

  // Get colorful gradient based on category
  List<Color> _getCategoryGradient(String category) {
    switch (category) {
      case 'Infrastructure Complaints':
        return [Colors.orange.shade600, Colors.orange.shade400];
      case 'Academic Complaints':
        return [Colors.purple.shade600, Colors.purple.shade400];
      case 'Network & Wi-Fi Complaints':
        return [Colors.blue.shade600, Colors.blue.shade400];
      case 'General':
        return [Colors.green.shade600, Colors.green.shade400];
      default:
        return [Colors.blue.shade600, Colors.blue.shade400];
    }
  }

  // Get icon based on category
  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Infrastructure Complaints':
        return Icons.build;
      case 'Academic Complaints':
        return Icons.school;
      case 'Network & Wi-Fi Complaints':
        return Icons.wifi;
      case 'General':
        return Icons.info;
      default:
        return Icons.computer;
    }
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

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return Icons.check_circle;
      case 'in progress':
        return Icons.build;
      case 'pending':
      default:
        return Icons.access_time;
    }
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

  void _showMyComplaintsPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            ComplaintHistoryPage(currentUserEmail: _currentUser!),
      ),
    );
  }

  List<Complaint> _filterComplaints(List<Complaint> allComplaints) {
    List<Complaint> filtered = allComplaints;

    if (_selectedStatus != 'All') {
      filtered = filtered
          .where((complaint) => complaint.status == _selectedStatus)
          .toList();
    }

    if (_selectedCategory != 'All') {
      filtered = filtered
          .where((complaint) => complaint.category == _selectedCategory)
          .toList();
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: colorScheme.background,
      appBar: AppBar(
        title: Text(
          'CS Department Complaints',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorScheme.onPrimary,
          ),
        ),
        backgroundColor: Colors.blue.shade700,
        automaticallyImplyLeading: false,
        actions: [
          // Notification Bell with Badge
          StreamBuilder<int>(
            stream: _notificationService.getUnreadNotificationCount(
              _currentUser!,
            ),
            builder: (context, snapshot) {
              final unreadCount = snapshot.data ?? 0;
              return Stack(
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications),
                    color: colorScheme.onPrimary,
                    onPressed: _showNotifications,
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          unreadCount > 9 ? '9+' : unreadCount.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          _ProfileInfo(
            onLogout: _logout,
            onMyComplaints: _showMyComplaintsPage,
            onFeedback: _showFeedbackDialog,
          ),
        ],
      ),
      body: Container(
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
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 16.0),
          child: Column(
            children: [
              // Filter Row - Status and Category
              Row(
                children: [
                  // Status Filter
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 6.0,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 2.0),
                            child: Text(
                              'Status:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.blue.shade800,
                              ),
                            ),
                          ),
                          DropdownButton<String>(
                            value: _selectedStatus,
                            icon: Icon(
                              Icons.filter_list,
                              color: Colors.blue.shade800,
                              size: 16,
                            ),
                            style: TextStyle(
                              color: Colors.blue.shade800,
                              fontSize: 10,
                            ),
                            dropdownColor: Colors.white,
                            underline: const SizedBox(),
                            onChanged: (String? newValue) {
                              if (newValue != null) {
                                setState(() {
                                  _selectedStatus = newValue;
                                });
                              }
                            },
                            items: _statusFilters.map<DropdownMenuItem<String>>(
                              (String value) {
                                return DropdownMenuItem<String>(
                                  value: value,
                                  child: Row(
                                    children: [
                                      Icon(
                                        _getStatusIcon(
                                          value == 'All' ? 'pending' : value,
                                        ),
                                        color: _getStatusColor(
                                          value == 'All' ? 'pending' : value,
                                        ),
                                        size: 12,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        value,
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Category Filter
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 6.0,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 2.0),
                            child: Text(
                              'Category:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.blue.shade800,
                              ),
                            ),
                          ),
                          DropdownButton<String>(
                            value: _selectedCategory,
                            icon: Icon(
                              Icons.category,
                              color: Colors.blue.shade800,
                              size: 16,
                            ),
                            style: TextStyle(
                              color: Colors.blue.shade800,
                              fontSize: 9,
                            ),
                            dropdownColor: Colors.white,
                            underline: const SizedBox(),
                            onChanged: (String? newValue) {
                              if (newValue != null) {
                                setState(() {
                                  _selectedCategory = newValue;
                                });
                              }
                            },
                            items: _categoryFilters
                                .map<DropdownMenuItem<String>>((String value) {
                                  return DropdownMenuItem<String>(
                                    value: value,
                                    child: Container(
                                      constraints: BoxConstraints(
                                        maxWidth:
                                            MediaQuery.of(context).size.width *
                                            0.2,
                                      ),
                                      child: Text(
                                        value == 'All'
                                            ? 'All'
                                            : value.replaceAll(
                                                ' Complaints',
                                                '',
                                              ),
                                        style: const TextStyle(fontSize: 9),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  );
                                })
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Status Summary Cards
              SizedBox(
                height: 75,
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('cs_department_complaints')
                      .orderBy('submittedAt', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const SizedBox();

                    final allComplaints = snapshot.data!.docs
                        .map((doc) => Complaint.fromFirestore(doc))
                        .toList();

                    final pendingCount = allComplaints
                        .where((c) => c.status == 'Pending')
                        .length;
                    final inProgressCount = allComplaints
                        .where((c) => c.status == 'In Progress')
                        .length;
                    final resolvedCount = allComplaints
                        .where((c) => c.status == 'Resolved')
                        .length;

                    return ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildStatusCard('Pending', pendingCount, Colors.red),
                        _buildStatusCard(
                          'In Progress',
                          inProgressCount,
                          Colors.orange,
                        ),
                        _buildStatusCard(
                          'Resolved',
                          resolvedCount,
                          Colors.green,
                        ),
                        _buildStatusCard(
                          'Total',
                          allComplaints.length,
                          Colors.blue,
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // Complaints Grid
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('cs_department_complaints')
                      .orderBy('submittedAt', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(child: Text('Error: ${snapshot.error}'));
                    }
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.computer,
                              size: 64,
                              color: Colors.white70,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No complaints yet',
                              style: const TextStyle(
                                fontSize: 18,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Be the first to report an issue!',
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.white54,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    final allComplaints = snapshot.data!.docs
                        .map((doc) => Complaint.fromFirestore(doc))
                        .toList();

                    final filteredComplaints = _filterComplaints(allComplaints);

                    if (filteredComplaints.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _getStatusIcon(
                                _selectedStatus == 'All'
                                    ? 'pending'
                                    : _selectedStatus,
                              ),
                              size: 64,
                              color: Colors.white70,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _selectedStatus == 'All' &&
                                      _selectedCategory == 'All'
                                  ? 'No complaints yet'
                                  : 'No matching complaints',
                              style: const TextStyle(
                                fontSize: 18,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _selectedStatus == 'All' &&
                                      _selectedCategory == 'All'
                                  ? 'Be the first to report an issue!'
                                  : 'Try different filters',
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.white54,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return GridView.builder(
                      padding: const EdgeInsets.all(0),
                      itemCount: filteredComplaints.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10.0,
                            mainAxisSpacing: 10.0,
                            childAspectRatio: 0.8,
                          ),
                      itemBuilder: (context, index) {
                        final complaint = filteredComplaints[index];
                        return CSComplaintCard(
                          complaint: complaint,
                          categoryGradient: _getCategoryGradient(
                            complaint.category,
                          ),
                          categoryIcon: _getCategoryIcon(complaint.category),
                          statusColor: _getStatusColor(complaint.status),
                          statusIcon: _getStatusIcon(
                            complaint.status,
                          ), // ADD THIS LINE
                          hasNewResponse: complaint.hasNewResponse,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showComplaintDialog,
        backgroundColor: Colors.blue.shade700,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildStatusCard(String status, int count, Color color) {
    return Container(
      width: 100,
      margin: const EdgeInsets.only(right: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 3,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            count.toString(),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            status,
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey.shade700,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// CS Department Complaint Card with Colorful Design - UPDATED
class CSComplaintCard extends StatelessWidget {
  final Complaint complaint;
  final List<Color> categoryGradient;
  final IconData categoryIcon;
  final Color statusColor;
  final IconData statusIcon; // ADD THIS
  final bool hasNewResponse;

  const CSComplaintCard({
    required this.complaint,
    required this.categoryGradient,
    required this.categoryIcon,
    required this.statusColor,
    required this.statusIcon, // ADD THIS
    required this.hasNewResponse,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Card(
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.0),
          ),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: categoryGradient,
              ),
              borderRadius: BorderRadius.circular(16.0),
            ),
            child: InkWell(
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) =>
                      CSComplaintDetailsDialog(complaint: complaint),
                );
              },
              borderRadius: BorderRadius.circular(16.0),
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header with icon and status
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            categoryIcon,
                            size: 20,
                            color: Colors.white,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            // CHANGED TO Row TO INCLUDE ICON
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                // ADD STATUS ICON
                                statusIcon,
                                size: 10,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                complaint.status.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 8,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // Complaint title
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            complaint.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.0,
                              color: Colors.white,
                              height: 1.2,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            complaint.category.replaceAll(' Complaints', ''),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white70,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    // Footer with date and room
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('MMM dd').format(complaint.submittedAt),
                          style: const TextStyle(
                            fontSize: 9,
                            color: Colors.white70,
                          ),
                        ),
                        if (complaint.roomNumber != null)
                          Text(
                            'Room: ${complaint.roomNumber!}',
                            style: const TextStyle(
                              fontSize: 9,
                              color: Colors.white70,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // New response indicator
        if (hasNewResponse)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 2,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: const Icon(
                Icons.notifications_active,
                size: 10,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}

// CS Department Complaint Submission Dialog
class CSComplaintSubmissionDialog extends StatefulWidget {
  final Function(Complaint) onSubmit;
  final String currentUser;
  final List<String> categories;

  const CSComplaintSubmissionDialog({
    required this.onSubmit,
    required this.currentUser,
    required this.categories,
    super.key,
  });

  @override
  _CSComplaintSubmissionDialogState createState() =>
      _CSComplaintSubmissionDialogState();
}

class _CSComplaintSubmissionDialogState
    extends State<CSComplaintSubmissionDialog> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _roomController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  File? _image;
  String? _location;
  String _selectedCategory = 'General';

  void _pickImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? pickedFile = await picker.pickImage(
      source: ImageSource.camera,
    );
    if (pickedFile != null) {
      setState(() {
        _image = File(pickedFile.path);
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Photo added!')));
      }
    }
  }

  void _getLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location services are disabled.')),
        );
      }
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permissions are denied.')),
          );
        }
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location permissions are permanently denied.'),
          ),
        );
      }
      return;
    }

    Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    setState(() {
      _location = '${position.latitude}, ${position.longitude}';
    });
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Location added!')));
    }
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      final newComplaint = Complaint(
        id: DateTime.now().toString(),
        title: _titleController.text,
        description: _descriptionController.text,
        submittedBy: widget.currentUser,
        imagePath: _image?.path,
        location: _location,
        submittedAt: DateTime.now(),
        roomNumber: _roomController.text.isEmpty ? null : _roomController.text,
        category: _selectedCategory,
      );
      widget.onSubmit(newComplaint);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(
        'New CS Department Complaint',
        style: TextStyle(color: colorScheme.onSurface),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Computer Science Department',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade700,
                ),
              ),
              const SizedBox(height: 16),

              // Category Selection
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                decoration: InputDecoration(
                  labelText: 'Complaint Category*',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: widget.categories.map((String category) {
                  return DropdownMenuItem<String>(
                    value: category,
                    child: Text(category),
                  );
                }).toList(),
                onChanged: (String? newValue) {
                  if (newValue != null) {
                    setState(() {
                      _selectedCategory = newValue;
                    });
                  }
                },
                validator: (value) {
                  if (value == null || value.isEmpty)
                    return 'Please select a category';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: 'Complaint Title*',
                  hintText: 'e.g., Lab computer not working, Projector issue',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty)
                    return 'Please enter a title';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Detailed Description*',
                  hintText: 'Describe the issue in detail...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty)
                    return 'Please enter a description';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _roomController,
                decoration: InputDecoration(
                  labelText: 'Room/Lab No.*',
                  hintText: 'e.g., Lab 101, Room 205',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty)
                    return 'Please enter room number';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('Add Photo'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue.shade700,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _getLocation,
                      icon: const Icon(Icons.location_on),
                      label: const Text('Add Location'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue.shade700,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              if (_image != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16.0),
                  child: Image.file(_image!, height: 100),
                ),
              if (_location != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    'Location: $_location',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: colorScheme.primary)),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue.shade700,
            foregroundColor: Colors.white,
          ),
          child: const Text('Submit Complaint'),
        ),
      ],
    );
  }
}

// Notifications Page
class NotificationsPage extends StatefulWidget {
  final String userEmail;
  final NotificationService notificationService;

  const NotificationsPage({
    required this.userEmail,
    required this.notificationService,
    super.key,
  });

  @override
  _NotificationsPageState createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.notificationService.markAllNotificationsAsRead(widget.userEmail);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.checklist),
            onPressed: () => widget.notificationService
                .markAllNotificationsAsRead(widget.userEmail),
            tooltip: 'Mark all as read',
          ),
        ],
      ),
      body: StreamBuilder<List<ComplaintNotification>>(
        stream: widget.notificationService.getUserNotifications(
          widget.userEmail,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No notifications yet',
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'You will get notifications when admins respond to your complaints',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          final notifications = snapshot.data!;
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: notifications.length,
            itemBuilder: (context, index) {
              final notification = notifications[index];
              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 12),
                color: notification.isRead ? Colors.white : Colors.blue.shade50,
                child: ListTile(
                  leading: Icon(
                    Icons.admin_panel_settings,
                    color: Colors.blue.shade700,
                  ),
                  title: Text(
                    'Admin Response: ${notification.complaintTitle}',
                    style: TextStyle(
                      fontWeight: notification.isRead
                          ? FontWeight.normal
                          : FontWeight.bold,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notification.responseText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'By: ${notification.adminName} • ${DateFormat('MMM dd, HH:mm').format(notification.respondedAt)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                  trailing: !notification.isRead
                      ? Container(
                          width: 12,
                          height: 12,
                          decoration: const BoxDecoration(
                            color: Colors.blue,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => ComplaintDetailsWithResponses(
                          complaintId: notification.complaintId,
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// Complaint Details with Responses Page
class ComplaintDetailsWithResponses extends StatelessWidget {
  final String complaintId;

  const ComplaintDetailsWithResponses({required this.complaintId, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complaint Details'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('cs_department_complaints')
            .doc(complaintId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          if (!snapshot.hasData || !snapshot.data!.exists)
            return const Center(child: Text('Complaint not found'));

          final complaint = Complaint.fromFirestore(snapshot.data!);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Complaint Details
                Card(
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          complaint.title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text('Category: ${complaint.category}'),
                        Text('Status: ${complaint.status}'),
                        Text(
                          'Submitted: ${DateFormat('MMM dd, yyyy - HH:mm').format(complaint.submittedAt)}',
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Description:',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(complaint.description),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Admin Responses
                Card(
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Admin Responses',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (complaint.responses == null ||
                            complaint.responses!.isEmpty)
                          const Text('No responses yet'),
                        if (complaint.responses != null &&
                            complaint.responses!.isNotEmpty)
                          ...complaint.responses!.map((response) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    response.responseText,
                                    style: const TextStyle(fontSize: 16),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'By: ${response.respondedBy} • ${DateFormat('MMM dd, HH:mm').format(response.respondedAt)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// CS Department Complaint Details Dialog
class CSComplaintDetailsDialog extends StatelessWidget {
  final Complaint complaint;
  const CSComplaintDetailsDialog({required this.complaint, super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(
        complaint.title,
        style: TextStyle(color: colorScheme.onSurface),
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDetailRow(
              'Category:',
              complaint.category,
              colorScheme,
              Colors.blue.shade700,
            ),
            _buildDetailRow(
              'Status:',
              complaint.status,
              colorScheme,
              _getStatusColor(complaint.status),
            ),
            _buildDetailRow(
              'Submitted By:',
              complaint.submittedBy,
              colorScheme,
            ),
            _buildDetailRow(
              'Date:',
              DateFormat('MMM dd, yyyy - HH:mm').format(complaint.submittedAt),
              colorScheme,
            ),
            if (complaint.roomNumber != null)
              _buildDetailRow(
                'Room/Lab No:',
                complaint.roomNumber!,
                colorScheme,
              ),
            const SizedBox(height: 16),
            Text(
              'Description:',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              complaint.description,
              style: TextStyle(color: colorScheme.onSurface.withOpacity(0.8)),
            ),

            // Show Admin Responses
            if (complaint.responses != null &&
                complaint.responses!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Admin Responses:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              ...complaint.responses!.map((response) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        response.responseText,
                        style: const TextStyle(fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'By: ${response.respondedBy} • ${DateFormat('MMM dd, HH:mm').format(response.respondedAt)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ],

            if (complaint.imagePath != null)
              Padding(
                padding: const EdgeInsets.only(top: 16.0),
                child: Image.file(File(complaint.imagePath!)),
              ),
            if (complaint.location != null)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text('Location: ${complaint.location}'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Close', style: TextStyle(color: colorScheme.primary)),
        ),
      ],
    );
  }

  Widget _buildDetailRow(
    String label,
    String value,
    ColorScheme colorScheme, [
    Color? valueColor,
  ]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label ',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? colorScheme.onSurface,
                fontWeight: valueColor != null
                    ? FontWeight.bold
                    : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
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
}

// Profile Info with Feedback Option
class _ProfileInfo extends StatelessWidget {
  final VoidCallback onLogout;
  final VoidCallback onMyComplaints;
  final VoidCallback onFeedback;

  const _ProfileInfo({
    required this.onLogout,
    required this.onMyComplaints,
    required this.onFeedback,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentUser = FirebaseAuth.instance.currentUser;
    final userEmail = currentUser?.email ?? 'N/A';

    return PopupMenuButton<String>(
      onSelected: (String value) {
        if (value == 'logout')
          onLogout();
        else if (value == 'myComplaints')
          onMyComplaints();
        else if (value == 'feedback')
          onFeedback();
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'profile',
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current User',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                userEmail,
                style: TextStyle(color: colorScheme.onSurface.withOpacity(0.7)),
              ),
              Text(
                'Date: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
                style: TextStyle(color: colorScheme.onSurface.withOpacity(0.7)),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'myComplaints',
          child: Row(
            children: [
              Icon(Icons.list_alt, color: colorScheme.onSurface),
              const SizedBox(width: 8),
              Text(
                'My Complaints',
                style: TextStyle(color: colorScheme.onSurface),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'feedback',
          child: Row(
            children: [
              Icon(Icons.feedback, color: Colors.orange),
              const SizedBox(width: 8),
              Text(
                'Give Feedback',
                style: TextStyle(color: colorScheme.onSurface),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout, color: colorScheme.error),
              const SizedBox(width: 8),
              Text('Logout', style: TextStyle(color: colorScheme.error)),
            ],
          ),
        ),
      ],
      icon: Icon(Icons.account_circle, color: colorScheme.onPrimary, size: 36),
    );
  }
}

// Feedback Dialog
class FeedbackDialog extends StatefulWidget {
  const FeedbackDialog({super.key});

  @override
  _FeedbackDialogState createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  final _feedbackController = TextEditingController();
  final _suggestionController = TextEditingController();
  int _rating = 5;
  bool _isSubmitting = false;

  void _submitFeedback() async {
    if (_feedbackController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your feedback')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      final feedback = Feedback(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        userId: currentUser!.uid,
        userEmail: currentUser.email ?? 'Unknown',
        feedbackText: _feedbackController.text,
        rating: _rating,
        submittedAt: DateTime.now(),
        suggestion: _suggestionController.text.isEmpty
            ? null
            : _suggestionController.text,
      );

      await FirebaseFirestore.instance
          .collection('user_feedback')
          .add(feedback.toFirestore());
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thank you for your feedback!')),
        );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting feedback: $e')),
        );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Send Feedback'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How would you rate our complaint system?',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                return IconButton(
                  icon: Icon(
                    index < _rating ? Icons.star : Icons.star_border,
                    color: Colors.amber,
                    size: 32,
                  ),
                  onPressed: () => setState(() => _rating = index + 1),
                );
              }),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _feedbackController,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Your Feedback*',
                hintText: 'Tell us about your experience...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _suggestionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Suggestions (Optional)',
                hintText: 'Any suggestions for improvement?',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submitFeedback,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue.shade700,
            foregroundColor: Colors.white,
          ),
          child: _isSubmitting
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Submit Feedback'),
        ),
      ],
    );
  }
}

// Complaint History Page
class ComplaintHistoryPage extends StatefulWidget {
  final String currentUserEmail;
  const ComplaintHistoryPage({required this.currentUserEmail, super.key});

  @override
  State<ComplaintHistoryPage> createState() => _ComplaintHistoryPageState();
}

class _ComplaintHistoryPageState extends State<ComplaintHistoryPage> {
  String _selectedStatus = 'All';
  String _selectedCategory = 'All';
  late List<String> _statusFilters;
  final List<String> _categoryFilters = [
    'All',
    'Infrastructure Complaints',
    'Academic Complaints',
    'Network & Wi-Fi Complaints',
    'General',
  ];

  @override
  void initState() {
    super.initState();
    _statusFilters = ['All', 'Pending', 'In Progress', 'Resolved'];
  }

  List<Complaint> _filterUserComplaints(List<Complaint> allComplaints) {
    final userComplaints = allComplaints
        .where((complaint) => complaint.submittedBy == widget.currentUserEmail)
        .toList();
    List<Complaint> filtered = userComplaints;
    if (_selectedStatus != 'All')
      filtered = filtered
          .where((complaint) => complaint.status == _selectedStatus)
          .toList();
    if (_selectedCategory != 'All')
      filtered = filtered
          .where((complaint) => complaint.category == _selectedCategory)
          .toList();
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My CS Department Complaints'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.blue.shade800, Colors.blue.shade400],
          ),
        ),
        child: Column(
          children: [
            // Filter Row
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                children: [
                  // Status Filter
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 6.0,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 2.0),
                            child: Text(
                              'Status:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.blue.shade800,
                              ),
                            ),
                          ),
                          DropdownButton<String>(
                            value: _selectedStatus,
                            icon: Icon(
                              Icons.filter_list,
                              color: Colors.blue.shade800,
                              size: 16,
                            ),
                            style: TextStyle(
                              color: Colors.blue.shade800,
                              fontSize: 10,
                            ),
                            dropdownColor: Colors.white,
                            underline: const SizedBox(),
                            onChanged: (String? newValue) {
                              if (newValue != null)
                                setState(() => _selectedStatus = newValue);
                            },
                            items: _statusFilters.map<DropdownMenuItem<String>>(
                              (String value) {
                                return DropdownMenuItem<String>(
                                  value: value,
                                  child: Text(
                                    value,
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                );
                              },
                            ).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Category Filter
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 6.0,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 2.0),
                            child: Text(
                              'Category:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.blue.shade800,
                              ),
                            ),
                          ),
                          DropdownButton<String>(
                            value: _selectedCategory,
                            icon: Icon(
                              Icons.category,
                              color: Colors.blue.shade800,
                              size: 16,
                            ),
                            style: TextStyle(
                              color: Colors.blue.shade800,
                              fontSize: 9,
                            ),
                            dropdownColor: Colors.white,
                            underline: const SizedBox(),
                            onChanged: (String? newValue) {
                              if (newValue != null)
                                setState(() => _selectedCategory = newValue);
                            },
                            items: _categoryFilters
                                .map<DropdownMenuItem<String>>((String value) {
                                  return DropdownMenuItem<String>(
                                    value: value,
                                    child: Container(
                                      constraints: BoxConstraints(
                                        maxWidth:
                                            MediaQuery.of(context).size.width *
                                            0.2,
                                      ),
                                      child: Text(
                                        value == 'All'
                                            ? 'All'
                                            : value.replaceAll(
                                                ' Complaints',
                                                '',
                                              ),
                                        style: const TextStyle(fontSize: 9),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  );
                                })
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('cs_department_complaints')
                    .orderBy('submittedAt', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting)
                    return const Center(child: CircularProgressIndicator());
                  if (snapshot.hasError)
                    return Center(child: Text('Error: ${snapshot.error}'));
                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty)
                    return Center(
                      child: Text(
                        'No complaints found in CS Department.',
                        style: TextStyle(fontSize: 16, color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),
                    );

                  final allComplaints = snapshot.data!.docs
                      .map((doc) => Complaint.fromFirestore(doc))
                      .toList();
                  final filteredComplaints = _filterUserComplaints(
                    allComplaints,
                  );

                  if (filteredComplaints.isEmpty)
                    return Center(
                      child: Text(
                        _selectedStatus == 'All' && _selectedCategory == 'All'
                            ? 'You have not submitted any CS Department complaints.'
                            : 'You have no matching complaints.',
                        style: TextStyle(fontSize: 16, color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),
                    );

                  return ListView.builder(
                    padding: const EdgeInsets.all(12.0),
                    itemCount: filteredComplaints.length,
                    itemBuilder: (context, index) {
                      final complaint = filteredComplaints[index];
                      return Card(
                        elevation: 4,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        margin: const EdgeInsets.symmetric(vertical: 6.0),
                        color: Colors.white.withOpacity(0.9),
                        child: ListTile(
                          leading: const Icon(
                            Icons.computer,
                            color: Colors.blue,
                            size: 24,
                          ),
                          title: Text(
                            complaint.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Status: ${complaint.status}',
                                style: TextStyle(fontSize: 11),
                              ),
                              Text(
                                'Category: ${complaint.category}',
                                style: TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _getStatusColor(complaint.status),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              complaint.status.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 9,
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          onTap: () => showDialog(
                            context: context,
                            builder: (context) =>
                                CSComplaintDetailsDialog(complaint: complaint),
                          ),
                        ),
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
}
