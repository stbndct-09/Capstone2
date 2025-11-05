import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import '../utils/time_utils.dart';
import 'package:url_launcher/url_launcher.dart';

class MyAppointmentsPage extends StatefulWidget {
  const MyAppointmentsPage({Key? key}) : super(key: key);

  @override
  State<MyAppointmentsPage> createState() => _MyAppointmentsPageState();
}

class _MyAppointmentsPageState extends State<MyAppointmentsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  bool _isLoading = true;
  List<Map<String, dynamic>> _appointments = [];
  String _selectedFilter =
      'all'; // all, upcoming, completed, cancelled, waiting_for_approval, rate
  Map<String, dynamic>? _userProfile;
  Map<String, int> _appointmentRatings =
      {}; // Store ratings for each appointment

  StreamSubscription<DatabaseEvent>? _appointmentsListener;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    _loadAppointments();
    _listenForApprovalUpdates();
  }

  @override
  void dispose() {
    _appointmentsListener?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh user profile when page becomes active
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Try customer_authentication first
      var snapshot = await _database
          .child('customer_authentication')
          .child(user.uid)
          .get();

      if (snapshot.exists) {
        setState(() {
          _userProfile = Map<String, dynamic>.from(snapshot.value as Map);
        });
        print(
          'User profile loaded from customer_authentication: ${_userProfile?['name']}',
        );
        return;
      }

      // Fallback to customer_accounts
      snapshot = await _database
          .child('customer_accounts')
          .child(user.uid)
          .get();

      if (snapshot.exists) {
        setState(() {
          _userProfile = Map<String, dynamic>.from(snapshot.value as Map);
        });
        print(
          'User profile loaded from customer_accounts: ${_userProfile?['name']}',
        );

        // Also save to customer_authentication for future use
        await _database
            .child('customer_authentication')
            .child(user.uid)
            .set(_userProfile);
        print('Profile copied to customer_authentication');
      } else {
        print('No user profile found in either location');
        // Create a basic profile with current user info
        final basicProfile = {
          'name': user.displayName ?? 'User',
          'email': user.email ?? '',
          'contactNumber': '',
          'address': '',
          'createdAt': DateTime.now().toIso8601String(),
        };
        setState(() {
          _userProfile = basicProfile;
        });
        await _database
            .child('customer_authentication')
            .child(user.uid)
            .set(basicProfile);
        print('Created basic profile: ${_userProfile?['name']}');
      }
    } catch (e) {
      print('Error loading user profile: $e');
    }
  }

  Future<void> _refreshProfileAndAppointments() async {
    await _loadUserProfile();
    await _loadAppointments();
    setState(() {}); // Force UI update
  }

  Future<void> _loadAppointments() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      setState(() {
        _isLoading = true;
      });

      final snapshot = await _database
          .child('user_appointments')
          .child(user.uid)
          .get();

      if (snapshot.exists) {
        final data = snapshot.value as Map<dynamic, dynamic>;
        final appointments = <Map<String, dynamic>>[];

        data.forEach((key, value) {
          if (value is Map<dynamic, dynamic>) {
            appointments.add({
              'id': key,
              ...value.map((k, v) => MapEntry(k.toString(), v)),
            });

            // Load existing rating if available
            if (value['rating'] != null) {
              _appointmentRatings[key] = value['rating'] as int;
            }
          }
        });

        // Sort by date and time (latest first)
        appointments.sort((a, b) {
          final dateA =
              DateTime.tryParse('${a['date']} ${a['time']}') ?? DateTime(2000);
          final dateB =
              DateTime.tryParse('${b['date']} ${b['time']}') ?? DateTime(2000);
          return dateB.compareTo(dateA); // Changed to show latest first
        });

        setState(() {
          _appointments = appointments;
          _isLoading = false;
        });
      } else {
        setState(() {
          _appointments = [];
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error loading appointments: $e');
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading appointments: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _listenForApprovalUpdates() {
    final user = _auth.currentUser;
    if (user == null) return;

    // Listen for changes in user appointments
    _appointmentsListener = _database
        .child('user_appointments')
        .child(user.uid)
        .onValue
        .listen((event) {
          if (event.snapshot.exists) {
            final data = event.snapshot.value as Map<dynamic, dynamic>;
            final appointments = <Map<String, dynamic>>[];

            data.forEach((key, value) {
              if (value is Map<dynamic, dynamic>) {
                appointments.add({
                  'id': key,
                  ...value.map((k, v) => MapEntry(k.toString(), v)),
                });
              }
            });

            // Check for status changes and show notifications
            for (final appointment in appointments) {
              final status = appointment['status'];
              final appointmentId = appointment['id'];

              // Check for approved cancellations
              if (status == 'cancelled' &&
                  appointment['cancelledBy'] == 'Admin' &&
                  !appointment.containsKey(
                    'notificationShown_cancel_$appointmentId',
                  )) {
                _showApprovalNotification(
                  'Your cancellation request has been approved!',
                );
                // Mark notification as shown to prevent duplicates
                _markNotificationShown(appointmentId, 'cancel');
              }
              // Check for approved reschedules
              else if (status == 'rescheduled' &&
                  appointment['rescheduledBy'] == 'Admin' &&
                  !appointment.containsKey(
                    'notificationShown_reschedule_$appointmentId',
                  )) {
                _showApprovalNotification(
                  'Your reschedule request has been approved!',
                );
                // Mark notification as shown to prevent duplicates
                _markNotificationShown(appointmentId, 'reschedule');
              }
              // Check for rejected requests
              else if (status == 'scheduled' &&
                  appointment['approvalRejected'] == true &&
                  !appointment.containsKey(
                    'notificationShown_reject_$appointmentId',
                  )) {
                _showRejectionNotification(
                  'Your request has been rejected. Please contact support for more information.',
                );
                // Mark notification as shown to prevent duplicates
                _markNotificationShown(appointmentId, 'reject');
              }
            }

            // Update the appointments list
            if (mounted) {
              setState(() {
                _appointments = appointments;
              });
            }
          }
        });
  }

  void _showApprovalNotification(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 4),
        action: SnackBarAction(
          label: 'View',
          textColor: Colors.white,
          onPressed: () {
            // Optionally navigate to appointments or refresh
            _loadAppointments();
          },
        ),
      ),
    );
  }

  void _showRejectionNotification(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 6),
        action: SnackBarAction(
          label: 'View',
          textColor: Colors.white,
          onPressed: () {
            // Optionally navigate to appointments or refresh
            _loadAppointments();
          },
        ),
      ),
    );
  }

  Future<void> _markNotificationShown(String appointmentId, String type) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      await _database
          .child('user_appointments')
          .child(user.uid)
          .child(appointmentId)
          .update({'notificationShown_${type}_$appointmentId': true});
    } catch (e) {
      print('Error marking notification as shown: $e');
    }
  }

  Future<void> _saveRating(String appointmentId, int rating) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Save rating to user's appointment
      await _database
          .child('user_appointments')
          .child(user.uid)
          .child(appointmentId)
          .update({
            'rating': rating,
            'ratedAt': DateTime.now().toIso8601String(),
            'ratedBy': user.uid,
          });

      // Rating is now stored only in user_appointments
      // The admin ratings page will read from user_appointments

      setState(() {
        _appointmentRatings[appointmentId] = rating;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Thank you for your rating!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      print('Error saving rating: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving rating. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  List<Map<String, dynamic>> get _filteredAppointments {
    if (_selectedFilter == 'all') return _appointments;

    return _appointments.where((appointment) {
      final status = appointment['status'] ?? 'scheduled';
      switch (_selectedFilter) {
        case 'upcoming':
          return status == 'scheduled';
        case 'completed':
          return status == 'completed';
        case 'cancelled':
          return status == 'cancelled';
        case 'waiting_for_approval':
          return status == 'waiting_for_approval';
        case 'rate':
          // Show completed appointments that haven't been rated yet
          return status == 'completed' &&
              (appointment['rating'] == null || appointment['rating'] == 0);
        default:
          return true;
      }
    }).toList();
  }

  Future<void> _updateAppointmentStatus(
    String appointmentId,
    String status,
  ) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // For cancel requests, send notification to admin for approval
      if (status == 'cancelled') {
        await _sendCancelRequest(appointmentId);
        return;
      }

      // For other status updates, update directly
      await _database
          .child('user_appointments')
          .child(user.uid)
          .child(appointmentId)
          .update({
            'status': status,
            'updatedAt': DateTime.now().toIso8601String(),
          });

      await _loadAppointments();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Appointment $status successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      print('Error updating appointment: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error updating appointment: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _sendCancelRequest(String appointmentId) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Get appointment details
      final appointmentSnapshot = await _database
          .child('user_appointments')
          .child(user.uid)
          .child(appointmentId)
          .get();

      if (!appointmentSnapshot.exists) return;

      final appointmentData = Map<String, dynamic>.from(
        appointmentSnapshot.value as Map,
      );

      // Update appointment status to waiting for approval
      await _database
          .child('user_appointments')
          .child(user.uid)
          .child(appointmentId)
          .update({
            'status': 'waiting_for_approval',
            'approvalType': 'cancel',
            'requestedAt': DateTime.now().toIso8601String(),
            'updatedAt': DateTime.now().toIso8601String(),
            // Clear any previous rejection status
            'approvalRejected': null,
            'rejectedAt': null,
            'rejectedBy': null,
            'rejectionReason': null,
          });

      // Create notification for admin
      final notificationData = {
        'type': 'cancel_request',
        'appointmentId': appointmentId,
        'customerId': user.uid,
        'customerName': appointmentData['customerName'] ?? 'Unknown',
        'service': appointmentData['service'] ?? 'Unknown Service',
        'date': appointmentData['date'] ?? '',
        'time': appointmentData['time'] ?? '',
        'price': appointmentData['price'] ?? 0,
        'status': 'pending',
        'requestedAt': DateTime.now().toIso8601String(),
        'message':
            'Customer ${appointmentData['customerName']} wants to cancel their ${appointmentData['service']} appointment on ${appointmentData['date']} at ${appointmentData['time']}',
      };

      // Send notification to admin
      await _database.child('admin_notifications').push().set(notificationData);

      // Reload appointments to show updated status
      await _loadAppointments();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cancel request sent to admin for approval'),
          backgroundColor: Colors.orange,
        ),
      );
    } catch (e) {
      print('Error sending cancel request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error sending cancel request: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _showRescheduleDialog(Map<String, dynamic> appointment) async {
    final DateTime? newDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(Duration(days: 365)),
    );

    if (newDate != null) {
      final TimeOfDay? newTime = await TimeUtils.showTimePicker24Hour(
        context,
        initialTime: TimeOfDay.now(),
      );

      if (newTime != null) {
        await _sendRescheduleRequest(appointment, newDate, newTime);
      }
    }
  }

  Future<void> _sendRescheduleRequest(
    Map<String, dynamic> appointment,
    DateTime newDate,
    TimeOfDay newTime,
  ) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Update appointment status to waiting for approval
      await _database
          .child('user_appointments')
          .child(user.uid)
          .child(appointment['id'])
          .update({
            'status': 'waiting_for_approval',
            'approvalType': 'reschedule',
            'requestedAt': DateTime.now().toIso8601String(),
            'updatedAt': DateTime.now().toIso8601String(),
            'requestedNewDate': DateFormat('yyyy-MM-dd').format(newDate),
            'requestedNewTime': TimeUtils.formatTime24Hour(newTime),
            // Clear any previous rejection status
            'approvalRejected': null,
            'rejectedAt': null,
            'rejectedBy': null,
            'rejectionReason': null,
          });

      // Create notification for admin
      final notificationData = {
        'type': 'reschedule_request',
        'appointmentId': appointment['id'],
        'customerId': user.uid,
        'customerName': appointment['customerName'] ?? 'Unknown',
        'service': appointment['service'] ?? 'Unknown Service',
        'originalDate': appointment['date'] ?? '',
        'originalTime': appointment['time'] ?? '',
        'newDate': DateFormat('yyyy-MM-dd').format(newDate),
        'newTime':
            '${newTime.hour.toString().padLeft(2, '0')}:${newTime.minute.toString().padLeft(2, '0')}',
        'price': appointment['price'] ?? 0,
        'status': 'pending',
        'requestedAt': DateTime.now().toIso8601String(),
        'message':
            'Customer ${appointment['customerName']} wants to reschedule their ${appointment['service']} appointment from ${appointment['date']} ${appointment['time']} to ${DateFormat('yyyy-MM-dd').format(newDate)} ${'${newTime.hour.toString().padLeft(2, '0')}:${newTime.minute.toString().padLeft(2, '0')}'}',
      };

      // Send notification to admin
      await _database.child('admin_notifications').push().set(notificationData);

      // Reload appointments to show updated status
      await _loadAppointments();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reschedule request sent to admin for approval'),
          backgroundColor: Colors.orange,
        ),
      );
    } catch (e) {
      print('Error sending reschedule request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error sending reschedule request: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showHistoryDialog() {
    // Filter completed, done, and cancelled appointments
    final historyAppointments = _appointments.where((appointment) {
      final status = appointment['status']?.toString().toLowerCase();
      return status == 'completed' || status == 'done' || status == 'cancelled';
    }).toList();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.history, color: Colors.pink[700]),
              SizedBox(width: 8),
              Text('History'),
            ],
          ),
          content: Container(
            width: double.maxFinite,
            height: 400,
            child: historyAppointments.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.event_busy,
                          size: 64,
                          color: Colors.grey[400],
                        ),
                        SizedBox(height: 16),
                        Text(
                          'No history found',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.grey[600],
                            fontFamily: 'Poppins',
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Completed, done, and cancelled appointments will appear here',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[500],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: historyAppointments.length,
                    itemBuilder: (context, index) {
                      final appointment = historyAppointments[index];
                      return _buildHistoryAppointmentCard(appointment);
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHistoryAppointmentCard(Map<String, dynamic> appointment) {
    final status = appointment['status']?.toString().toLowerCase() ?? '';
    final date = appointment['date'] ?? '';
    final time = appointment['time'] ?? '';
    final service = appointment['service'] ?? 'Unknown Service';
    final statusColor = _getStatusColor(status);
    final statusIcon = _getStatusIcon(status);

    return Card(
      margin: EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: statusColor.withOpacity(0.1),
          child: Icon(statusIcon, color: statusColor),
        ),
        title: Text(
          service,
          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Poppins'),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$date at $time'),
            Row(
              children: [
                Icon(statusIcon, size: 16, color: statusColor),
                SizedBox(width: 4),
                Text(
                  status.toUpperCase(),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
        isThreeLine: true,
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'done':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'done':
        return Icons.check_circle;
      case 'cancelled':
        return Icons.cancel;
      default:
        return Icons.help;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[700],
        title: Text(
          'My Appointments',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontFamily: 'Poppins',
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.history, color: Colors.white),
            onPressed: _showHistoryDialog,
            tooltip: 'View History',
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Colors.white),
            onPressed: _refreshProfileAndAppointments,
            tooltip: 'Refresh Profile & Appointments',
          ),
        ],
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        elevation: 0,
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.pink[700]!),
              ),
            )
          : Column(
              children: [
                // Filter buttons
                Container(
                  padding: EdgeInsets.all(16),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('all', 'All'),
                        SizedBox(width: 8),
                        _buildFilterChip('upcoming', 'Upcoming'),
                        SizedBox(width: 8),
                        _buildFilterChip('waiting_for_approval', 'Pending'),
                        SizedBox(width: 8),
                        _buildFilterChip('completed', 'Completed'),
                        SizedBox(width: 8),
                        _buildFilterChip('cancelled', 'Cancelled'),
                        SizedBox(width: 8),
                        _buildFilterChip('rate', 'Rate'),
                      ],
                    ),
                  ),
                ),
                // Appointments list
                Expanded(
                  child: _filteredAppointments.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _selectedFilter == 'rate'
                                    ? Icons.star_border
                                    : Icons.calendar_today,
                                size: 64,
                                color: Colors.grey[400],
                              ),
                              SizedBox(height: 16),
                              Text(
                                _selectedFilter == 'rate'
                                    ? 'No appointments to rate'
                                    : 'No appointments found',
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Colors.grey[600],
                                  fontFamily: 'Poppins',
                                ),
                              ),
                              SizedBox(height: 8),
                              Text(
                                _selectedFilter == 'rate'
                                    ? 'All completed appointments have been rated!'
                                    : 'Book your first appointment!',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[500],
                                  fontFamily: 'Poppins',
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: EdgeInsets.all(16),
                          itemCount: _filteredAppointments.length,
                          itemBuilder: (context, index) {
                            final appointment = _filteredAppointments[index];
                            return _buildAppointmentCard(appointment);
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _selectedFilter == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() {
          _selectedFilter = value;
        });
      },
      selectedColor: Colors.pink[200],
      checkmarkColor: Colors.pink[800],
      labelStyle: TextStyle(
        color: isSelected ? Colors.pink[800] : Colors.grey[600],
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontFamily: 'Poppins',
      ),
    );
  }

  Widget _buildAppointmentCard(Map<String, dynamic> appointment) {
    final status = appointment['status'] ?? 'scheduled';
    final date = appointment['date'] ?? '';
    final time = appointment['time'] ?? '';
    final service = appointment['service'] ?? 'Unknown Service';
    final googleMeetLink = appointment['googleMeetLink'] ?? '';

    // Safely convert price to double
    double price = 0.0;
    if (appointment['price'] != null) {
      if (appointment['price'] is double) {
        price = appointment['price'] as double;
      } else if (appointment['price'] is int) {
        price = (appointment['price'] as int).toDouble();
      } else if (appointment['price'] is String) {
        price = double.tryParse(appointment['price'] as String) ?? 0.0;
      }
    }

    // Try to get customer name from various possible fields
    String customer = 'Unknown Customer';

    // First try appointment fields
    if (appointment['customerName'] != null &&
        appointment['customerName'].toString().isNotEmpty) {
      customer = appointment['customerName'].toString();
    } else if (appointment['customer'] != null &&
        appointment['customer'].toString().isNotEmpty) {
      customer = appointment['customer'].toString();
    } else if (appointment['name'] != null &&
        appointment['name'].toString().isNotEmpty) {
      customer = appointment['name'].toString();
    }
    // Then try user profile
    else if (_userProfile?['name'] != null &&
        _userProfile!['name'].toString().isNotEmpty) {
      customer = _userProfile!['name'].toString();
    }
    // Finally try Firebase Auth display name
    else if (_auth.currentUser?.displayName != null &&
        _auth.currentUser!.displayName!.isNotEmpty) {
      customer = _auth.currentUser!.displayName!;
    }

    print('Customer name resolution:');
    print('  appointment[customerName]: ${appointment['customerName']}');
    print('  appointment[customer]: ${appointment['customer']}');
    print('  appointment[name]: ${appointment['name']}');
    print('  _userProfile[name]: ${_userProfile?['name']}');
    print('  Firebase Auth displayName: ${_auth.currentUser?.displayName}');
    print('  Final customer name: $customer');

    Color statusColor;
    IconData statusIcon;
    switch (status) {
      case 'scheduled':
        statusColor = Colors.blue;
        statusIcon = Icons.schedule;
        break;
      case 'completed':
        statusColor = Colors.green;
        statusIcon = Icons.check_circle;
        break;
      case 'cancelled':
        statusColor = Colors.red;
        statusIcon = Icons.cancel;
        break;
      case 'rescheduled':
        statusColor = Colors.orange;
        statusIcon = Icons.update;
        break;
      case 'waiting_for_approval':
        statusColor = Colors.orange;
        statusIcon = Icons.pending;
        break;
      default:
        statusColor = Colors.grey;
        statusIcon = Icons.help;
    }

    return Card(
      margin: EdgeInsets.only(bottom: 16),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with status
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(statusIcon, color: statusColor, size: 20),
                    SizedBox(width: 8),
                    Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        fontFamily: 'Poppins',
                      ),
                    ),
                  ],
                ),
                Text(
                  '₱${price.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: Colors.pink[700],
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    fontFamily: 'Poppins',
                  ),
                ),
              ],
            ),
            SizedBox(height: 12),
            // Appointment details
            _buildDetailRow(Icons.person, 'Customer', customer),
            // Show customer contact info if available
            if (_userProfile?['contactNumber'] != null &&
                _userProfile!['contactNumber'].toString().isNotEmpty)
              _buildDetailRow(
                Icons.phone,
                'Contact',
                _userProfile!['contactNumber'],
              ),
            if (_userProfile?['email'] != null &&
                _userProfile!['email'].toString().isNotEmpty)
              _buildDetailRow(Icons.email, 'Email', _userProfile!['email']),
            _buildDetailRow(Icons.spa, 'Service', service),
            _buildDetailRow(Icons.calendar_today, 'Date', date),
            _buildDetailRow(Icons.access_time, 'Time', time),

            // Google Meet Link (for virtual appointments)
            if (googleMeetLink.isNotEmpty) ...[
              SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.video_call,
                          color: Colors.blue[700],
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Google Meet Link',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.blue[700],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.grey[300]!),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              googleMeetLink,
                              style: TextStyle(
                                color: Colors.grey[700],
                                fontSize: 12,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: () => _launchGoogleMeet(googleMeetLink),
                            icon: Icon(Icons.launch, size: 16),
                            label: Text('Join'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue[600],
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (status == 'scheduled' || status == 'rescheduled') ...[
              SizedBox(height: 12),
              // ...existing code...
            ],

            // Rating system for completed appointments
            if (status == 'completed') ...[
              SizedBox(height: 16),
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _selectedFilter == 'rate'
                      ? Colors.amber[50]
                      : Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _selectedFilter == 'rate'
                        ? Colors.amber[200]!
                        : Colors.green[200]!,
                  ),
                ),
                child: _buildStarRating(
                  appointment['id'],
                  _appointmentRatings[appointment['id']] ?? 0,
                ),
              ),
            ],

            SizedBox(height: 16),
            // Action buttons
            if (status == 'scheduled' || status == 'rescheduled')
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showRescheduleDialog(appointment),
                      icon: Icon(Icons.update, size: 18),
                      label: Text('Reschedule'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _updateAppointmentStatus(
                        appointment['id'],
                        'cancelled',
                      ),
                      icon: Icon(Icons.cancel, size: 18),
                      label: Text('Cancel'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else if (status == 'waiting_for_approval')
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.pending, color: Colors.orange[700], size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Waiting for admin approval (${appointment['approvalType'] ?? 'request'})',
                        style: TextStyle(
                          color: Colors.orange[700],
                          fontWeight: FontWeight.w500,
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (status == 'scheduled' &&
                appointment['approvalRejected'] == true)
              Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red[200]!),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.cancel, color: Colors.red[700], size: 20),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Request rejected by admin',
                            style: TextStyle(
                              color: Colors.red[700],
                              fontWeight: FontWeight.w500,
                              fontFamily: 'Poppins',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _showRescheduleDialog(appointment),
                          icon: Icon(Icons.update, size: 18),
                          label: Text('Try Reschedule Again'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _updateAppointmentStatus(
                            appointment['id'],
                            'cancelled',
                          ),
                          icon: Icon(Icons.cancel, size: 18),
                          label: Text('Try Cancel Again'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.grey[600]),
          SizedBox(width: 8),
          Text(
            '$label: ',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: Colors.grey[700],
              fontFamily: 'Poppins',
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: Colors.grey[800], fontFamily: 'Poppins'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStarRating(String appointmentId, int currentRating) {
    final isUnrated = currentRating == 0;
    final isRateCategory = _selectedFilter == 'rate';

    return Column(
      children: [
        SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isUnrated ? Icons.star_border : Icons.star,
              color: isRateCategory ? Colors.amber[700] : Colors.pink[700],
              size: 24,
            ),
            SizedBox(width: 8),
            Text(
              isUnrated
                  ? (isRateCategory
                        ? 'Please rate this service:'
                        : 'Rate this service:')
                  : 'Your rating:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isRateCategory ? Colors.amber[700] : Colors.pink[700],
                fontFamily: 'Poppins',
                fontSize: isRateCategory ? 16 : 14,
              ),
            ),
          ],
        ),
        if (isUnrated && isRateCategory) ...[
          SizedBox(height: 8),
          Text(
            'Your feedback helps us improve our services!',
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 12,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ],
        SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (index) {
            return GestureDetector(
              onTap: () {
                setState(() {
                  _appointmentRatings[appointmentId] = index + 1;
                });
              },
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  index < currentRating ? Icons.star : Icons.star_border,
                  color: Colors.amber,
                  size: isRateCategory ? 40 : 32,
                ),
              ),
            );
          }),
        ),
        SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: currentRating > 0
              ? () => _saveRating(appointmentId, currentRating)
              : null,
          icon: Icon(Icons.check, size: 18),
          label: Text(
            isUnrated ? 'Submit Rating' : 'Update Rating',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: isRateCategory
                ? Colors.amber[600]
                : Colors.pink[700],
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
        ),
        if (currentRating > 0) ...[
          SizedBox(height: 8),
          Text(
            'Thank you for your rating!',
            style: TextStyle(
              color: Colors.green[600],
              fontWeight: FontWeight.w500,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }

  // Launch Google Meet link
  Future<void> _launchGoogleMeet(String url) async {
    try {
      final Uri uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        _showError('Could not open Google Meet link');
      }
    } catch (e) {
      print('Error launching Google Meet: $e');
      _showError('Error opening Google Meet link');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
