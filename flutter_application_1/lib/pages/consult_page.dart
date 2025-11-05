import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

class ConsultPage extends StatefulWidget {
  const ConsultPage({Key? key}) : super(key: key);

  @override
  State<ConsultPage> createState() => _ConsultPageState();
}

class _ConsultPageState extends State<ConsultPage> {
  final _form = GlobalKey<FormState>();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // Form fields
  DateTime? _selectedDate;
  String? _selectedTimeSlot;
  String _consultationType = 'virtual';
  String _duration = '60';
  String _notes = '';

  // State management
  bool _isLoading = false;
  List<String> _availableTimeSlots = [];
  String? _editingConsultationId;

  // Capacity management
  Map<String, dynamic> _dailyLimits = {};
  Map<String, dynamic> _hourlyLimits = {};
  List<Map<String, dynamic>> _existingConsultations = [];

  // Form controllers
  final TextEditingController _notesController = TextEditingController();

  // Show error message
  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadBookingData();
    _loadCapacityData();

    // Handle edit mode if arguments are passed
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args != null && args is Map<String, dynamic>) {
        if (args['editMode'] == true && args['consultation'] != null) {
          _loadEditData(args['consultation']);
        }
      }
    });
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      body: Stack(
        children: [
          Column(
            children: [
              // Header with tabs
              Container(
                padding: const EdgeInsets.fromLTRB(20, 50, 20, 20),
                child: Column(
                  children: [
                    Center(
                      child: Image.asset('assets/bvella_logo.png', height: 150),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _buildTabButton(
                            'Book',
                            Icons.add_circle_outline,
                            true,
                            () async {
                              // Refresh capacity data when switching to booking form
                              await _refreshCapacityData();
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildTabButton(
                            'My Sessions',
                            Icons.history,
                            false,
                            () {
                              Navigator.pushNamed(context, '/my-consultation');
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Content
              Expanded(child: _buildBookingForm()),
              Center(
                child: Text(
                  _consultationType == 'virtual'
                      ? "Your Google Meet link will be available in 'My Consultations' during your scheduled time."
                      : "Please arrive 10 minutes before your scheduled time.",
                  style: TextStyle(
                    fontSize: 14,
                    fontFamily: 'Poppins',
                    color: _consultationType == 'virtual'
                        ? Colors.blue[700]
                        : Colors.pink[700],
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          Positioned(
            top: 30,
            left: 20,
            child: IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new,
                size: 24,
                color: Colors.pink[700],
              ),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.pink),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // Load booking data from Firebase
  void _loadEditData(Map<String, dynamic> consultation) {
    setState(() {
      _editingConsultationId = consultation['id'];
      _selectedDate = DateTime.tryParse(consultation['date'] ?? '');
      _selectedTimeSlot = consultation['time'];
      _consultationType = consultation['consultationType'] ?? 'virtual';
      _duration = consultation['duration']?.toString() ?? '60';
      _notes = consultation['notes'] ?? '';
      _notesController.text = _notes;
    });

    if (_selectedDate != null) {
      _generateTimeSlots();
    }
  }

  Future<void> _loadBookingData() async {
    try {
      // For now, we'll just initialize the time slots
      // In the future, this could load booking windows and limits
      print('Loading consultation booking data...');
    } catch (e) {
      print('Error loading booking data: $e');
    }
  }

  // Load capacity data from Firebase
  Future<void> _loadCapacityData() async {
    try {
      // Load daily limits
      final dailyLimitsSnapshot = await _database
          .child('consultationDailyLimits')
          .get();
      if (dailyLimitsSnapshot.exists) {
        _dailyLimits = Map<String, dynamic>.from(
          dailyLimitsSnapshot.value as Map,
        );
      }

      // Load hourly limits
      final hourlyLimitsSnapshot = await _database
          .child('consultationHourlyLimits')
          .get();
      if (hourlyLimitsSnapshot.exists) {
        _hourlyLimits = Map<String, dynamic>.from(
          hourlyLimitsSnapshot.value as Map,
        );
      }

      // Load existing consultations
      await _loadExistingConsultations();
    } catch (e) {
      print('Error loading capacity data: $e');
    }
  }

  // Refresh capacity data for real-time updates
  Future<void> _refreshCapacityData() async {
    try {
      // Clear existing consultations to get fresh data
      _existingConsultations.clear();

      // Reload capacity data
      await _loadCapacityData();
    } catch (e) {
      print('Error refreshing capacity data: $e');
    }
  }

  // Load existing consultations for capacity checking
  Future<void> _loadExistingConsultations() async {
    try {
      // Load admin-created consultations
      final adminSnapshot = await _database.child('consultations').get();
      if (adminSnapshot.exists) {
        final adminData = Map<String, dynamic>.from(adminSnapshot.value as Map);
        for (var entry in adminData.entries) {
          _existingConsultations.add({
            'id': entry.key,
            ...Map<String, dynamic>.from(entry.value),
            'source': 'admin',
          });
        }
      }

      // Load user-created consultations
      final userSnapshot = await _database.child('user_consultations').get();
      if (userSnapshot.exists) {
        final userData = Map<String, dynamic>.from(userSnapshot.value as Map);
        for (var userEntry in userData.entries) {
          if (userEntry.value is Map) {
            final userConsultations = Map<String, dynamic>.from(
              userEntry.value,
            );
            for (var consultationEntry in userConsultations.entries) {
              _existingConsultations.add({
                'id': consultationEntry.key,
                ...Map<String, dynamic>.from(consultationEntry.value),
                'source': 'user',
              });
            }
          }
        }
      }
    } catch (e) {
      print('Error loading existing consultations: $e');
    }
  }

  // Build consultation type selector
  Widget _buildConsultationTypeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Consultation Type',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildTypeOption(
                'virtual',
                'Consultation',
                Icons.video_call,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildTypeOption('in-person', 'In-Person', Icons.person),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTypeOption(String value, String label, IconData icon) {
    final isSelected = _consultationType == value;
    return GestureDetector(
      onTap: () => setState(() => _consultationType = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.white.withOpacity(0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? Colors.pink[300]!
                : Colors.white.withOpacity(0.3),
            width: 2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? Colors.pink[700] : Colors.white,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.pink[700] : Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Build date picker
  Widget _buildDatePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Date',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _selectDate,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Row(
              children: [
                Icon(Icons.calendar_today, color: Colors.pink[700]),
                const SizedBox(width: 10),
                Text(
                  _selectedDate == null
                      ? "⚠️ Select date"
                      : DateFormat('EEEE, MMMM d, yyyy').format(_selectedDate!),
                  style: TextStyle(
                    color: _selectedDate == null
                        ? Colors.red[600]
                        : Colors.black87,
                    fontSize: 16,
                    fontWeight: _selectedDate == null
                        ? FontWeight.w500
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Build time slot picker
  Widget _buildTimeSlotPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Select Time',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (_selectedDate != null && _selectedTimeSlot == null) ...[
              const SizedBox(width: 8),
              const Text(
                '(Required)',
                style: TextStyle(
                  color: Colors.red,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (_selectedDate != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _availableTimeSlots.isEmpty
                ? Column(
                    children: [
                      Icon(Icons.warning, color: Colors.orange, size: 32),
                      SizedBox(height: 8),
                      Text(
                        'No available time slots for this date',
                        style: TextStyle(
                          color: Colors.orange[700],
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Please select a different date',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                : GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          childAspectRatio: 2.5,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                    itemCount: _availableTimeSlots.length,
                    itemBuilder: (context, index) {
                      final timeSlot = _availableTimeSlots[index];
                      final isSelected = _selectedTimeSlot == timeSlot;
                      final dateString = DateFormat(
                        'yyyy-MM-dd',
                      ).format(_selectedDate!);
                      final isAvailable = _isTimeSlotAvailable(
                        dateString,
                        timeSlot,
                      );

                      return GestureDetector(
                        onTap: isAvailable
                            ? () => _selectTimeSlot(timeSlot)
                            : null,
                        child: Container(
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Colors.pink[700]
                                : isAvailable
                                ? Colors.grey[100]
                                : Colors.grey[300],
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.pink[700]!
                                  : isAvailable
                                  ? Colors.grey[400]!
                                  : Colors.grey[500]!,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              timeSlot,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : isAvailable
                                    ? Colors.black87
                                    : Colors.grey[600],
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Please select a date first',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ],
      ],
    );
  }

  // Build duration selector
  Widget _buildDurationSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Duration',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _duration,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: '30', child: Text('30 minutes')),
                DropdownMenuItem(value: '45', child: Text('45 minutes')),
                DropdownMenuItem(value: '60', child: Text('60 minutes')),
                DropdownMenuItem(value: '90', child: Text('90 minutes')),
              ],
              onChanged: (value) => setState(() => _duration = value!),
            ),
          ),
        ),
      ],
    );
  }

  // Build notes field
  Widget _buildNotesField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Notes (Optional)',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextFormField(
            controller: _notesController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Brief description of consultation purpose...',
              border: InputBorder.none,
              contentPadding: EdgeInsets.all(16),
            ),
            onChanged: (value) => _notes = value,
          ),
        ),
      ],
    );
  }

  // Build submit button
  Widget _buildSubmitButton() {
    final canSubmit = _selectedDate != null && _selectedTimeSlot != null;
    final isEditing = _editingConsultationId != null;

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: canSubmit
            ? (isEditing ? _updateConsultation : _submitConsultation)
            : () => _showValidationError(),
        style: ElevatedButton.styleFrom(
          backgroundColor: canSubmit
              ? (isEditing ? Colors.blue[600] : Colors.pink[600])
              : Colors.grey[300],
          foregroundColor: canSubmit ? Colors.white : Colors.grey[600],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        child: Text(
          isEditing ? 'Update Consultation' : 'Book Consultation',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
    );
  }

  // Show validation error message
  void _showValidationError() {
    String errorMessage = 'Please complete the following fields:\n';

    if (_selectedDate == null) {
      errorMessage += '• Select a consultation date\n';
    }

    if (_selectedTimeSlot == null) {
      errorMessage += '• Select a time slot\n';
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(errorMessage.trim()),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'OK',
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  // Build cancel edit button
  Widget _buildCancelEditButton() {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: () {
          setState(() {
            _editingConsultationId = null;
            _selectedDate = null;
            _selectedTimeSlot = null;
            _notes = '';
            _notesController.clear();
          });
        },
        style: TextButton.styleFrom(
          foregroundColor: Colors.grey[600],
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        child: const Text('Cancel Edit', style: TextStyle(fontSize: 14)),
      ),
    );
  }

  // Select date
  Future<void> _selectDate() async {
    final now = DateTime.now();
    final firstDate = now;
    final lastDate = now.add(const Duration(days: 365));

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (selectedDate != null) {
      setState(() {
        _selectedDate = selectedDate;
        _selectedTimeSlot = null;
      });

      // Refresh capacity data and existing consultations for the selected date
      await _refreshCapacityData();
      _generateTimeSlots();
    }
  }

  // Helper function to format time in 12-hour format
  String _formatTime12Hour(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final minuteStr = minute.toString().padLeft(2, '0');
    return '$displayHour:$minuteStr $period';
  }

  // Generate time slots
  void _generateTimeSlots() {
    if (_selectedDate == null) return;

    final List<String> slots = [];
    final dateString = DateFormat('yyyy-MM-dd').format(_selectedDate!);

    // Generate time slots from 9:00 AM to 5:00 PM (12-hour format)
    for (int hour = 9; hour <= 17; hour++) {
      final timeSlot = _formatTime12Hour(hour, 0);
      if (_isTimeSlotAvailable(dateString, timeSlot)) {
        slots.add(timeSlot);
      }
    }

    setState(() {
      _availableTimeSlots = slots;
    });
  }

  // Select time slot
  void _selectTimeSlot(String timeSlot) {
    setState(() {
      _selectedTimeSlot = timeSlot;
    });
  }

  // Check if time slot is available
  bool _isTimeSlotAvailable(String date, String timeSlot) {
    // Check daily capacity
    final dailyLimit = _getDailyLimit(date);
    final dateConsultations = _existingConsultations
        .where((consultation) => consultation['date'] == date)
        .toList();

    if (dateConsultations.length >= dailyLimit) {
      return false;
    }

    // Check hourly capacity
    final hourlyLimit = _getHourlyLimit(date, timeSlot);
    final timeConsultations = dateConsultations
        .where((consultation) => consultation['time'] == timeSlot)
        .toList();

    if (timeConsultations.length >= hourlyLimit) {
      return false;
    }

    return true;
  }

  // Get daily limit for a specific date
  int _getDailyLimit(String date) {
    return _dailyLimits[date] ?? 10; // Default to 10 if no limit set
  }

  // Get hourly limit for a specific date and time
  int _getHourlyLimit(String date, String timeSlot) {
    if (_hourlyLimits[date] != null && _hourlyLimits[date][timeSlot] != null) {
      return _hourlyLimits[date][timeSlot];
    }
    return 2; // Default to 2 consultations per hour
  }

  // Check if user has a complete profile
  Future<bool> _checkUserProfile(String userId) async {
    try {
      // Check customer_authentication first
      final customerAuthRef = _database.child(
        'customer_authentication/$userId',
      );
      final customerAuthSnapshot = await customerAuthRef.get();

      if (customerAuthSnapshot.exists) {
        final customerData = Map<String, dynamic>.from(
          customerAuthSnapshot.value as Map,
        );
        final name = customerData['name'] ?? '';
        return name.isNotEmpty && name != 'Unknown';
      }

      // Check customer_accounts as fallback
      final customerAccountsRef = _database.child('customer_accounts/$userId');
      final customerAccountsSnapshot = await customerAccountsRef.get();

      if (customerAccountsSnapshot.exists) {
        final customerData = Map<String, dynamic>.from(
          customerAccountsSnapshot.value as Map,
        );
        final name = customerData['name'] ?? '';
        return name.isNotEmpty && name != 'Unknown';
      }

      return false;
    } catch (e) {
      print('Error checking user profile: $e');
      return false;
    }
  }

  // Submit consultation
  Future<void> _submitConsultation() async {
    if (_selectedDate == null || _selectedTimeSlot == null) return;

    setState(() => _isLoading = true);

    try {
      final user = _auth.currentUser;
      if (user == null) {
        _showError('Please log in to book a consultation');
        return;
      }

      // Check capacity before submitting
      final dateString = DateFormat('yyyy-MM-dd').format(_selectedDate!);
      if (!_isTimeSlotAvailable(dateString, _selectedTimeSlot!)) {
        _showError(
          'This time slot is no longer available. Please select another time.',
        );
        // Refresh time slots
        _generateTimeSlots();
        return;
      }

      // Check if user has a profile
      final hasProfile = await _checkUserProfile(user.uid);
      if (!hasProfile) {
        _showError(
          'Please complete your profile first before booking a consultation',
        );
        return;
      }

      // Get customer data from profile
      String customerName = 'Unknown';
      String customerEmail = user.email ?? '';
      String customerPhone = '';
      String customerAddress = '';

      try {
        // Try customer_authentication first
        final customerAuthRef = _database.child(
          'customer_authentication/${user.uid}',
        );
        final customerAuthSnapshot = await customerAuthRef.get();

        if (customerAuthSnapshot.exists) {
          final customerData = Map<String, dynamic>.from(
            customerAuthSnapshot.value as Map,
          );
          customerName = customerData['name'] ?? user.displayName ?? 'Unknown';
          customerEmail = customerData['email'] ?? user.email ?? '';
          customerPhone = customerData['contactNumber'] ?? '';
          customerAddress = customerData['address'] ?? '';

          print(
            'Customer data loaded from customer_authentication: $customerName, $customerEmail, $customerPhone',
          );
        } else {
          // Try customer_accounts as fallback
          print(
            'No data in customer_authentication, trying customer_accounts...',
          );
          final customerAccountsRef = _database.child(
            'customer_accounts/${user.uid}',
          );
          final customerAccountsSnapshot = await customerAccountsRef.get();

          if (customerAccountsSnapshot.exists) {
            final customerData = Map<String, dynamic>.from(
              customerAccountsSnapshot.value as Map,
            );
            customerName =
                customerData['name'] ?? user.displayName ?? 'Unknown';
            customerEmail = customerData['email'] ?? user.email ?? '';
            customerPhone = customerData['contactNumber'] ?? '';
            customerAddress = customerData['address'] ?? '';

            print(
              'Customer data loaded from customer_accounts: $customerName, $customerEmail, $customerPhone',
            );
          } else {
            // Final fallback to Firebase Auth data
            customerName = user.displayName ?? 'Unknown';
            customerEmail = user.email ?? '';
            print(
              'No profile data found, using Firebase Auth fallback: $customerName',
            );
          }
        }
      } catch (e) {
        print('Error fetching customer data: $e');
        customerName = user.displayName ?? 'Unknown';
        customerEmail = user.email ?? '';
      }

      // Create consultation data with unified structure
      final consultationData = {
        'customer': customerName,
        'customerName': customerName, // For compatibility
        'name': customerName, // For compatibility
        'email': customerEmail,
        'phone': customerPhone,
        'address': customerAddress,
        'consultationType': _consultationType,
        'notes': _notes,
        'date': DateFormat('yyyy-MM-dd').format(_selectedDate!),
        'time': _selectedTimeSlot,
        'duration': int.parse(_duration),
        'status': 'scheduled',
        'customerId': user.uid,
        'createdAt': DateTime.now().toIso8601String(),
        'createdBy': 'Customer',
        // Google Meet link for virtual consultations
        'googleMeetLink': _consultationType == 'virtual'
            ? 'https://meet.google.com/hoa-eekv-kri'
            : null,
        // Additional fields for admin interface compatibility
        'source': 'user_consultations',
        'lastModifiedAt': DateTime.now().toIso8601String(),
        'lastModifiedBy': 'Customer',
      };

      print(
        'Saving consultation with customer data: $customerName, $customerEmail, $customerPhone',
      );
      print('Full consultation data: $consultationData');

      if (_editingConsultationId != null) {
        // Update existing consultation - only in user_consultations
        await _database
            .child('user_consultations/${user.uid}/${_editingConsultationId}')
            .update(consultationData);
      } else {
        // Create new consultation - only in user_consultations
        final consultationRef = _database
            .child('user_consultations/${user.uid}')
            .push();
        await consultationRef.set(consultationData);
      }

      if (_editingConsultationId != null) {
        _showSuccess('Consultation updated successfully!');
        Navigator.pop(context); // Go back to consultation history
      } else {
        _showSuccess('Consultation booked successfully!');
        // Reset form
        setState(() {
          _selectedDate = null;
          _selectedTimeSlot = null;
          _notes = '';
          _notesController.clear();
        });
        // Navigate to consultation history page
        Navigator.pushNamed(context, '/my-consultation');
      }
    } catch (e) {
      print('Error booking consultation: $e');
      _showError('Failed to book consultation. Please try again.');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // Update consultation
  Future<void> _updateConsultation() async {
    if (_selectedDate == null || _selectedTimeSlot == null) return;

    setState(() => _isLoading = true);

    try {
      final user = _auth.currentUser;
      if (user == null) {
        _showError('Please log in to update a consultation');
        return;
      }

      // Get customer data from profile
      String customerName = 'Unknown';
      String customerEmail = user.email ?? '';
      String customerPhone = '';
      String customerAddress = '';

      try {
        // Try customer_authentication first
        final customerAuthRef = _database.child(
          'customer_authentication/${user.uid}',
        );
        final customerAuthSnapshot = await customerAuthRef.get();

        if (customerAuthSnapshot.exists) {
          final customerData = Map<String, dynamic>.from(
            customerAuthSnapshot.value as Map,
          );
          customerName = customerData['name'] ?? user.displayName ?? 'Unknown';
          customerEmail = customerData['email'] ?? user.email ?? '';
          customerPhone = customerData['contactNumber'] ?? '';
          customerAddress = customerData['address'] ?? '';
        } else {
          // Try customer_accounts as fallback
          final customerAccountsRef = _database.child(
            'customer_accounts/${user.uid}',
          );
          final customerAccountsSnapshot = await customerAccountsRef.get();

          if (customerAccountsSnapshot.exists) {
            final customerData = Map<String, dynamic>.from(
              customerAccountsSnapshot.value as Map,
            );
            customerName =
                customerData['name'] ?? user.displayName ?? 'Unknown';
            customerEmail = customerData['email'] ?? user.email ?? '';
            customerPhone = customerData['contactNumber'] ?? '';
            customerAddress = customerData['address'] ?? '';
          } else {
            customerName = user.displayName ?? 'Unknown';
            customerEmail = user.email ?? '';
          }
        }
      } catch (e) {
        print('Error fetching customer data: $e');
        customerName = user.displayName ?? 'Unknown';
        customerEmail = user.email ?? '';
      }

      // Create updated consultation data with unified structure
      final updatedData = {
        'customer': customerName,
        'customerName': customerName, // For compatibility
        'name': customerName, // For compatibility
        'email': customerEmail,
        'phone': customerPhone,
        'address': customerAddress,
        'consultationType': _consultationType,
        'notes': _notes,
        'date': DateFormat('yyyy-MM-dd').format(_selectedDate!),
        'time': _selectedTimeSlot,
        'duration': int.parse(_duration),
        'status': 'scheduled',
        'customerId': user.uid,
        'lastModifiedAt': DateTime.now().toIso8601String(),
        'lastModifiedBy': 'Customer',
        // Google Meet link for virtual consultations
        'googleMeetLink': _consultationType == 'virtual'
            ? 'https://meet.google.com/hoa-eekv-kri'
            : null,
        // Additional fields for admin interface compatibility
        'source': 'user_consultations',
      };

      // Update in user consultations only
      await _database
          .child('user_consultations/${user.uid}/$_editingConsultationId')
          .update(updatedData);

      _showSuccess('Consultation updated successfully!');

      // Reset form
      setState(() {
        _editingConsultationId = null;
        _selectedDate = null;
        _selectedTimeSlot = null;
        _notes = '';
        _notesController.clear();
      });

      Navigator.pop(context); // Go back to consultation history
    } catch (e) {
      print('Error updating consultation: $e');
      _showError('Failed to update consultation. Please try again.');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // Show success message
  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Build tab button
  Widget _buildTabButton(
    String title,
    IconData icon,
    bool isSelected,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: isSelected ? Colors.pink[700] : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? Colors.pink[700]! : Colors.grey[300]!,
            width: 2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? Colors.white : Colors.pink[700],
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.pink[700],
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Build booking form
  Widget _buildBookingForm() {
    return SingleChildScrollView(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.pink[700],
              borderRadius: BorderRadius.circular(30),
            ),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_editingConsultationId != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.edit, size: 16, color: Colors.white),
                          const SizedBox(width: 6),
                          const Text(
                            'Editing Consultation',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Text(
                    'Book Your Consultation',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildConsultationTypeSelector(),
                  const SizedBox(height: 15),
                  _buildDatePicker(),
                  const SizedBox(height: 15),
                  _buildTimeSlotPicker(),
                  const SizedBox(height: 15),
                  _buildDurationSelector(),
                  const SizedBox(height: 15),
                  _buildNotesField(),
                  const SizedBox(height: 20),
                  _buildSubmitButton(),
                  if (_editingConsultationId != null) ...[
                    const SizedBox(height: 8),
                    _buildCancelEditButton(),
                  ],
                ],
              ),
            ),
          ),
          // ...existing code...
        ],
      ),
    );
  }
}
