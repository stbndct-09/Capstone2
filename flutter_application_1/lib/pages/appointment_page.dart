import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';

// Helper to convert 24-hour time to 12-hour format
String _formatTo12Hour(String time24) {
  final parts = time24.split(':');
  int hour = int.parse(parts[0]);
  String period = hour >= 12 ? 'PM' : 'AM';
  int hour12 = hour % 12 == 0 ? 12 : hour % 12;
  return '$hour12:${parts[1]} $period';
}

class AppointmentPage extends StatefulWidget {
  const AppointmentPage({Key? key}) : super(key: key);

  @override
  State<AppointmentPage> createState() => _AppointmentPageState();
}

class _AppointmentPageState extends State<AppointmentPage> {
  String _selectedCategory = 'All';
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // Service selection
  List<Map<String, dynamic>> _services = [];
  Map<String, dynamic>? _selectedService;

  // Pre-selected services from my_services_page
  List<Map<String, dynamic>> _preSelectedServices = [];
  bool _hasPreSelectedServices = false;

  // Date and time selection
  DateTime? _selectedDate;
  String? _selectedTimeSlot;
  List<String> _availableTimeSlots = [];
  Map<String, dynamic> _dailyLimits = {};
  Map<String, dynamic> _hourlyLimits = {};
  List<Map<String, dynamic>> _existingAppointments = [];

  // Form fields removed - no customer information needed

  // UI state
  bool _isLoading = true;
  bool _isSubmitting = false;
  PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    _loadCapacityData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _handlePreSelectedServices();
    _loadServices();
  }

  void _handlePreSelectedServices() {
    final arguments = ModalRoute.of(context)?.settings.arguments;
    if (arguments != null && arguments is Map<String, dynamic>) {
      if (arguments.containsKey('selectedServices') &&
          arguments.containsKey('totalPrice')) {
        _preSelectedServices = List<Map<String, dynamic>>.from(
          arguments['selectedServices'],
        );
        _hasPreSelectedServices = true;
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadServices() async {
    try {
      setState(() {
        _isLoading = true;
      });

      final snapshot = await _database.child('services').get();
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        final services = data.entries
            .where((entry) => !(entry.value['archived'] ?? false))
            .map(
              (entry) => {
                'id': entry.key,
                ...Map<String, dynamic>.from(entry.value),
              },
            )
            .toList();

        setState(() {
          _services = services;
          if (_hasPreSelectedServices && _preSelectedServices.isNotEmpty) {
            // Limit to only one service for appointment booking
            _services = [
              _preSelectedServices[0],
            ]; // Take only the first service
            _selectedService = _preSelectedServices[0];
          } else if (services.isNotEmpty) {
            _selectedService = services[0];
          }
          _isLoading = false;
        });
      } else {
        setState(() {
          _services = [];
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error loading services: $e');
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading services: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(Duration(days: 365)),
    );

    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _selectedTimeSlot = null;
        _availableTimeSlots = [];
      });
      _generateTimeSlots();
    }
  }

  Future<void> _loadCapacityData() async {
    try {
      // Load daily limits
      final dailyLimitsSnapshot = await _database.child('dailyLimits').get();
      if (dailyLimitsSnapshot.exists) {
        final data = Map<String, dynamic>.from(
          dailyLimitsSnapshot.value as Map,
        );
        setState(() {
          _dailyLimits = data;
        });
      }

      // Load hourly limits
      final hourlyLimitsSnapshot = await _database.child('hourlyLimits').get();
      if (hourlyLimitsSnapshot.exists) {
        final data = Map<String, dynamic>.from(
          hourlyLimitsSnapshot.value as Map,
        );
        setState(() {
          _hourlyLimits = data;
        });
      }

      // Load existing appointments
      await _loadExistingAppointments();
    } catch (e) {
      print('Error loading capacity data: $e');
    }
  }

  Future<void> _loadExistingAppointments() async {
    try {
      final appointmentsSnapshot = await _database.child('appointments').get();
      final userAppointmentsSnapshot = await _database
          .child('user_appointments')
          .get();

      List<Map<String, dynamic>> appointments = [];

      // Load admin appointments
      if (appointmentsSnapshot.exists) {
        final data = Map<String, dynamic>.from(
          appointmentsSnapshot.value as Map,
        );
        data.forEach((key, value) {
          appointments.add({'id': key, ...Map<String, dynamic>.from(value)});
        });
      }

      // Load user appointments
      if (userAppointmentsSnapshot.exists) {
        final data = Map<String, dynamic>.from(
          userAppointmentsSnapshot.value as Map,
        );
        data.forEach((userId, userAppointments) {
          if (userAppointments is Map) {
            userAppointments.forEach((appointmentId, appointment) {
              appointments.add({
                'id': '${userId}_$appointmentId',
                ...Map<String, dynamic>.from(appointment),
              });
            });
          }
        });
      }

      setState(() {
        _existingAppointments = appointments;
      });
    } catch (e) {
      print('Error loading existing appointments: $e');
    }
  }

  void _generateTimeSlots() {
    if (_selectedDate == null) return;

    final List<String> slots = [];
    final selectedDate = _selectedDate!;
    final dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);

    // Generate time slots from 9 AM to 6 PM
    for (int hour = 9; hour <= 18; hour++) {
      final timeSlot = '${hour.toString().padLeft(2, '0')}:00';

      // Check if this time slot is available
      if (_isTimeSlotAvailable(dateStr, timeSlot)) {
        slots.add(timeSlot);
      }
    }

    setState(() {
      _availableTimeSlots = slots;
    });
  }

  bool _isTimeSlotAvailable(String date, String timeSlot) {
    // Get daily limit for this date (default 10 if not set)
    final dailyLimit = _dailyLimits[date] ?? 10;

    // Get hourly limit for this time slot (default 2 if not set)
    final hourlyLimit = _hourlyLimits[date]?[timeSlot] ?? 2;

    // Count existing appointments for this date
    final dateAppointments = _existingAppointments
        .where((apt) => apt['date'] == date && apt['status'] == 'scheduled')
        .toList();

    // Check daily capacity
    if (dateAppointments.length >= dailyLimit) {
      return false;
    }

    // Count appointments for this specific time slot
    final timeAppointments = dateAppointments
        .where((apt) => apt['time'] == timeSlot)
        .toList();

    // Check hourly capacity
    if (timeAppointments.length >= hourlyLimit) {
      return false;
    }

    return true;
  }

  Future<void> _selectTimeSlot(String timeSlot) async {
    setState(() {
      _selectedTimeSlot = timeSlot;
    });
  }

  Future<void> _submitAppointment() async {
    if (_selectedService == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Please select a service')));
      return;
    }

    if (_selectedDate == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Please select a date')));
      return;
    }

    if (_selectedTimeSlot == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Please select a time slot')));
      return;
    }

    // Double-check availability before submission
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate!);
    if (!_isTimeSlotAvailable(dateStr, _selectedTimeSlot!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'This time slot is no longer available. Please select another time.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      // Refresh available time slots
      _generateTimeSlots();
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final user = _auth.currentUser;
      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Please log in to book an appointment')),
        );
        return;
      }

      // Get customer data - try multiple sources
      Map<String, dynamic> customerData = {};

      // Try customer_authentication first
      var customerSnapshot = await _database
          .child('customer_authentication')
          .child(user.uid)
          .get();

      if (customerSnapshot.exists) {
        customerData = Map<String, dynamic>.from(customerSnapshot.value as Map);
        print(
          'Customer data loaded from customer_authentication: ${customerData['name']}',
        );
      } else {
        // Fallback to customer_accounts
        customerSnapshot = await _database
            .child('customer_accounts')
            .child(user.uid)
            .get();

        if (customerSnapshot.exists) {
          customerData = Map<String, dynamic>.from(
            customerSnapshot.value as Map,
          );
          print(
            'Customer data loaded from customer_accounts: ${customerData['name']}',
          );
        } else {
          print('No customer data found, using Firebase Auth info');
          customerData = {
            'name': user.displayName ?? 'User',
            'email': user.email ?? '',
            'contactNumber': '',
            'address': '',
          };
        }
      }

      // Create appointment data
      print('Creating appointment with customer data: $customerData');
      print('Customer name from profile: ${customerData['name']}');

      final appointmentData = {
        // Customer Information (from database)
        'customer': customerData['name'] ?? 'Unknown',
        'customerName': customerData['name'] ?? 'Unknown',
        'customerEmail': customerData['email'] ?? '',
        'customerId': user.uid,
        'customerPhone': customerData['contactNumber'] ?? '',
        'customerAddress': customerData['address'] ?? '',

        // Service Information
        'service': _selectedService!['name'],
        'serviceId': _selectedService!['id'],
        'price': _convertToDouble(_selectedService!['price']) ?? 0.0,
        'servicePrice': _convertToDouble(_selectedService!['price']) ?? 0.0,
        'serviceDuration': _selectedService!['duration'] ?? 60,
        'serviceDurationUnit': _selectedService!['durationUnit'] ?? 'minutes',
        'serviceCategory': _selectedService!['category'] ?? 'Uncategorized',
        'serviceDescription': _selectedService!['desc'] ?? '',

        // Appointment Details
        'date': DateFormat('yyyy-MM-dd').format(_selectedDate!),
        'time': _selectedTimeSlot!,
        'status': 'scheduled',
        'appointmentId': DateTime.now().millisecondsSinceEpoch.toString(),

        // Metadata
        'createdAt': DateTime.now().toIso8601String(),
        'createdBy': 'Customer App',
        'source': 'Mobile App',
        'priority': 'normal',
        'notes': '',

        // Additional Information
        'customerAccountCreated': customerData['createdAt'] ?? '',
        'lastLogin': DateTime.now().toIso8601String(),
        'appointmentType': 'new',
        'paymentStatus': 'pending',
        'confirmationSent': false,
      };

      // Save appointment to user's personal appointments
      final appointmentRef = _database
          .child('user_appointments')
          .child(user.uid)
          .push();

      await appointmentRef.set(appointmentData);

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Appointment booked successfully!'),
          backgroundColor: Colors.green,
        ),
      );

      // Navigate to My Appointments
      Navigator.pushReplacementNamed(context, '/my-appointments');
    } catch (e) {
      print('Error booking appointment: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error booking appointment: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isSubmitting = false;
      });
    }
  }

  // Helper function to safely convert any value to double
  double? _convertToDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // Collect all categories from services
    final categories = [
      'All',
      ...{
        for (var s in _services) (s['category'] ?? 'Uncategorized').toString(),
      },
    ];
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[700],
        title: Text(
          'Book Appointment',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontFamily: 'Poppins',
          ),
        ),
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
          : _services.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.spa, size: 64, color: Colors.grey[400]),
                  SizedBox(height: 16),
                  Text(
                    'No services available',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey[600],
                      fontFamily: 'Poppins',
                    ),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Date Selection
                  _buildDateSelection(),
                  SizedBox(height: 24),
                  // Time Selection
                  if (_selectedDate != null) _buildTimeSelection(),
                  SizedBox(height: 24),
                  // Category Filter Dropdown
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Categories',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.pink[800],
                          fontFamily: 'Poppins',
                        ),
                      ),
                      DropdownButton<String>(
                        value: _selectedCategory,
                        items: categories.map((cat) {
                          return DropdownMenuItem<String>(
                            value: cat,
                            child: Text(cat),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setState(() {
                            _selectedCategory = val ?? 'All';
                          });
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: 16),
                  // Swipeable Service PageView
                  Container(
                    height: 340,
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: _services
                          .where(
                            (s) =>
                                _selectedCategory == 'All' ||
                                (s['category'] ?? 'Uncategorized').toString() ==
                                    _selectedCategory,
                          )
                          .length,
                      onPageChanged: (idx) {
                        final filtered = _services
                            .where(
                              (s) =>
                                  _selectedCategory == 'All' ||
                                  (s['category'] ?? 'Uncategorized')
                                          .toString() ==
                                      _selectedCategory,
                            )
                            .toList();
                        setState(() {
                          _selectedService = filtered[idx];
                        });
                      },
                      itemBuilder: (context, idx) {
                        final filtered = _services
                            .where(
                              (s) =>
                                  _selectedCategory == 'All' ||
                                  (s['category'] ?? 'Uncategorized')
                                          .toString() ==
                                      _selectedCategory,
                            )
                            .toList();
                        final service = filtered[idx];
                        final imageUrl =
                            service['img'] ??
                            service['image'] ??
                            service['imageUrl'] ??
                            service['serviceImage'] ??
                            '';
                        final price =
                            _convertToDouble(
                              service['price'] ?? service['servicePrice'],
                            ) ??
                            0.0;
                        final name =
                            service['name'] ??
                            service['serviceName'] ??
                            'Unknown Service';
                        final category =
                            service['category']?.toString() ?? 'Uncategorized';
                        return Stack(
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.08),
                                    blurRadius: 8,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: imageUrl.isNotEmpty
                                    ? Image.network(
                                        imageUrl,
                                        fit: BoxFit.cover,
                                        width: double.infinity,
                                        height: double.infinity,
                                      )
                                    : Container(
                                        color: Colors.pink[50],
                                        child: Icon(
                                          Icons.spa,
                                          size: 64,
                                          color: Colors.pink[300],
                                        ),
                                      ),
                              ),
                            ),
                            // Category badge top right
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.pink[700],
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  category,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                              ),
                            ),
                            // Service name and price bottom
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.5),
                                  borderRadius: BorderRadius.vertical(
                                    bottom: Radius.circular(16),
                                  ),
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      name,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        fontFamily: 'Poppins',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      '₱${price.toStringAsFixed(2)}',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        fontFamily: 'Poppins',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  SizedBox(height: 24),
                  // Submit Button
                  _buildSubmitButton(),
                  SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _buildDateSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Date',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.pink[800],
            fontFamily: 'Poppins',
          ),
        ),
        SizedBox(height: 16),
        GestureDetector(
          onTap: _selectDate,
          child: Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.pink[200]!),
            ),
            child: Row(
              children: [
                Icon(Icons.calendar_today, color: Colors.pink[700]),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _selectedDate != null
                        ? DateFormat(
                            'EEEE, MMMM dd, yyyy',
                          ).format(_selectedDate!)
                        : 'Tap to select date',
                    style: TextStyle(
                      fontSize: 16,
                      color: _selectedDate != null
                          ? Colors.black
                          : Colors.grey[600],
                      fontFamily: 'Poppins',
                    ),
                  ),
                ),
                Icon(Icons.arrow_drop_down, color: Colors.pink[700]),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimeSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Time',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.pink[800],
            fontFamily: 'Poppins',
          ),
        ),
        SizedBox(height: 8),
        if (_availableTimeSlots.isEmpty)
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red[200]!),
            ),
            child: Row(
              children: [
                Icon(Icons.warning, color: Colors.red[700], size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No available time slots for this date. Please select another date.',
                    style: TextStyle(
                      color: Colors.red[700],
                      fontWeight: FontWeight.w500,
                      fontFamily: 'Poppins',
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            height: 120,
            child: GridView.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 2.5,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: _availableTimeSlots.length,
              itemBuilder: (context, index) {
                final timeSlot = _availableTimeSlots[index];
                final isSelected = _selectedTimeSlot == timeSlot;
                final displayTime = _formatTo12Hour(timeSlot);

                return GestureDetector(
                  onTap: () => _selectTimeSlot(timeSlot),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.pink[700] : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? Colors.pink[700]!
                            : Colors.grey[300]!,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        displayTime,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.black,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        SizedBox(height: 8),
        Text(
          'Available time slots: ${_availableTimeSlots.length}',
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
            fontStyle: FontStyle.italic,
            fontFamily: 'Poppins',
          ),
        ),
      ],
    );
  }

  // Customer information methods removed - no longer needed

  Widget _buildSubmitButton() {
    final canSubmit =
        _selectedService != null &&
        _selectedDate != null &&
        _selectedTimeSlot != null;

    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: canSubmit && !_isSubmitting ? _submitAppointment : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: canSubmit ? Colors.pink[700] : Colors.grey[400],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: canSubmit ? 4 : 0,
        ),
        child: _isSubmitting
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Booking...',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontFamily: 'Poppins',
                    ),
                  ),
                ],
              )
            : Text(
                'Book Appointment',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  fontFamily: 'Poppins',
                ),
              ),
      ),
    );
  }
}
