import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import '../widgets/app_drawer.dart';

class HomePage extends StatefulWidget {
  final VoidCallback? toggleTheme;
  const HomePage({this.toggleTheme, Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final PageController _promoController = PageController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _promoIndex = 0;
  int _productPage = 0;
  int _servicePage = 0;
  late Timer _timer;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  List<Map<String, dynamic>> _activePromotions = [];
  List<Map<String, dynamic>> _topProducts = [];
  List<Map<String, dynamic>> _topServices = [];

  // Stream subscriptions for memory leak prevention
  StreamSubscription<DatabaseEvent>? _promotionsListener;
  StreamSubscription<DatabaseEvent>? _servicesListener;
  StreamSubscription<DatabaseEvent>? _appointmentsListener;
  StreamSubscription<DatabaseEvent>? _productsListener;
  StreamSubscription<DatabaseEvent>? _reservationsListener;

  @override
  void initState() {
    super.initState();
    _loadActivePromotions();
    _loadTopProducts();
    _loadTopServices();
    // Auto-slide every 5 seconds
    _timer = Timer.periodic(Duration(seconds: 5), (timer) {
      if (_promoController.hasClients && _activePromotions.isNotEmpty) {
        _promoIndex = (_promoIndex + 1) % _activePromotions.length;
        _promoController.animateToPage(
          _promoIndex,
          duration: Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  void _loadActivePromotions() {
    _promotionsListener = _database.child('promotions').onValue.listen((event) {
      if (event.snapshot.exists) {
        final data = event.snapshot.value as Map<dynamic, dynamic>?;
        if (data != null) {
          final promotions = <Map<String, dynamic>>[];
          data.forEach((key, value) {
            if (value is Map<dynamic, dynamic>) {
              final promo = Map<String, dynamic>.from(value);
              // Only include active promotions (not archived)
              if (promo['archived'] != true) {
                // Defensive: ensure all required keys exist
                promotions.add({
                  'id': key,
                  'imageUrl': promo['imageUrl'] ?? '',
                  'title': promo['title'] ?? 'Promotion',
                  ...promo,
                });
              }
            }
          });
          if (mounted) {
            setState(() {
              _activePromotions = promotions;
            });
          }
        }
      }
    });
  }

  void _loadTopProducts() {
    // Load products and user reservations to calculate top products
    _productsListener = _database.child('products').onValue.listen((
      productsEvent,
    ) {
      _reservationsListener = _database
          .child('user_reservations')
          .onValue
          .listen((reservationsEvent) {
            if (productsEvent.snapshot.exists &&
                reservationsEvent.snapshot.exists) {
              final productsData =
                  productsEvent.snapshot.value as Map<dynamic, dynamic>?;
              final reservationsData =
                  reservationsEvent.snapshot.value as Map<dynamic, dynamic>?;

              if (productsData != null && reservationsData != null) {
                final products = <Map<String, dynamic>>[];
                final productRatings = <String, List<double>>{};

                // Parse products with defensive defaults
                productsData.forEach((key, value) {
                  if (value is Map<dynamic, dynamic>) {
                    final product = Map<String, dynamic>.from(value);
                    products.add({
                      'id': key,
                      'img': product['img'] ?? product['imageUrl'] ?? '',
                      'name': product['name'] ?? 'Product',
                      'price': product['price'] ?? '0',
                      ...product,
                    });
                  }
                });

                // Parse user reservations to get ratings
                reservationsData.forEach((userId, userReservations) {
                  if (userReservations is Map<dynamic, dynamic>) {
                    userReservations.forEach((reservationId, reservation) {
                      if (reservation is Map<dynamic, dynamic>) {
                        final reservationData = Map<String, dynamic>.from(
                          reservation,
                        );

                        // Only process completed reservations with ratings
                        if (reservationData['status'] == 'completed' &&
                            reservationData['rating'] != null) {
                          final productId =
                              reservationData['productId'] as String?;
                          final ratingValue =
                              (reservationData['rating'] as num?)?.toDouble() ??
                              0.0;

                          if (productId != null && ratingValue > 0) {
                            productRatings
                                .putIfAbsent(productId, () => [])
                                .add(ratingValue);
                          }
                        }
                      }
                    });
                  }
                });

                // Calculate average rating for each product
                final productsWithRatings = <Map<String, dynamic>>[];
                for (final product in products) {
                  final productId = product['id'] as String;
                  final productRatingsList = productRatings[productId] ?? [];

                  if (productRatingsList.isNotEmpty) {
                    final averageRating =
                        productRatingsList.reduce((a, b) => a + b) /
                        productRatingsList.length;
                    productsWithRatings.add({
                      ...product,
                      'averageRating': averageRating,
                      'ratingCount': productRatingsList.length,
                    });
                  }
                }

                // Sort by average rating and take top 3
                productsWithRatings.sort(
                  (a, b) => (b['averageRating'] as double).compareTo(
                    a['averageRating'] as double,
                  ),
                );
                final topProducts = productsWithRatings.take(3).toList();

                if (mounted) {
                  setState(() {
                    _topProducts = topProducts;
                  });
                }
              }
            }
          });
    });
  }

  void _loadTopServices() {
    // Load services and user appointments to calculate top services
    _servicesListener = _database.child('services').onValue.listen((
      servicesEvent,
    ) {
      _appointmentsListener = _database
          .child('user_appointments')
          .onValue
          .listen((appointmentsEvent) {
            if (servicesEvent.snapshot.exists &&
                appointmentsEvent.snapshot.exists) {
              final servicesData =
                  servicesEvent.snapshot.value as Map<dynamic, dynamic>?;
              final appointmentsData =
                  appointmentsEvent.snapshot.value as Map<dynamic, dynamic>?;

              if (servicesData != null && appointmentsData != null) {
                final services = <Map<String, dynamic>>[];
                final serviceRatings = <String, List<double>>{};

                // Parse services with defensive defaults
                servicesData.forEach((key, value) {
                  if (value is Map<dynamic, dynamic>) {
                    final service = Map<String, dynamic>.from(value);
                    services.add({
                      'id': key,
                      'img': service['img'] ?? service['imageUrl'] ?? '',
                      'name': service['name'] ?? 'Service',
                      'price': service['price'] ?? '0',
                      'duration': service['duration'] ?? '0',
                      ...service,
                    });
                  }
                });

                // Parse user appointments to get ratings
                appointmentsData.forEach((userId, userAppointments) {
                  if (userAppointments is Map<dynamic, dynamic>) {
                    userAppointments.forEach((appointmentId, appointment) {
                      if (appointment is Map<dynamic, dynamic>) {
                        final appointmentData = Map<String, dynamic>.from(
                          appointment,
                        );

                        // Only process completed appointments with ratings
                        if (appointmentData['status'] == 'completed' &&
                            appointmentData['rating'] != null) {
                          final serviceId =
                              appointmentData['serviceId'] as String?;
                          final ratingValue =
                              (appointmentData['rating'] as num?)?.toDouble() ??
                              0.0;

                          if (serviceId != null && ratingValue > 0) {
                            serviceRatings
                                .putIfAbsent(serviceId, () => [])
                                .add(ratingValue);
                          }
                        }
                      }
                    });
                  }
                });

                // Calculate average rating for each service
                final servicesWithRatings = <Map<String, dynamic>>[];
                for (final service in services) {
                  final serviceId = service['id'] as String;
                  final serviceRatingsList = serviceRatings[serviceId] ?? [];

                  if (serviceRatingsList.isNotEmpty) {
                    final averageRating =
                        serviceRatingsList.reduce((a, b) => a + b) /
                        serviceRatingsList.length;
                    servicesWithRatings.add({
                      ...service,
                      'averageRating': averageRating,
                      'ratingCount': serviceRatingsList.length,
                    });
                  }
                }

                // Sort by average rating and take top 3
                servicesWithRatings.sort(
                  (a, b) => (b['averageRating'] as double).compareTo(
                    a['averageRating'] as double,
                  ),
                );
                final topServices = servicesWithRatings.take(3).toList();

                if (mounted) {
                  setState(() {
                    _topServices = topServices;
                  });
                }
              }
            }
          });
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _promoController.dispose();
    // Cancel all stream subscriptions to prevent memory leaks
    _promotionsListener?.cancel();
    _servicesListener?.cancel();
    _appointmentsListener?.cancel();
    _productsListener?.cancel();
    _reservationsListener?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    try {
      final dimensions = _getResponsiveDimensions(context);
      final screenSize = MediaQuery.of(context).size;
      final screenWidth = screenSize.width;
      final screenHeight = screenSize.height;

      // Debug: Log all top-level data for nulls
      assert(() {
        debugPrint('Active Promotions:');
        for (var promo in _activePromotions) {
          promo.forEach((k, v) {
            if (v == null) debugPrint('Null in promo: $k');
          });
        }
        debugPrint('Top Products:');
        for (var prod in _topProducts) {
          prod.forEach((k, v) {
            if (v == null) debugPrint('Null in product: $k');
          });
        }
        debugPrint('Top Services:');
        for (var serv in _topServices) {
          serv.forEach((k, v) {
            if (v == null) debugPrint('Null in service: $k');
          });
        }
        return true;
      }());

      return Scaffold(
        key: _scaffoldKey,
        drawer: buildAppDrawer(context, widget.toggleTheme ?? () {}),
        body: Stack(
          children: [
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return CustomScrollView(
                    physics: ClampingScrollPhysics(),
                    shrinkWrap: false,
                    slivers: [
                      // Header Section - Responsive container with guaranteed visibility
                      SliverToBoxAdapter(
                        child: Container(
                          width: double.infinity,
                          // Responsive container that adapts to content with guaranteed minimum
                          constraints: BoxConstraints(
                            minHeight: screenHeight * 0.35,
                            maxHeight: screenHeight * 0.65,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.pink[100]!, Colors.pink[50]!],
                            ),
                          ),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: dimensions['padding']!,
                              vertical: dimensions['padding']! * 1.2,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Logo section - Fully responsive sizing
                                Container(
                                  constraints: BoxConstraints(
                                    maxHeight: dimensions['logoHeight']!,
                                    maxWidth:
                                        screenWidth *
                                        (dimensions['isLargeTablet']! > 0
                                            ? 0.5
                                            : dimensions['isTablet']! > 0
                                            ? 0.6
                                            : 0.7),
                                    minHeight: 60,
                                    minWidth: 100,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.contain,
                                    child: Image.asset(
                                      'assets/bvella_logo.png',
                                      errorBuilder:
                                          (context, error, stackTrace) => Icon(
                                            Icons.spa,
                                            size: 48,
                                            color: Colors.pink[400],
                                          ),
                                    ),
                                  ),
                                ),

                                SizedBox(height: dimensions['padding']! * 1.5),

                                // Search bar - Fully responsive container
                                Container(
                                  width: double.infinity,
                                  constraints: BoxConstraints(
                                    maxWidth: dimensions['isLargeTablet']! > 0
                                        ? 600
                                        : dimensions['isTablet']! > 0
                                        ? 500
                                        : screenWidth * 0.9,
                                    minHeight: dimensions['isSmallPhone']! > 0
                                        ? 40
                                        : 45,
                                    maxHeight: dimensions['isLargeTablet']! > 0
                                        ? 70
                                        : 60,
                                    minWidth: 200,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(25),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.1),
                                        blurRadius: 8,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: TextField(
                                    decoration: InputDecoration(
                                      hintText: "Browse Services",
                                      hintStyle: TextStyle(
                                        color: Colors.grey[600],
                                        fontSize: dimensions['fontSize']! + 2,
                                        fontFamily: 'Poppins',
                                      ),
                                      prefixIcon: Icon(
                                        Icons.search,
                                        color: Colors.pink[700],
                                        size: dimensions['fontSize']! + 8,
                                      ),
                                      filled: true,
                                      fillColor: Colors.white,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: dimensions['padding']!,
                                        vertical: 16,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(25),
                                        borderSide: BorderSide.none,
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(25),
                                        borderSide: BorderSide(
                                          color: Colors.pink[200]!,
                                          width: 1,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(25),
                                        borderSide: BorderSide(
                                          color: Colors.pink[700]!,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    onChanged: (q) {
                                      Navigator.pushNamed(
                                        context,
                                        '/services',
                                        arguments: q,
                                      );
                                    },
                                  ),
                                ),

                                SizedBox(height: dimensions['padding']! * 2),

                                // Action buttons - Fully responsive layout with guaranteed visibility
                                Container(
                                  constraints: BoxConstraints(
                                    minHeight: dimensions['isSmallPhone']! > 0
                                        ? 90
                                        : 110,
                                    maxHeight: dimensions['isLargeTablet']! > 0
                                        ? 200
                                        : 170,
                                  ),
                                  child: Wrap(
                                    alignment: WrapAlignment.spaceEvenly,
                                    spacing:
                                        dimensions['padding']! *
                                        (dimensions['isSmallPhone']! > 0
                                            ? 0.8
                                            : 1.0),
                                    runSpacing:
                                        dimensions['padding']! *
                                        (dimensions['isSmallPhone']! > 0
                                            ? 0.8
                                            : 1.0),
                                    clipBehavior: Clip.none,
                                    children: [
                                      _homeButton(
                                        Icons.calendar_month,
                                        'Appointment',
                                        '/appointment',
                                        dimensions,
                                      ),
                                      _homeButton(
                                        Icons.video_call,
                                        'Consult',
                                        '/consult',
                                        dimensions,
                                      ),
                                      _homeButton(
                                        Icons.medical_services,
                                        'Services',
                                        '/services',
                                        dimensions,
                                      ),
                                      _homeButton(
                                        Icons.shopping_bag,
                                        'Products',
                                        '/products',
                                        dimensions,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Spacing between sections
                      SliverToBoxAdapter(
                        child: SizedBox(height: dimensions['padding']! * 2),
                      ),

                      // Promotions Section - Responsive container with guaranteed visibility
                      SliverToBoxAdapter(
                        child: Container(
                          margin: EdgeInsets.symmetric(
                            horizontal: dimensions['padding']!,
                          ),
                          constraints: BoxConstraints(
                            minHeight: 120,
                            maxHeight: screenHeight * 0.25,
                          ),
                          child: Container(
                            height: dimensions['promoHeight']!,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: _activePromotions.isEmpty
                                ? _promoPlaceholder(
                                    "No active promotions",
                                    dimensions,
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(20),
                                    child: PageView.builder(
                                      controller: _promoController,
                                      itemCount: _activePromotions.length,
                                      itemBuilder: (context, index) {
                                        return _buildPromoCard(
                                          _activePromotions[index],
                                          dimensions,
                                        );
                                      },
                                    ),
                                  ),
                          ),
                        ),
                      ),

                      // Spacing
                      SliverToBoxAdapter(
                        child: SizedBox(height: dimensions['padding']! * 2.5),
                      ),

                      // Top Products Section - Responsive layout
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: dimensions['padding']!,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Section Header with arrows
                              Row(
                                children: [
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal:
                                          dimensions['cardPadding']! + 6,
                                      vertical: dimensions['cardPadding']!,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.pink[700]!,
                                          Colors.pink[500]!,
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(25),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.pink.withOpacity(0.3),
                                          blurRadius: 6,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.star,
                                          color: Colors.white,
                                          size: dimensions['fontSize']! + 4,
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          "Top Rated Products",
                                          style: TextStyle(
                                            fontSize:
                                                dimensions['titleFontSize']! +
                                                2,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                            fontFamily: 'Poppins',
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Spacer(),
                                  IconButton(
                                    icon: Text(
                                      '<',
                                      style: TextStyle(
                                        fontSize: 24,
                                        color: Colors.pink[700],
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    onPressed: _productPage > 0
                                        ? () => setState(() => _productPage--)
                                        : null,
                                  ),
                                  IconButton(
                                    icon: Text(
                                      '>',
                                      style: TextStyle(
                                        fontSize: 24,
                                        color: Colors.pink[700],
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    onPressed:
                                        (_productPage + 2) < _topProducts.length
                                        ? () => setState(() => _productPage++)
                                        : null,
                                  ),
                                ],
                              ),
                              SizedBox(height: 16),
                              // Products Grid - show 2 at a time
                              _topProducts.isEmpty
                                  ? Container(
                                      height: 80,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.pink[50]!,
                                            Colors.pink[25]!,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.pink.shade200,
                                          width: 1.5,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.shopping_bag_outlined,
                                            color: Colors.pink[400],
                                            size: dimensions['fontSize']! + 8,
                                          ),
                                          SizedBox(height: 4),
                                          Text(
                                            "No rated products yet",
                                            style: TextStyle(
                                              color: Colors.pink[700],
                                              fontWeight: FontWeight.w600,
                                              fontSize: dimensions['fontSize']!,
                                              fontFamily: 'Poppins',
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : GridView.builder(
                                      shrinkWrap: true,
                                      physics: NeverScrollableScrollPhysics(),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: 2,
                                            childAspectRatio: 0.8,
                                            crossAxisSpacing: 12,
                                            mainAxisSpacing: 12,
                                          ),
                                      itemCount:
                                          (_topProducts.length -
                                                  _productPage) >=
                                              2
                                          ? 2
                                          : (_topProducts.length -
                                                _productPage),
                                      itemBuilder: (context, index) {
                                        int realIndex = _productPage + index;
                                        return _buildTopProductCard(
                                          _topProducts[realIndex],
                                          realIndex + 1,
                                          dimensions,
                                        );
                                      },
                                    ),
                            ],
                          ),
                        ),
                      ),

                      // Spacing
                      SliverToBoxAdapter(
                        child: SizedBox(height: dimensions['padding']! * 2.5),
                      ),

                      // Top Services Section - Responsive layout
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: dimensions['padding']!,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Section Header with arrows
                              Row(
                                children: [
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal:
                                          dimensions['cardPadding']! + 6,
                                      vertical: dimensions['cardPadding']!,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.pink[700]!,
                                          Colors.pink[500]!,
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(25),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.pink.withOpacity(0.3),
                                          blurRadius: 6,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.spa,
                                          color: Colors.white,
                                          size: dimensions['fontSize']! + 4,
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          "Top Rated Services",
                                          style: TextStyle(
                                            fontSize:
                                                dimensions['titleFontSize']! +
                                                2,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                            fontFamily: 'Poppins',
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Spacer(),
                                  IconButton(
                                    icon: Text(
                                      '<',
                                      style: TextStyle(
                                        fontSize: 24,
                                        color: Colors.pink[700],
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    onPressed: _servicePage > 0
                                        ? () => setState(() => _servicePage--)
                                        : null,
                                  ),
                                  IconButton(
                                    icon: Text(
                                      '>',
                                      style: TextStyle(
                                        fontSize: 24,
                                        color: Colors.pink[700],
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    onPressed:
                                        (_servicePage + 2) < _topServices.length
                                        ? () => setState(() => _servicePage++)
                                        : null,
                                  ),
                                ],
                              ),
                              SizedBox(height: 16),
                              // Services Grid - show 2 at a time
                              _topServices.isEmpty
                                  ? Container(
                                      height: 80,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.pink[50]!,
                                            Colors.pink[25]!,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.pink.shade200,
                                          width: 1.5,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.spa_outlined,
                                            color: Colors.pink[400],
                                            size: dimensions['fontSize']! + 8,
                                          ),
                                          SizedBox(height: 4),
                                          Text(
                                            "No rated services yet",
                                            style: TextStyle(
                                              color: Colors.pink[700],
                                              fontWeight: FontWeight.w600,
                                              fontSize: dimensions['fontSize']!,
                                              fontFamily: 'Poppins',
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : GridView.builder(
                                      shrinkWrap: true,
                                      physics: NeverScrollableScrollPhysics(),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: 2,
                                            childAspectRatio: 0.8,
                                            crossAxisSpacing: 12,
                                            mainAxisSpacing: 12,
                                          ),
                                      itemCount:
                                          (_topServices.length -
                                                  _servicePage) >=
                                              2
                                          ? 2
                                          : (_topServices.length -
                                                _servicePage),
                                      itemBuilder: (context, index) {
                                        int realIndex = _servicePage + index;
                                        return _buildTopServiceCard(
                                          _topServices[realIndex],
                                          realIndex + 1,
                                          dimensions,
                                        );
                                      },
                                    ),
                            ],
                          ),
                        ),
                      ),

                      // Bottom spacing
                      SliverToBoxAdapter(
                        child: SizedBox(height: dimensions['padding']! * 3),
                      ),
                    ],
                  );
                },
              ),
            ),
            // Fixed Menu Button at top left - Fully responsive
            Positioned(
              top: dimensions['isSmallPhone']! > 0 ? 40 : 50,
              left: dimensions['isSmallPhone']! > 0 ? 15 : 20,
              child: GestureDetector(
                onTap: () {
                  // Use the scaffold key to reliably open/close the drawer
                  if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
                    Navigator.of(context).pop();
                  } else {
                    _scaffoldKey.currentState?.openDrawer();
                  }
                },
                child: Container(
                  width: dimensions['isSmallPhone']! > 0 ? 45 : 50,
                  height: dimensions['isSmallPhone']! > 0 ? 45 : 50,
                  decoration: BoxDecoration(
                    color: Colors.pink[700],
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: dimensions['isSmallPhone']! > 0 ? 6 : 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.menu,
                    size: dimensions['menuIconSize']!,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      return Scaffold(
        backgroundColor: Colors.red[900],
        body: SafeArea(
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: CircleAvatar(
                  backgroundColor: Colors.pink[700],
                  child: Icon(Icons.menu, color: Colors.white),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'A critical error occurred.',
                    style: TextStyle(
                      color: Colors.yellow,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    e.toString(),
                    style: TextStyle(color: Colors.yellow, fontSize: 14),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Please contact support or check your data.',
                    style: TextStyle(color: Colors.yellow, fontSize: 14),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
  }

  Widget _promoPlaceholder(String text, Map<String, double> dimensions) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.pink[50],
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.pink.shade200),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(color: Colors.pink[700], fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildPromoCard(
    Map<String, dynamic> promo,
    Map<String, double> dimensions,
  ) {
    // Null guard: skip if required fields are missing
    if (!promo.containsKey('imageUrl') || promo['imageUrl'] == null)
      return SizedBox.shrink();
    if (!promo.containsKey('title') || promo['title'] == null)
      return SizedBox.shrink();
    final imageUrl = promo['imageUrl'] as String;
    final title = promo['title'] as String;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.pink.shade200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: imageUrl.isNotEmpty
            ? LayoutBuilder(
                builder: (context, constraints) {
                  final screenWidth = MediaQuery.of(context).size.width;
                  final isWideScreen = screenWidth > 600;
                  return Image.network(
                    imageUrl,
                    fit: isWideScreen ? BoxFit.cover : BoxFit.fill,
                    width: double.infinity,
                    height: double.infinity,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        color: Colors.pink[50],
                        alignment: Alignment.center,
                        child: CircularProgressIndicator(
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                    loadingProgress.expectedTotalBytes!
                              : null,
                          color: Colors.pink[400],
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        color: Colors.pink[50],
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.image_not_supported,
                              color: Colors.pink[400],
                              size: 32,
                            ),
                            SizedBox(height: 8),
                            Text(
                              title,
                              style: TextStyle(
                                color: Colors.pink[700],
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              )
            : Container(
                color: Colors.pink[50],
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.campaign, color: Colors.pink[400], size: 32),
                    SizedBox(height: 8),
                    Text(
                      title,
                      style: TextStyle(
                        color: Colors.pink[700],
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildTopProductCard(
    Map<String, dynamic> product,
    int position,
    Map<String, double> dimensions,
  ) {
    // Null guard: skip if required fields are missing
    if ((!product.containsKey('img') && !product.containsKey('imageUrl')) ||
        (!product.containsKey('name') || product['name'] == null)) {
      return SizedBox.shrink();
    }
    final productImage = (product['img'] is String && product['img'] != null)
        ? product['img'] as String
        : (product['imageUrl'] is String && product['imageUrl'] != null)
        ? product['imageUrl'] as String
        : '';
    final productName = (product['name'] is String && product['name'] != null)
        ? product['name'] as String
        : 'Product';
    final productPrice = (product['price'] != null)
        ? product['price'].toString()
        : '0';
    final averageRating = (product['averageRating'] is num)
        ? (product['averageRating'] as num).toDouble()
        : 0.0;
    final ratingCount = (product['ratingCount'] is num)
        ? (product['ratingCount'] as num).toInt()
        : 0;
    return Builder(
      builder: (context) => GestureDetector(
        onTap: () {
          Navigator.pushNamed(context, '/products', arguments: productName);
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                spreadRadius: 1,
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Stack(
                  children: [
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                        color: Colors.grey.shade100,
                      ),
                      child: productImage.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(12),
                              ),
                              child: Image.network(
                                productImage,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return Container(
                                    color: Colors.grey.shade200,
                                    child: Icon(
                                      Icons.shopping_bag,
                                      color: Colors.grey.shade400,
                                      size: 30,
                                    ),
                                  );
                                },
                                loadingBuilder:
                                    (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return Container(
                                        color: Colors.grey.shade200,
                                        child: Center(
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  Colors.pink.shade300,
                                                ),
                                          ),
                                        ),
                                      );
                                    },
                              ),
                            )
                          : Container(
                              color: Colors.grey.shade200,
                              child: Icon(
                                Icons.shopping_bag,
                                color: Colors.grey.shade400,
                                size: 30,
                              ),
                            ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.pink[700],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '#$position',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        productName,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[800],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.star, color: Colors.amber, size: 12),
                          SizedBox(width: 2),
                          Text(
                            averageRating.toStringAsFixed(1),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[700],
                            ),
                          ),
                          SizedBox(width: 2),
                          Text(
                            '($ratingCount)',
                            style: TextStyle(
                              fontSize: 9,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                      Spacer(),
                      Text(
                        '₱$productPrice',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.pink[700],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopServiceCard(
    Map<String, dynamic> service,
    int position,
    Map<String, double> dimensions,
  ) {
    // Null guard: skip if required fields are missing
    if ((!service.containsKey('img') && !service.containsKey('imageUrl')) ||
        (!service.containsKey('name') || service['name'] == null)) {
      return SizedBox.shrink();
    }
    final serviceImage = (service['img'] is String && service['img'] != null)
        ? service['img'] as String
        : (service['imageUrl'] is String && service['imageUrl'] != null)
        ? service['imageUrl'] as String
        : '';
    final serviceName = (service['name'] is String && service['name'] != null)
        ? service['name'] as String
        : 'Service';
    final servicePrice = (service['price'] != null)
        ? service['price'].toString()
        : '0';
    final serviceDuration = (service['duration'] != null)
        ? service['duration'].toString()
        : '0';
    final averageRating = (service['averageRating'] is num)
        ? (service['averageRating'] as num).toDouble()
        : 0.0;
    final ratingCount = (service['ratingCount'] is num)
        ? (service['ratingCount'] as num).toInt()
        : 0;
    return Builder(
      builder: (context) => GestureDetector(
        onTap: () {
          Navigator.pushNamed(context, '/services', arguments: serviceName);
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                spreadRadius: 1,
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Stack(
                  children: [
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                        color: Colors.grey.shade100,
                      ),
                      child: serviceImage.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(12),
                              ),
                              child: Image.network(
                                serviceImage,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return Container(
                                    color: Colors.grey.shade200,
                                    child: Icon(
                                      Icons.spa,
                                      color: Colors.grey.shade400,
                                      size: 30,
                                    ),
                                  );
                                },
                                loadingBuilder:
                                    (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return Container(
                                        color: Colors.grey.shade200,
                                        child: Center(
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  Colors.pink.shade300,
                                                ),
                                          ),
                                        ),
                                      );
                                    },
                              ),
                            )
                          : Container(
                              color: Colors.grey.shade200,
                              child: Icon(
                                Icons.spa,
                                color: Colors.grey.shade400,
                                size: 30,
                              ),
                            ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.pink[700],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '#$position',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        serviceName,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[800],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.star, color: Colors.amber, size: 12),
                          SizedBox(width: 2),
                          Text(
                            averageRating.toStringAsFixed(1),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[700],
                            ),
                          ),
                          SizedBox(width: 2),
                          Text(
                            '($ratingCount)',
                            style: TextStyle(
                              fontSize: 9,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                      Spacer(),
                      Text(
                        '₱$servicePrice',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.pink[700],
                        ),
                      ),
                      Text(
                        '${serviceDuration}min',
                        style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _homeButton(
    IconData icon,
    String label,
    String route,
    Map<String, double> dimensions,
  ) => Builder(
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => Navigator.pushNamed(context, route),
          child: Container(
            width:
                dimensions['fontSize']! *
                (dimensions['isSmallPhone']! > 0 ? 2.5 : 3),
            height:
                dimensions['fontSize']! *
                (dimensions['isSmallPhone']! > 0 ? 2.5 : 3),
            decoration: BoxDecoration(
              color: Colors.pink[700],
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.pink.withOpacity(0.3),
                  blurRadius: dimensions['isSmallPhone']! > 0 ? 3 : 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: Colors.white,
              size:
                  dimensions['fontSize']! +
                  (dimensions['isSmallPhone']! > 0 ? 2 : 4),
            ),
          ),
        ),
        SizedBox(height: dimensions['isSmallPhone']! > 0 ? 2 : 4),
        Text(
          label,
          style: TextStyle(
            fontSize:
                dimensions['fontSize']! -
                (dimensions['isSmallPhone']! > 0 ? 3 : 2),
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );

  Map<String, double> _getResponsiveDimensions(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;

    // More granular device detection
    final isLargeTablet = screenWidth > 900;
    final isTablet = screenWidth > 600 && screenWidth <= 900;
    final isLargePhone = screenWidth > 400 && screenWidth <= 600;
    final isMediumPhone = screenWidth > 360 && screenWidth <= 400;
    final isSmallPhone = screenWidth <= 360;

    // Calculate responsive values based on screen width
    final baseSize = screenWidth / 25; // Base size calculation
    final logoHeight = screenHeight * 0.15; // 15% of screen height
    final padding = screenWidth * 0.04; // 4% of screen width
    final fontSize = baseSize.clamp(12.0, 18.0);
    final titleFontSize = (baseSize * 1.2).clamp(16.0, 24.0);
    final menuIconSize = (baseSize * 1.5).clamp(20.0, 32.0);
    final promoHeight = screenHeight * 0.25; // 25% of screen height

    return {
      'menuIconSize': menuIconSize,
      'logoHeight': logoHeight,
      'padding': padding,
      'fontSize': fontSize,
      'titleFontSize': titleFontSize,
      'cardPadding': padding * 0.8,
      'promoHeight': promoHeight,
      'isLargeTablet': isLargeTablet ? 1.0 : 0.0,
      'isTablet': isTablet ? 1.0 : 0.0,
      'isLargePhone': isLargePhone ? 1.0 : 0.0,
      'isMediumPhone': isMediumPhone ? 1.0 : 0.0,
      'isSmallPhone': isSmallPhone ? 1.0 : 0.0,
    };
  }
}
