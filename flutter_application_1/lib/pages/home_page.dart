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
  List<Map<String, dynamic>> _topServices = [];
  List<Map<String, dynamic>> _topProducts = [];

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
    _loadTopServices();
    _loadTopProducts();
    // 🔻 Auto-slide every 5 seconds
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
                promotions.add({'id': key, ...promo});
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

                // Parse services
                servicesData.forEach((key, value) {
                  if (value is Map<dynamic, dynamic>) {
                    services.add({
                      'id': key,
                      ...Map<String, dynamic>.from(value),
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

                // Sort by average rating and take top 2
                servicesWithRatings.sort(
                  (a, b) => (b['averageRating'] as double).compareTo(
                    a['averageRating'] as double,
                  ),
                );
                final topServices = servicesWithRatings.take(2).toList();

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

  Future<void> _loadTopProducts() async {
    try {
      // Load products data
      final productsSnapshot = await _database.child('products').get();
      if (productsSnapshot.exists) {
        final productsData = productsSnapshot.value as Map<dynamic, dynamic>;

        // Load user reservations to get ratings
        final reservationsSnapshot = await _database
            .child('user_reservations')
            .get();
        final reservationsData =
            reservationsSnapshot.value as Map<dynamic, dynamic>? ?? {};

        // Calculate ratings for each product
        final productsWithRatings = <Map<String, dynamic>>[];

        productsData.forEach((productId, productData) {
          final product = Map<String, dynamic>.from(productData as Map);
          product['id'] = productId;

          // Find ratings for this product from reservations
          final ratings = <Map<String, dynamic>>[];
          reservationsData.forEach((userId, userReservations) {
            if (userReservations is Map) {
              userReservations.forEach((reservationId, reservation) {
                if (reservation is Map &&
                    reservation['productId'] == productId &&
                    reservation['status'] == 'completed' &&
                    reservation['rating'] != null &&
                    (reservation['rating'] as num) > 0) {
                  ratings.add(Map<String, dynamic>.from(reservation));
                }
              });
            }
          });

          if (ratings.isNotEmpty) {
            final totalRating = ratings.fold<double>(
              0,
              (sum, rating) => sum + (rating['rating'] as num).toDouble(),
            );
            final averageRating = totalRating / ratings.length;
            final ratingCount = ratings.length;

            productsWithRatings.add({
              ...product,
              'averageRating': averageRating,
              'ratingCount': ratingCount,
            });
          }
        });

        // Sort by average rating and take top 4
        productsWithRatings.sort(
          (a, b) => (b['averageRating'] as double).compareTo(
            a['averageRating'] as double,
          ),
        );
        final topProducts = productsWithRatings.take(4).toList();

        if (mounted) {
          setState(() {
            _topProducts = topProducts;
          });
        }
      }
    } catch (e) {
      // Log error for debugging but don't show to user
      debugPrint('Error loading top products: $e');
      // Set empty list to prevent UI errors
      if (mounted) {
        setState(() {
          _topProducts = [];
        });
      }
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _promoController.dispose();
    // Cancel all stream subscriptions to prevent memory leaks
    _promotionsListener?.cancel();
    _servicesListener?.cancel();
    _appointmentsListener?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: buildAppDrawer(context, widget.toggleTheme ?? () {}),
      body: Stack(
        children: [
          ListView(
            children: [
              Container(
                width: double.infinity,
                color: Colors.pink[100],
                padding: EdgeInsets.symmetric(vertical: 8, horizontal: 20),
                child: Column(
                  children: [
                    Image.asset(
                      'assets/bvella_logo.png',
                      height: 230,
                      width: 700,
                    ),
                    SizedBox(height: 2),
                    TextField(
                      decoration: InputDecoration(
                        hintText: "Browse Services",
                        prefixIcon: Icon(Icons.search),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      onChanged: (q) {
                        Navigator.pushNamed(context, '/services', arguments: q);
                      },
                    ),
                    SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _homeButton(
                          Icons.calendar_month,
                          'Appointment',
                          '/appointment',
                        ),
                        _homeButton(Icons.video_call, 'Consult', '/consult'),
                        _homeButton(
                          Icons.medical_services,
                          'Services',
                          '/services',
                        ),
                        _homeButton(
                          Icons.shopping_bag,
                          'Products',
                          '/products',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(height: 20),

              // 🔻 Active Promotions with animation
              Container(
                height: 150,
                margin: EdgeInsets.symmetric(horizontal: 16),
                child: _activePromotions.isEmpty
                    ? _promoPlaceholder("No active promotions")
                    : PageView(
                        controller: _promoController,
                        children: _activePromotions
                            .map((promo) => _buildPromoCard(promo))
                            .toList(),
                      ),
              ),
              SizedBox(height: 20),

              // 🔻 Bvella Skin's Top Picks (Top Rated Services)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Bvella Skin's Top Picks",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.pink[800],
                      ),
                    ),
                    SizedBox(height: 10),
                    _topServices.isEmpty
                        ? Container(
                            height: 120,
                            decoration: BoxDecoration(
                              color: Colors.pink[50],
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: Colors.pink.shade200),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              "No rated services yet",
                              style: TextStyle(
                                color: Colors.pink[700],
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : Row(
                            children: [
                              if (_topServices.isNotEmpty)
                                Expanded(
                                  child: AspectRatio(
                                    aspectRatio: 1,
                                    child: Container(
                                      margin: EdgeInsets.only(right: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.pink[50],
                                        borderRadius: BorderRadius.circular(15),
                                        border: Border.all(
                                          color: Colors.pink.shade200,
                                        ),
                                      ),
                                      child: _buildTopServiceCard(
                                        _topServices[0],
                                        1,
                                      ),
                                    ),
                                  ),
                                ),
                              if (_topServices.length > 1)
                                Expanded(
                                  child: AspectRatio(
                                    aspectRatio: 1,
                                    child: Container(
                                      margin: EdgeInsets.only(left: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.pink[50],
                                        borderRadius: BorderRadius.circular(15),
                                        border: Border.all(
                                          color: Colors.pink.shade200,
                                        ),
                                      ),
                                      child: _buildTopServiceCard(
                                        _topServices[1],
                                        2,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ],
                ),
              ),
              SizedBox(height: 20),

              // 🔻 Top Rated Products (Shopee-style)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "🏆 Top Rated Products",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.pink[800],
                      ),
                    ),
                    SizedBox(height: 10),
                    _topProducts.isEmpty
                        ? Container(
                            height: 80,
                            decoration: BoxDecoration(
                              color: Colors.pink[50],
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: Colors.pink.shade200),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              "No rated products yet",
                              style: TextStyle(
                                color: Colors.pink[700],
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : GridView.builder(
                            shrinkWrap: true,
                            physics: NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  childAspectRatio: 0.75,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                            itemCount: _topProducts.length,
                            itemBuilder: (context, index) {
                              return _buildTopProductCard(
                                _topProducts[index],
                                index + 1,
                              );
                            },
                          ),
                  ],
                ),
              ),
              SizedBox(height: 20),
            ],
          ),
          // Burger button only on home
          Positioned(
            top: 30,
            left: 20,
            child: Builder(
              builder: (context) => IconButton(
                icon: Icon(Icons.menu, size: 30, color: Colors.pink[700]),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _promoPlaceholder(String text) {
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

  Widget _buildPromoCard(Map<String, dynamic> promo) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.pink.shade200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child:
            promo['imageUrl'] != null && promo['imageUrl'].toString().isNotEmpty
            ? LayoutBuilder(
                builder: (context, constraints) {
                  // Get screen width for responsive sizing
                  final screenWidth = MediaQuery.of(context).size.width;
                  final isWideScreen = screenWidth > 600;

                  return Image.network(
                    promo['imageUrl'].toString(),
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
                              promo['title']?.toString() ?? 'Promotion',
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
                      promo['title']?.toString() ?? 'Promotion',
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

  Widget _buildTopServiceCard(Map<String, dynamic> service, int position) {
    final serviceImage =
        service['img']?.toString() ?? service['imageUrl']?.toString();
    final serviceName = service['name']?.toString() ?? 'Service';
    final servicePrice = service['price']?.toString() ?? '0';
    final averageRating = service['averageRating']?.toDouble() ?? 0.0;
    final ratingCount = service['ratingCount']?.toInt() ?? 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: Stack(
        children: [
          // Service Image
          serviceImage != null && serviceImage.isNotEmpty
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    return Image.network(
                      serviceImage,
                      fit: BoxFit.cover,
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
                          child: Icon(
                            Icons.medical_services,
                            color: Colors.pink[400],
                            size: 40,
                          ),
                        );
                      },
                    );
                  },
                )
              : Container(
                  color: Colors.pink[50],
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.medical_services,
                    color: Colors.pink[400],
                    size: 40,
                  ),
                ),

          // Service Info Overlay
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black.withOpacity(0.7)],
                ),
              ),
              padding: EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    serviceName,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.star, color: Colors.yellow, size: 12),
                      SizedBox(width: 2),
                      Text(
                        averageRating.toStringAsFixed(1),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(width: 4),
                      Text(
                        '($ratingCount)',
                        style: TextStyle(color: Colors.white70, fontSize: 9),
                      ),
                    ],
                  ),
                  Text(
                    '₱$servicePrice',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Position Badge
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.pink[700],
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '#$position',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopProductCard(Map<String, dynamic> product, int position) {
    final productImage =
        product['img']?.toString() ?? product['imageUrl']?.toString();
    final productName = product['name']?.toString() ?? 'Product';
    final productPrice = product['price']?.toString() ?? '0';
    final averageRating = product['averageRating']?.toDouble() ?? 0.0;
    final ratingCount = product['ratingCount']?.toInt() ?? 0;

    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(context, '/products');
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
            // Product Image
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
                    child: productImage != null && productImage.isNotEmpty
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
                  // Position Badge
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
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
            // Product Info
            Expanded(
              flex: 2,
              child: Padding(
                padding: EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Product Name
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
                    // Rating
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
                    // Price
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
    );
  }

  Widget _homeButton(IconData icon, String label, String route) => Column(
    children: [
      InkWell(
        onTap: () => Navigator.pushNamed(context, route),
        child: CircleAvatar(
          backgroundColor: Colors.pink[700],
          child: Icon(icon, color: Colors.white),
        ),
      ),
      SizedBox(height: 5),
      Text(label, style: TextStyle(fontSize: 12)),
    ],
  );
}
