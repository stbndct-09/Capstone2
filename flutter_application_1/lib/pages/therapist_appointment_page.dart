import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import '../utils/time_utils.dart';
import 'package:table_calendar/table_calendar.dart';
import 'dart:async';
import 'dart:math' as math;
import '../services/auth_guard.dart';
import '../services/user_service.dart';

class TherapistAppointmentPage extends StatefulWidget {
  const TherapistAppointmentPage({super.key});

  @override
  State<TherapistAppointmentPage> createState() =>
      _TherapistAppointmentPageState();
}

class _TherapistAppointmentPageState extends State<TherapistAppointmentPage> {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  final UserService _userService = UserService();
  List<Map<String, dynamic>> _appointments = [];
  List<Map<String, dynamic>> _filteredAppointments = [];
  String _selectedDate = '';
  String _selectedStatus = 'scheduled';
  bool _isLoading = false;
  bool _showCalendar = false;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  // Notification system
  int _notificationCount = 0;
  List<Map<String, dynamic>> _notifications = [];
  Set<String> _processedAppointmentIds = {};

  // Stream subscriptions for proper cleanup
  StreamSubscription<DatabaseEvent>? _appointmentsListener;

  // Get current therapist information
  Future<Map<String, String>> _getCurrentTherapistInfo() async {
    try {
      final userData = _userService.currentUserData;
      if (userData != null) {
        return {
          'name': userData['name'] ?? _userService.userName,
          'email': _userService.userEmail,
        };
      }
      return {'name': 'Therapist', 'email': 'therapist@example.com'};
    } catch (e) {
      return {'name': 'Therapist', 'email': 'therapist@example.com'};
    }
  }

  // Synchronous version for filtering
  Map<String, String> _getCurrentTherapistInfoSync() {
    try {
      final userData = _userService.currentUserData;
      if (userData != null) {
        return {
          'name': userData['name'] ?? _userService.userName,
          'email': _userService.userEmail,
        };
      }
      return {'name': 'Therapist', 'email': 'therapist@example.com'};
    } catch (e) {
      return {'name': 'Therapist', 'email': 'therapist@example.com'};
    }
  }

  @override
  void initState() {
    super.initState();
    _loadAppointments();
    _initializeNotificationSystem();
  }

  @override
  void dispose() {
    // Cancel all listeners to prevent memory leaks
    _appointmentsListener?.cancel();
    super.dispose();
  }

  void _loadAppointments() {
    setState(() {
      _isLoading = true;
    });

    // Load appointments from both admin and user appointments
    _appointmentsListener = _database.child('appointments').onValue.listen((
      event,
    ) {
      if (event.snapshot.exists) {
        final data = event.snapshot.value as Map<dynamic, dynamic>?;
        if (data != null) {
          // Clear existing admin appointments
          _appointments.removeWhere(
            (apt) => apt['source'] == 'admin_appointments',
          );

          final adminAppointments = <Map<String, dynamic>>[];
          data.forEach((key, value) {
            if (value is Map<dynamic, dynamic>) {
              adminAppointments.add({
                'id': key,
                ...Map<String, dynamic>.from(value),
                'source': 'admin_appointments',
              });
            }
          });

          if (mounted) {
            setState(() {
              _appointments.addAll(adminAppointments);
              _filterAppointments();
              _isLoading = false;
            });
          }
        }
      }
    });

    // Load user appointments
    _database.child('user_appointments').onValue.listen((event) {
      if (event.snapshot.exists) {
        final data = event.snapshot.value as Map<dynamic, dynamic>?;
        if (data != null) {
          // Clear existing user appointments
          _appointments.removeWhere(
            (apt) => apt['source'] == 'user_appointments',
          );

          final userAppointments = <Map<String, dynamic>>[];
          data.forEach((userId, userData) {
            if (userData is Map<dynamic, dynamic>) {
              userData.forEach((appointmentId, appointment) {
                if (appointment is Map<dynamic, dynamic>) {
                  userAppointments.add({
                    'id': '${userId}_$appointmentId',
                    ...Map<String, dynamic>.from(appointment),
                    'source': 'user_appointments',
                    'userId': userId,
                    'userAppointmentId': appointmentId,
                  });
                }
              });
            }
          });

          if (mounted) {
            setState(() {
              _appointments.addAll(userAppointments);
              _filterAppointments();
              _isLoading = false;
            });
          }
        }
      }
    });

    // Load historical records from inventory
    _loadHistoricalRecords();
  }

  void _loadHistoricalRecords() async {
    try {
      // Load completed services from inventory
      final completedServicesSnapshot = await _database
          .child('inventory/servicesCompleted')
          .get();

      if (completedServicesSnapshot.exists) {
        final data = completedServicesSnapshot.value as Map<dynamic, dynamic>?;
        if (data != null) {
          final therapistInfo = _getCurrentTherapistInfoSync();
          final therapistName = therapistInfo['name']!;
          final therapistEmail = therapistInfo['email']!;

          // Clear existing historical records
          _appointments.removeWhere(
            (apt) => apt['source'] == 'historical_completed',
          );

          final historicalAppointments = <Map<String, dynamic>>[];
          data.forEach((key, value) {
            if (value is Map<dynamic, dynamic>) {
              final record = Map<String, dynamic>.from(value);
              final source = record['source'] ?? '';

              // Only include records from this therapist
              if (source.contains(therapistName) ||
                  source.contains(therapistEmail) ||
                  source.contains('$therapistName ($therapistEmail)')) {
                historicalAppointments.add({
                  'id': 'historical_$key',
                  ...record,
                  'status': 'completed',
                  'source': 'historical_completed',
                  'completedBy': source,
                  'completedAt': record['completedAt'] ?? record['date'],
                });
              }
            }
          });

          if (mounted) {
            setState(() {
              _appointments.addAll(historicalAppointments);
              _filterAppointments();
            });
          }
        }
      }

      // Load failed appointments from inventory
      final failedAppointmentsSnapshot = await _database
          .child('inventory/appointmentsFailed')
          .get();

      if (failedAppointmentsSnapshot.exists) {
        final data = failedAppointmentsSnapshot.value as Map<dynamic, dynamic>?;
        if (data != null) {
          final therapistInfo = _getCurrentTherapistInfoSync();
          final therapistName = therapistInfo['name']!;
          final therapistEmail = therapistInfo['email']!;

          // Clear existing failed records
          _appointments.removeWhere(
            (apt) => apt['source'] == 'historical_failed',
          );

          final failedAppointments = <Map<String, dynamic>>[];
          data.forEach((key, value) {
            if (value is Map<dynamic, dynamic>) {
              final record = Map<String, dynamic>.from(value);
              final source = record['source'] ?? '';

              // Only include records from this therapist
              if (source.contains(therapistName) ||
                  source.contains(therapistEmail) ||
                  source.contains('$therapistName ($therapistEmail)')) {
                failedAppointments.add({
                  'id': 'failed_$key',
                  ...record,
                  'status': 'cancelled',
                  'source': 'historical_failed',
                  'cancelledBy': source,
                  'cancelledAt': record['failedAt'] ?? record['date'],
                });
              }
            }
          });

          if (mounted) {
            setState(() {
              _appointments.addAll(failedAppointments);
              _filterAppointments();
            });
          }
        }
      }
    } catch (e) {
      print('Error loading historical records: $e');
    }
  }

  void _filterAppointments() {
    setState(() {
      _filteredAppointments = _appointments.where((appointment) {
        bool statusMatch = appointment['status'] == _selectedStatus;
        bool dateMatch =
            _selectedDate.isEmpty || appointment['date'] == _selectedDate;

        // Special handling for "My Completed" tab
        if (_selectedStatus == 'completed') {
          // Show both current appointments and historical records
          final therapistInfo = _getCurrentTherapistInfoSync();
          final therapistName = therapistInfo['name']!;
          final therapistEmail = therapistInfo['email']!;
          final therapistSource = '$therapistName($therapistEmail)';

          // Check if this appointment was completed by the current therapist
          final completedBy = appointment['completedBy'] ?? '';
          final lastModifiedBy = appointment['lastModifiedBy'] ?? '';
          final source = appointment['source'] ?? '';

          bool completedByCurrentTherapist =
              completedBy.contains(therapistName) ||
              completedBy.contains(therapistEmail) ||
              completedBy == therapistSource ||
              lastModifiedBy.contains(therapistName) ||
              lastModifiedBy.contains(therapistEmail) ||
              lastModifiedBy == therapistSource ||
              source.contains(therapistName) ||
              source.contains(therapistEmail) ||
              source.contains(therapistSource);

          return statusMatch && dateMatch && completedByCurrentTherapist;
        }

        // Special handling for "My Cancelled" tab
        if (_selectedStatus == 'cancelled') {
          // Show both current appointments and historical records
          final therapistInfo = _getCurrentTherapistInfoSync();
          final therapistName = therapistInfo['name']!;
          final therapistEmail = therapistInfo['email']!;
          final therapistSource = '$therapistName($therapistEmail)';

          // Check if this appointment was cancelled by the current therapist
          final cancelledBy = appointment['cancelledBy'] ?? '';
          final lastModifiedBy = appointment['lastModifiedBy'] ?? '';
          final source = appointment['source'] ?? '';

          bool cancelledByCurrentTherapist =
              cancelledBy.contains(therapistName) ||
              cancelledBy.contains(therapistEmail) ||
              cancelledBy == therapistSource ||
              lastModifiedBy.contains(therapistName) ||
              lastModifiedBy.contains(therapistEmail) ||
              lastModifiedBy == therapistSource ||
              source.contains(therapistName) ||
              source.contains(therapistEmail) ||
              source.contains(therapistSource);

          return statusMatch && dateMatch && cancelledByCurrentTherapist;
        }

        return statusMatch && dateMatch;
      }).toList();
    });
  }

  void _onDaySelected(DateTime selectedDay, DateTime focusedDay) {
    if (!isSameDay(_selectedDay, selectedDay)) {
      setState(() {
        _selectedDay = selectedDay;
        _focusedDay = focusedDay;
        _selectedDate = DateFormat('yyyy-MM-dd').format(selectedDay);
      });
      _filterAppointments();
    }
  }

  Future<void> _updateAppointmentStatus(
    String appointmentId,
    String newStatus,
  ) async {
    try {
      final appointment = _appointments.firstWhere(
        (apt) => apt['id'] == appointmentId,
      );
      final wasScheduled = appointment['status'] == 'scheduled';

      // Get current therapist information
      final therapistInfo = await _getCurrentTherapistInfo();
      final therapistName = therapistInfo['name']!;
      final therapistEmail = therapistInfo['email']!;

      // Construct therapistSource string
      final therapistSource = '$therapistName ($therapistEmail)';
      // Update Firebase based on appointment source
      if (appointment['source'] == 'user_appointments') {
        final userAppointmentRef = _database.child(
          'user_appointments/${appointment['userId']}/${appointment['userAppointmentId']}',
        );
        await userAppointmentRef.update({
          'status': newStatus,
          'lastModifiedBy': therapistSource,
          'lastModifiedAt': DateTime.now().toIso8601String(),
          '${newStatus}By': therapistSource,
          '${newStatus}At': DateTime.now().toIso8601String(),
        });
      } else {
        final appointmentRef = _database.child('appointments/$appointmentId');
        await appointmentRef.update({
          'status': newStatus,
          'lastModifiedBy': therapistSource,
          'lastModifiedAt': DateTime.now().toIso8601String(),
          '${newStatus}By': therapistSource,
          '${newStatus}At': DateTime.now().toIso8601String(),
        });
      }

      // Handle capacity management
      if (wasScheduled && newStatus != 'scheduled') {
        await _decrementCapacity(appointment['date'], appointment['time']);
      }

      // Record in inventory for completed appointments
      if (newStatus == 'completed') {
        await _recordCompletedServiceInInventory(appointment);
        await _recordCompletedServiceInHistory(appointment);
      } else if (newStatus == 'cancelled') {
        await _recordFailedServiceInInventory(appointment);
      }

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Appointment $newStatus successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating appointment: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Helper methods for inventory and capacity management
  Future<void> _decrementCapacity(String date, String time) async {
    try {
      // Convert 12h time to 24h format
      final time24 = _convertTo24Hour(time);

      // Decrement daily count
      final dailyRef = _database.child('dailyCounts/$date');
      await dailyRef.runTransaction((current) {
        final currentValue = (current as num?) ?? 0;
        return Transaction.success(math.max(currentValue - 1, 0));
      });

      // Decrement hourly count
      final hourlyRef = _database.child('hourlyCounts/$date/$time24');
      await hourlyRef.runTransaction((current) {
        final currentValue = (current as num?) ?? 0;
        return Transaction.success(math.max(currentValue - 1, 0));
      });
    } catch (e) {
      print('Error decrementing capacity: $e');
    }
  }

  String _convertTo24Hour(String time12) {
    final parts = time12.split(' ');
    final time = parts[0];
    final period = parts[1];
    final timeParts = time.split(':');
    int hour = int.parse(timeParts[0]);
    final minute = timeParts[1];

    if (period == 'PM' && hour != 12) {
      hour += 12;
    } else if (period == 'AM' && hour == 12) {
      hour = 0;
    }

    return '${hour.toString().padLeft(2, '0')}:$minute';
  }

  Future<void> _recordCompletedServiceInInventory(
    Map<String, dynamic> appointment,
  ) async {
    try {
      // Get current therapist information
      final therapistInfo = await _getCurrentTherapistInfo();
      final therapistName = therapistInfo['name']!;
      final therapistEmail = therapistInfo['email']!;

      final completedService = {
        'service': appointment['service'],
        'price': appointment['price'],
        'customer': appointment['customer'],
        'date': appointment['date'],
        'time': appointment['time'],
        'completedAt': DateTime.now().toIso8601String(),
        'source': 'Therapist Appointment - $therapistName ($therapistEmail)',
        'therapistEmail': therapistEmail,
      };

      await _database
          .child('inventory/servicesCompleted')
          .push()
          .set(completedService);
    } catch (e) {
      print('Error recording completed service: $e');
    }
  }

  Future<void> _recordCompletedServiceInHistory(
    Map<String, dynamic> appointment,
  ) async {
    try {
      final historyRecord = {
        'date': DateTime.now().toIso8601String().split('T')[0],
        'name': appointment['service'],
        'action': 'Completed',
        'qty': 1,
        'customer': appointment['customer'],
        'source': 'Therapist Appointment',
        'total': appointment['price'],
      };

      await _database.child('serviceHistory').push().set(historyRecord);
    } catch (e) {
      print('Error recording service history: $e');
    }
  }

  Future<void> _recordFailedServiceInInventory(
    Map<String, dynamic> appointment,
  ) async {
    try {
      final therapistInfo = await _getCurrentTherapistInfo();
      final therapistName = therapistInfo['name']!;
      final therapistEmail = therapistInfo['email']!;
      final failedService = {
        'service': appointment['service'],
        'price': appointment['price'],
        'customer': appointment['customer'],
        'date': appointment['date'],
        'time': appointment['time'],
        'failedAt': DateTime.now().toIso8601String(),
        'source': 'Therapist Appointment - $therapistName ($therapistEmail)',
        'therapistEmail': therapistEmail,
      };

      await _database
          .child('inventory/appointmentsFailed')
          .push()
          .set(failedService);
    } catch (e) {
      print('Error recording failed service: $e');
    }
  }

  // Notification System Methods
  void _initializeNotificationSystem() {
    // Start monitoring for new appointments
    _startNotificationMonitoring();
  }

  void _startNotificationMonitoring() {
    // Check for new appointments every 10 seconds
    Future.delayed(const Duration(seconds: 10), () {
      if (mounted) {
        _checkForNewAppointments();
        _startNotificationMonitoring(); // Continue monitoring
      }
    });
  }

  void _checkForNewAppointments() {
    final currentTime = DateTime.now();
    final recentThreshold = currentTime.subtract(const Duration(minutes: 2));

    // Check for new appointments created in the last 2 minutes
    final newAppointments = _appointments.where((appointment) {
      final appointmentId = appointment['id'] ?? '';
      final createdAt =
          appointment['createdAt'] ?? appointment['created_at'] ?? '';

      if (createdAt.isEmpty) return false;

      final createdDateTime = DateTime.tryParse(createdAt);
      if (createdDateTime == null) return false;

      return createdDateTime.isAfter(recentThreshold) &&
          !_processedAppointmentIds.contains(appointmentId);
    }).toList();

    if (newAppointments.isNotEmpty) {
      for (final appointment in newAppointments) {
        final appointmentId = appointment['id'] ?? '';
        _processedAppointmentIds.add(appointmentId);

        _showNotification(
          '📅 New Appointment: ${appointment['customer'] ?? 'Unknown Customer'}',
          'success',
          'Date: ${appointment['date']} at ${appointment['time']}\nService: ${appointment['service']}',
        );
      }
    }
  }

  Future<void> _playNotificationSound() async {
    // Create a simple notification sound using system feedback
    // In a real app, you would use a proper audio library
    print('🔔 Notification sound: Beep! Beep!');

    // Use HapticFeedback for vibration (if available)
    try {
      // This would require adding haptic_feedback package
      // HapticFeedback.mediumImpact();
    } catch (e) {
      print('Haptic feedback not available: $e');
    }
  }

  void _showNotification(String message, String type, String details) {
    setState(() {
      _notificationCount++;
      _notifications.add({
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'message': message,
        'type': type,
        'details': details,
        'timestamp': DateTime.now(),
      });
    });

    // Play notification sound
    _playNotificationSound();

    // Auto-remove notification after 10 seconds
    Future.delayed(const Duration(seconds: 10), () {
      if (mounted) {
        setState(() {
          _notificationCount = math.max(0, _notificationCount - 1);
          if (_notifications.isNotEmpty) {
            _notifications.removeAt(0);
          }
        });
      }
    });
  }

  void _removeNotification(String notificationId) {
    setState(() {
      _notificationCount = math.max(0, _notificationCount - 1);
      _notifications.removeWhere(
        (notification) => notification['id'] == notificationId,
      );
    });
  }

  Widget _buildNotificationBadge() {
    if (_notificationCount == 0) return const SizedBox.shrink();

    return Positioned(
      top: 8,
      right: 8,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          _notificationCount.toString(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationPanel() {
    if (_notifications.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.notifications, color: Colors.teal),
                const SizedBox(width: 8),
                Text(
                  'Notifications ($_notificationCount)',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          ..._notifications.map(
            (notification) => _buildNotificationItem(notification),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationItem(Map<String, dynamic> notification) {
    final type = notification['type'] ?? 'info';
    Color backgroundColor;
    IconData icon;

    switch (type) {
      case 'success':
        backgroundColor = Colors.green;
        icon = Icons.check_circle;
        break;
      case 'error':
        backgroundColor = Colors.red;
        icon = Icons.error;
        break;
      case 'warning':
        backgroundColor = Colors.orange;
        icon = Icons.warning;
        break;
      default:
        backgroundColor = Colors.blue;
        icon = Icons.info;
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: backgroundColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: backgroundColor, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notification['message'],
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (notification['details'] != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    notification['details'],
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  TimeUtils.formatTimeString24Hour(
                    notification['timestamp'].toString(),
                  ),
                  style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _removeNotification(notification['id']),
            icon: const Icon(Icons.close, size: 16),
            color: Colors.grey[600],
          ),
        ],
      ),
    );
  }

  Widget _buildAppointmentCard(Map<String, dynamic> appointment) {
    final status = appointment['status'] as String? ?? 'unknown';
    final customer = appointment['customer'] as String? ?? 'Unknown';
    final service = appointment['service'] as String? ?? 'Unknown';
    final price = appointment['price'] as num? ?? 0;
    final date = appointment['date'] as String? ?? '';
    final time = appointment['time'] as String? ?? '';
    final source = appointment['source'] as String? ?? '';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    customer,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _getStatusColor(status),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    status.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              service,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            Text(
              '₱${NumberFormat('#,##0').format(price)}',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.teal[700],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$date at $time',
              style: const TextStyle(fontSize: 14, color: Colors.grey),
            ),
            if (source == 'user_appointments')
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue[100],
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'USER BOOKING',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                ),
              ),
            if (source == 'historical_completed')
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green[100],
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'HISTORICAL RECORD',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ),
            if (source == 'historical_failed')
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red[100],
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'HISTORICAL RECORD',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              ),
            if (status == 'scheduled') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _updateAppointmentStatus(
                        appointment['id'],
                        'completed',
                      ),
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Complete'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _updateAppointmentStatus(
                        appointment['id'],
                        'cancelled',
                      ),
                      icon: const Icon(Icons.cancel, size: 16),
                      label: const Text('Cancel'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (status == 'completed') ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green[200]!),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      color: Colors.green[600],
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Completed by you',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.green[700],
                              fontSize: 14,
                            ),
                          ),
                          if (appointment['completedBy'] != null)
                            Text(
                              '${appointment['completedBy']}',
                              style: TextStyle(
                                color: Colors.green[600],
                                fontSize: 12,
                              ),
                            ),
                          if (appointment['completedAt'] != null)
                            Text(
                              'Completed: ${_formatDateTime(appointment['completedAt'])}',
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (status == 'cancelled') ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.cancel, color: Colors.red[600], size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cancelled by you',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.red[700],
                              fontSize: 14,
                            ),
                          ),
                          if (appointment['cancelledBy'] != null)
                            Text(
                              '${appointment['cancelledBy']}',
                              style: TextStyle(
                                color: Colors.red[600],
                                fontSize: 12,
                              ),
                            ),
                          if (appointment['cancelledAt'] != null)
                            Text(
                              'Cancelled: ${_formatDateTime(appointment['cancelledAt'])}',
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      case 'scheduled':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  // Format date time for display
  String _formatDateTime(String dateTimeString) {
    try {
      final dateTime = DateTime.parse(dateTimeString);
      return DateFormat('MMM dd, yyyy - HH:mm').format(dateTime);
    } catch (e) {
      return dateTimeString;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      pageName: 'Appointments',
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Appointments"),
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
          actions: [
            Stack(
              children: [
                IconButton(
                  onPressed: () {
                    setState(() {
                      _notificationCount = 0;
                      _notifications.clear();
                    });
                  },
                  icon: const Icon(Icons.notifications),
                ),
                _buildNotificationBadge(),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            // Notification panel
            _buildNotificationPanel(),
            // Calendar toggle and status filter tabs
            Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            setState(() {
                              _showCalendar = !_showCalendar;
                            });
                          },
                          icon: Icon(
                            _showCalendar
                                ? Icons.calendar_view_day
                                : Icons.calendar_today,
                          ),
                          label: Text(
                            _showCalendar ? 'Hide Calendar' : 'Show Calendar',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                      if (_selectedDate.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _selectedDate = '';
                              _selectedDay = null;
                            });
                            _filterAppointments();
                          },
                          child: const Text('Clear Date'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.grey,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_showCalendar) ...[
                    const SizedBox(height: 16),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey[300]!),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: TableCalendar<String>(
                        firstDay: DateTime.now().subtract(
                          const Duration(days: 365),
                        ),
                        lastDay: DateTime.now().add(const Duration(days: 365)),
                        focusedDay: _focusedDay,
                        selectedDayPredicate: (day) =>
                            isSameDay(_selectedDay, day),
                        onDaySelected: _onDaySelected,
                        calendarFormat: CalendarFormat.month,
                        startingDayOfWeek: StartingDayOfWeek.monday,
                        headerStyle: const HeaderStyle(
                          formatButtonVisible: false,
                          titleCentered: true,
                        ),
                        calendarStyle: CalendarStyle(
                          outsideDaysVisible: false,
                          selectedDecoration: BoxDecoration(
                            color: Colors.teal,
                            shape: BoxShape.circle,
                          ),
                          todayDecoration: BoxDecoration(
                            color: Colors.teal.withOpacity(0.3),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Status filter tabs
            Container(
              height: 50,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _buildStatusTab('scheduled', 'Scheduled'),
                  _buildStatusTab('completed', 'My Completed'),
                  _buildStatusTab('cancelled', 'My Cancelled'),
                ],
              ),
            ),
            // Date picker
            Container(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Select Date (YYYY-MM-DD)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.calendar_today),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _selectedDate = value;
                        });
                        _filterAppointments();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _selectedDate = '';
                      });
                      _filterAppointments();
                    },
                    icon: const Icon(Icons.clear),
                    tooltip: 'Clear date filter',
                  ),
                ],
              ),
            ),
            // Appointments list
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _filteredAppointments.isEmpty
                  ? const Center(
                      child: Text(
                        'No appointments found',
                        style: TextStyle(fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _filteredAppointments.length,
                      itemBuilder: (context, index) {
                        return _buildAppointmentCard(
                          _filteredAppointments[index],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTab(String status, String label) {
    final isSelected = _selectedStatus == status;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedStatus = status;
        });
        _filterAppointments();
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.teal : Colors.grey[200],
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.black87,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
