import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import 'dart:async';

class MyProductsPage extends StatefulWidget {
  const MyProductsPage({Key? key}) : super(key: key);

  @override
  State<MyProductsPage> createState() => _MyProductsPageState();
}

class _MyProductsPageState extends State<MyProductsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  bool _isLoading = true;
  List<Map<String, dynamic>> _reservations = [];
  String _selectedFilter =
      'all'; // all, active, completed, cancelled, waiting_for_approval
  Map<String, dynamic>? _userProfile;
  Map<String, int> _reservationRatings =
      {}; // Store ratings for each reservation

  StreamSubscription<DatabaseEvent>? _reservationsListener;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    _loadReservations();
    _listenForApprovalUpdates();
  }

  @override
  void dispose() {
    _reservationsListener?.cancel();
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
        if (mounted) {
          setState(() {
            _userProfile = Map<String, dynamic>.from(snapshot.value as Map);
          });
        }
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
        if (mounted) {
          setState(() {
            _userProfile = Map<String, dynamic>.from(snapshot.value as Map);
          });
        }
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
        if (mounted) {
          setState(() {
            _userProfile = basicProfile;
          });
        }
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

  Future<void> _refreshProfileAndReservations() async {
    await _loadUserProfile();
    await _loadReservations();
    if (mounted) {
      setState(() {}); // Force UI update
    }
  }

  Future<void> _loadReservations() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      if (mounted) {
        setState(() {
          _isLoading = true;
        });
      }

      final snapshot = await _database
          .child('user_reservations')
          .child(user.uid)
          .get();

      if (snapshot.exists) {
        final data = snapshot.value as Map<dynamic, dynamic>;
        final reservations = <Map<String, dynamic>>[];

        data.forEach((key, value) {
          if (value is Map<dynamic, dynamic>) {
            reservations.add({
              'id': key,
              ...value.map((k, v) => MapEntry(k.toString(), v)),
            });

            // Load existing rating if available
            if (value['rating'] != null) {
              _reservationRatings[key] = value['rating'] as int;
            }
          }
        });

        // Sort by reservation date (newest first)
        reservations.sort((a, b) {
          final dateA =
              DateTime.tryParse(a['reservedAt'] ?? '') ?? DateTime(2000);
          final dateB =
              DateTime.tryParse(b['reservedAt'] ?? '') ?? DateTime(2000);
          return dateB.compareTo(dateA);
        });

        if (mounted) {
          setState(() {
            _reservations = reservations;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _reservations = [];
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      print('Error loading reservations: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading reservations: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _listenForApprovalUpdates() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      _reservationsListener = _database
          .child('user_reservations')
          .child(user.uid)
          .onValue
          .listen((event) {
            if (event.snapshot.exists) {
              final data = event.snapshot.value as Map<dynamic, dynamic>;
              data.forEach((key, value) {
                if (value is Map<dynamic, dynamic>) {
                  final reservation = Map<String, dynamic>.from(value);
                  final status = reservation['status'] ?? 'reserved';
                  final approvalType = reservation['approvalType'];
                  final notificationShown =
                      reservation['notificationShown'] ?? false;

                  // Check for approved cancellations
                  if (status == 'cancelled' &&
                      approvalType == 'cancel' &&
                      !notificationShown) {
                    _showApprovalNotification(
                      'Your cancellation request has been approved!',
                    );
                    _markNotificationShown(user.uid, key);
                  }

                  // Check for approved reschedules
                  if (status == 'rescheduled' &&
                      approvalType == 'reschedule' &&
                      !notificationShown) {
                    _showApprovalNotification(
                      'Your reschedule request has been approved!',
                    );
                    _markNotificationShown(user.uid, key);
                  }

                  // Check for rejected requests
                  if (reservation['approvalRejected'] == true &&
                      !notificationShown) {
                    _showRejectionNotification(
                      'Your request was rejected by admin. Please try again.',
                    );
                    _markNotificationShown(user.uid, key);
                  }

                  // Check for completed reservations
                  if (status == 'completed' && !notificationShown) {
                    _showApprovalNotification(
                      'Your product reservation has been completed! You can now rate the product.',
                    );
                    _markNotificationShown(user.uid, key);
                  }
                }
              });
            }
            // Reload reservations to update the UI
            _loadReservations();
          });
    } catch (e) {
      print('Error listening for approval updates: $e');
    }
  }

  void _showApprovalNotification(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  void _showRejectionNotification(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _markNotificationShown(
    String userId,
    String reservationId,
  ) async {
    try {
      await _database
          .child('user_reservations')
          .child(userId)
          .child(reservationId)
          .update({'notificationShown': true});
    } catch (e) {
      print('Error marking notification as shown: $e');
    }
  }

  List<Map<String, dynamic>> get _filteredReservations {
    if (_selectedFilter == 'all') return _reservations;

    return _reservations.where((reservation) {
      final status = reservation['status'] ?? 'reserved';
      switch (_selectedFilter) {
        case 'active':
          return status == 'reserved' || status == 'active';
        case 'completed':
          return status == 'completed';
        case 'cancelled':
          return status == 'cancelled';
        case 'waiting_for_approval':
          return status == 'waiting_for_approval';
        default:
          return true;
      }
    }).toList();
  }

  Future<void> _updateReservationStatus(
    String reservationId,
    String status,
  ) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      await _database
          .child('user_reservations')
          .child(user.uid)
          .child(reservationId)
          .update({
            'status': status,
            'updatedAt': DateTime.now().toIso8601String(),
          });

      await _loadReservations();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reservation $status successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      print('Error updating reservation: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error updating reservation: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _sendCancelRequest(String reservationId) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Update reservation status to waiting for approval
      await _database
          .child('user_reservations')
          .child(user.uid)
          .child(reservationId)
          .update({
            'status': 'waiting_for_approval',
            'approvalType': 'cancel',
            'requestedAt': DateTime.now().toIso8601String(),
            'approvalRejected': false,
            'rejectionReason': null,
          });

      // Create admin notification
      final customerName =
          _userProfile?['name'] ?? user.displayName ?? 'Unknown Customer';
      await _database.child('admin_notifications').push().set({
        'type': 'cancel_request',
        'userId': user.uid,
        'reservationId': reservationId,
        'customerName': customerName,
        'status': 'pending',
        'createdAt': DateTime.now().toIso8601String(),
        'message':
            'Customer $customerName requested to cancel a product reservation',
      });

      await _loadReservations();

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

  Future<void> _sendRescheduleRequest(
    String reservationId,
    DateTime newDate,
  ) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Update reservation status to waiting for approval
      await _database
          .child('user_reservations')
          .child(user.uid)
          .child(reservationId)
          .update({
            'status': 'waiting_for_approval',
            'approvalType': 'reschedule',
            'requestedAt': DateTime.now().toIso8601String(),
            'requestedNewDate': DateFormat('yyyy-MM-dd').format(newDate),
            'approvalRejected': false,
            'rejectionReason': null,
          });

      // Create admin notification
      final customerName =
          _userProfile?['name'] ?? user.displayName ?? 'Unknown Customer';
      await _database.child('admin_notifications').push().set({
        'type': 'reschedule_request',
        'userId': user.uid,
        'reservationId': reservationId,
        'customerName': customerName,
        'status': 'pending',
        'createdAt': DateTime.now().toIso8601String(),
        'message':
            'Customer $customerName requested to reschedule a product reservation',
        'requestedNewDate': DateFormat('yyyy-MM-dd').format(newDate),
      });

      await _loadReservations();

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

  Future<void> _showRescheduleDialog(Map<String, dynamic> reservation) async {
    final DateTime? newDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(Duration(days: 365)),
    );

    if (newDate != null) {
      await _sendRescheduleRequest(reservation['id'], newDate);
    }
  }

  Future<void> _saveRating(String reservationId, int rating) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Get reservation details for rating data
      final reservation = _reservations.firstWhere(
        (res) => res['id'] == reservationId,
        orElse: () => <String, dynamic>{},
      );

      // Save rating to user's reservation
      await _database
          .child('user_reservations')
          .child(user.uid)
          .child(reservationId)
          .update({
            'rating': rating,
            'ratedAt': DateTime.now().toIso8601String(),
            'ratedBy': user.uid,
          });

      if (mounted) {
        setState(() {
          _reservationRatings[reservationId] = rating;
        });
      }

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

  Widget _buildStarRating(String reservationId, int currentRating) {
    return Column(
      children: [
        SizedBox(height: 12),
        Text(
          'Rate this product:',
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: Colors.grey[700],
            fontFamily: 'Poppins',
          ),
        ),
        SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (index) {
            return GestureDetector(
              onTap: () {
                if (mounted) {
                  setState(() {
                    _reservationRatings[reservationId] = index + 1;
                  });
                }
              },
              child: Icon(
                index < currentRating ? Icons.star : Icons.star_border,
                color: Colors.amber,
                size: 32,
              ),
            );
          }),
        ),
        SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: currentRating > 0
              ? () => _saveRating(reservationId, currentRating)
              : null,
          icon: Icon(Icons.check, size: 18),
          label: Text('Confirm Rating'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.pink[700],
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[700],
        title: Text(
          'Sessions',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontFamily: 'Poppins',
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: Colors.white),
            onPressed: _refreshProfileAndReservations,
            tooltip: 'Refresh Profile & Reservations',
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
                        _buildFilterChip('active', 'Active'),
                        SizedBox(width: 8),
                        _buildFilterChip('completed', 'Completed'),
                        SizedBox(width: 8),
                        _buildFilterChip('cancelled', 'Cancelled'),
                        SizedBox(width: 8),
                        _buildFilterChip('waiting_for_approval', 'Pending'),
                      ],
                    ),
                  ),
                ),
                // Reservations list
                Expanded(
                  child: _filteredReservations.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.shopping_cart_outlined,
                                size: 64,
                                color: Colors.grey[400],
                              ),
                              SizedBox(height: 16),
                              Text(
                                'No ${_selectedFilter.toLowerCase()} reservations found.',
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Colors.grey[600],
                                  fontFamily: 'Poppins',
                                ),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Reserve your first product!',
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
                          itemCount: _filteredReservations.length,
                          itemBuilder: (context, index) {
                            final reservation = _filteredReservations[index];
                            return _buildReservationCard(reservation);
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
        if (mounted) {
          setState(() {
            _selectedFilter = value;
          });
        }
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

  Widget _buildReservationCard(Map<String, dynamic> reservation) {
    final status = reservation['status'] ?? 'reserved';
    final productName = reservation['productName'] ?? 'Unknown Product';
    final quantity = reservation['quantity'] ?? 1;
    final totalPrice = reservation['totalPrice'] ?? 0.0;
    final reservationDate = reservation['reservationDate'] ?? '';
    final reservedAt = reservation['reservedAt'] ?? '';

    // Get customer information - robust name resolution
    String customer = 'Unknown Customer';

    // First try reservation fields
    if (reservation['customerName'] != null &&
        reservation['customerName'].toString().isNotEmpty) {
      customer = reservation['customerName'].toString();
    } else if (reservation['customer'] != null &&
        reservation['customer'].toString().isNotEmpty) {
      customer = reservation['customer'].toString();
    } else if (reservation['name'] != null &&
        reservation['name'].toString().isNotEmpty) {
      customer = reservation['name'].toString();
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

    print('Reservation customer name resolution:');
    print('  reservation[customerName]: ${reservation['customerName']}');
    print('  reservation[customer]: ${reservation['customer']}');
    print('  reservation[name]: ${reservation['name']}');
    print('  _userProfile[name]: ${_userProfile?['name']}');
    print('  Firebase Auth displayName: ${_auth.currentUser?.displayName}');
    print('  Final customer name: $customer');

    Color statusColor;
    IconData statusIcon;
    switch (status) {
      case 'reserved':
      case 'active':
        statusColor = Colors.blue;
        statusIcon = Icons.shopping_cart;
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
                  '₱${NumberFormat('#,##0.00').format(totalPrice)}',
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
            // Customer information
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

            // Product details
            _buildDetailRow(Icons.inventory_2, 'Product', productName),
            _buildDetailRow(Icons.numbers, 'Quantity', quantity.toString()),
            _buildDetailRow(
              Icons.calendar_today,
              'Reservation Date',
              reservationDate,
            ),
            if (reservedAt.isNotEmpty)
              _buildDetailRow(
                Icons.access_time,
                'Reserved At',
                DateFormat(
                  'MMM dd, yyyy HH:mm',
                ).format(DateTime.parse(reservedAt)),
              ),

            // Rating system for completed reservations
            if (status == 'completed') ...[
              SizedBox(height: 16),
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green[200]!),
                ),
                child: _buildStarRating(
                  reservation['id'],
                  _reservationRatings[reservation['id']] ?? 0,
                ),
              ),
            ],

            SizedBox(height: 16),
            // Action buttons
            if (status == 'reserved' ||
                status == 'active' ||
                status == 'rescheduled')
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showRescheduleDialog(reservation),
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
                      onPressed: () => _sendCancelRequest(reservation['id']),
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
              ),
            // Show waiting for approval message
            if (status == 'waiting_for_approval')
              Container(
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
                        'Waiting for admin approval',
                        style: TextStyle(
                          color: Colors.orange[800],
                          fontWeight: FontWeight.w500,
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            // Show rejection message with retry options
            if (status == 'reserved' && reservation['approvalRejected'] == true)
              Column(
                children: [
                  Container(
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
                              color: Colors.red[800],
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
                          onPressed: () => _showRescheduleDialog(reservation),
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
                          onPressed: () =>
                              _sendCancelRequest(reservation['id']),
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
}
