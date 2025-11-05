import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import '../services/auth_guard.dart';

class TherapistStatsPage extends StatefulWidget {
  const TherapistStatsPage({super.key});

  @override
  State<TherapistStatsPage> createState() => _TherapistStatsPageState();
}

class _TherapistStatsPageState extends State<TherapistStatsPage> {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  bool _isLoading = true;
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _recentAppointments = [];
  List<Map<String, dynamic>> _monthlyStats = [];

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // Load appointments data
      final appointmentsSnapshot = await _database.child('appointments').get();
      final userAppointmentsSnapshot = await _database
          .child('user_appointments')
          .get();

      List<Map<String, dynamic>> allAppointments = [];

      // Process admin appointments
      if (appointmentsSnapshot.exists) {
        final appointments =
            appointmentsSnapshot.value as Map<dynamic, dynamic>;
        appointments.forEach((key, value) {
          if (value is Map<dynamic, dynamic>) {
            allAppointments.add({
              'id': key,
              ...Map<String, dynamic>.from(value),
              'source': 'admin',
            });
          }
        });
      }

      // Process user appointments
      if (userAppointmentsSnapshot.exists) {
        final userAppointments =
            userAppointmentsSnapshot.value as Map<dynamic, dynamic>;
        userAppointments.forEach((userId, userData) {
          if (userData is Map<dynamic, dynamic>) {
            userData.forEach((appointmentId, appointment) {
              if (appointment is Map<dynamic, dynamic>) {
                allAppointments.add({
                  'id': '${userId}_$appointmentId',
                  ...Map<String, dynamic>.from(appointment),
                  'source': 'user',
                  'userId': userId,
                });
              }
            });
          }
        });
      }

      // Calculate statistics
      final now = DateTime.now();
      final today = DateFormat('yyyy-MM-dd').format(now);
      final thisMonth = DateFormat('yyyy-MM').format(now);

      final todayAppointments = allAppointments
          .where((apt) => apt['date'] == today)
          .toList();
      final thisMonthAppointments = allAppointments
          .where(
            (apt) =>
                apt['date'] != null &&
                apt['date'].toString().startsWith(thisMonth),
          )
          .toList();

      final completedToday = todayAppointments
          .where((apt) => apt['status'] == 'completed')
          .length;
      final completedThisMonth = thisMonthAppointments
          .where((apt) => apt['status'] == 'completed')
          .length;
      final totalCompleted = allAppointments
          .where((apt) => apt['status'] == 'completed')
          .length;

      final revenueToday = todayAppointments
          .where((apt) => apt['status'] == 'completed')
          .fold(
            0.0,
            (sum, apt) =>
                sum + (double.tryParse(apt['price']?.toString() ?? '0') ?? 0),
          );

      final revenueThisMonth = thisMonthAppointments
          .where((apt) => apt['status'] == 'completed')
          .fold(
            0.0,
            (sum, apt) =>
                sum + (double.tryParse(apt['price']?.toString() ?? '0') ?? 0),
          );

      final totalRevenue = allAppointments
          .where((apt) => apt['status'] == 'completed')
          .fold(
            0.0,
            (sum, apt) =>
                sum + (double.tryParse(apt['price']?.toString() ?? '0') ?? 0),
          );

      // Get recent appointments (last 10)
      final recentAppointments =
          allAppointments.where((apt) => apt['status'] == 'completed').toList()
            ..sort((a, b) {
              final dateA = a['date'] ?? '';
              final dateB = b['date'] ?? '';
              return dateB.compareTo(dateA);
            });

      // Calculate monthly stats for the last 6 months
      final monthlyStats = <Map<String, dynamic>>[];
      for (int i = 5; i >= 0; i--) {
        final month = DateTime(now.year, now.month - i, 1);
        final monthStr = DateFormat('yyyy-MM').format(month);
        final monthName = DateFormat('MMM yyyy').format(month);

        final monthAppointments = allAppointments
            .where(
              (apt) =>
                  apt['date'] != null &&
                  apt['date'].toString().startsWith(monthStr),
            )
            .toList();

        final monthCompleted = monthAppointments
            .where((apt) => apt['status'] == 'completed')
            .length;
        final monthRevenue = monthAppointments
            .where((apt) => apt['status'] == 'completed')
            .fold(
              0.0,
              (sum, apt) =>
                  sum + (double.tryParse(apt['price']?.toString() ?? '0') ?? 0),
            );

        monthlyStats.add({
          'month': monthName,
          'completed': monthCompleted,
          'revenue': monthRevenue,
        });
      }

      setState(() {
        _stats = {
          'today': {
            'appointments': todayAppointments.length,
            'completed': completedToday,
            'revenue': revenueToday,
          },
          'thisMonth': {
            'appointments': thisMonthAppointments.length,
            'completed': completedThisMonth,
            'revenue': revenueThisMonth,
          },
          'total': {
            'appointments': allAppointments.length,
            'completed': totalCompleted,
            'revenue': totalRevenue,
          },
        };
        _recentAppointments = recentAppointments.take(10).toList();
        _monthlyStats = monthlyStats;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading statistics: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      pageName: 'Statistics',
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Statistics"),
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
          actions: [
            IconButton(onPressed: _loadStats, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadStats,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Today's Stats
                      _buildStatsCard(
                        'Today',
                        _stats['today']?['appointments'] ?? 0,
                        _stats['today']?['completed'] ?? 0,
                        _stats['today']?['revenue'] ?? 0.0,
                        Colors.blue,
                      ),

                      const SizedBox(height: 16),

                      // This Month's Stats
                      _buildStatsCard(
                        'This Month',
                        _stats['thisMonth']?['appointments'] ?? 0,
                        _stats['thisMonth']?['completed'] ?? 0,
                        _stats['thisMonth']?['revenue'] ?? 0.0,
                        Colors.green,
                      ),

                      const SizedBox(height: 16),

                      // Total Stats
                      _buildStatsCard(
                        'Total',
                        _stats['total']?['appointments'] ?? 0,
                        _stats['total']?['completed'] ?? 0,
                        _stats['total']?['revenue'] ?? 0.0,
                        Colors.purple,
                      ),

                      const SizedBox(height: 24),

                      // Monthly Performance Chart
                      _buildMonthlyChart(),

                      const SizedBox(height: 24),

                      // Recent Appointments
                      _buildRecentAppointments(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildStatsCard(
    String title,
    int appointments,
    int completed,
    double revenue,
    Color color,
  ) {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    'Appointments',
                    appointments.toString(),
                    Icons.calendar_today,
                    Colors.blue,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    'Completed',
                    completed.toString(),
                    Icons.check_circle,
                    Colors.green,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    'Revenue',
                    '₱${NumberFormat('#,##0.00').format(revenue)}',
                    Icons.attach_money,
                    Colors.orange,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
      ],
    );
  }

  Widget _buildMonthlyChart() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Monthly Performance',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.teal,
              ),
            ),
            const SizedBox(height: 16),
            ..._monthlyStats.map((month) => _buildMonthlyStatItem(month)),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthlyStatItem(Map<String, dynamic> month) {
    final completed = month['completed'] ?? 0;
    final revenue = month['revenue'] ?? 0.0;
    final maxCompleted = _monthlyStats.fold(
      0,
      (max, m) => (m['completed'] ?? 0) > max ? (m['completed'] ?? 0) : max,
    );
    final progress = maxCompleted > 0 ? completed / maxCompleted : 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                month['month'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              Text(
                '${completed} completed • ₱${NumberFormat('#,##0.00').format(revenue)}',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: progress,
            backgroundColor: Colors.grey[300],
            valueColor: AlwaysStoppedAnimation<Color>(Colors.teal),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentAppointments() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Recent Completed Appointments',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.teal,
              ),
            ),
            const SizedBox(height: 16),
            if (_recentAppointments.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No completed appointments yet',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              ..._recentAppointments.map(
                (appointment) => _buildAppointmentItem(appointment),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppointmentItem(Map<String, dynamic> appointment) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: Colors.green, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appointment['customer'] ?? 'Unknown Customer',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  appointment['service'] ?? 'Unknown Service',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                Text(
                  '${appointment['date'] ?? ''} at ${appointment['time'] ?? ''}',
                  style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
          Text(
            '₱${NumberFormat('#,##0.00').format(double.tryParse(appointment['price']?.toString() ?? '0') ?? 0)}',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.green,
            ),
          ),
        ],
      ),
    );
  }
}
