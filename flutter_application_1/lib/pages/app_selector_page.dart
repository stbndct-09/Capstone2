import 'dart:math';

import 'package:flutter/material.dart';

class AppSelectorPage extends StatelessWidget {
  const AppSelectorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final screenWidth = mq.size.width;
    final cardMaxWidth = min(screenWidth * 0.95, 900.0);
    final isNarrow = screenWidth < 420;

    return Scaffold(
      backgroundColor: const Color(0xFFFDE7EF),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: cardMaxWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Greeting Section
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.pink.shade200,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(32),
                        topRight: Radius.circular(32),
                        bottomLeft: Radius.circular(40),
                        bottomRight: Radius.circular(40),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.pink.shade100.withOpacity(0.18),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 20 : 32,
                      vertical: isNarrow ? 32 : 40,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.spa,
                              size: isNarrow ? 44 : 60,
                              color: Colors.pink.shade400,
                            ),
                            const SizedBox(width: 16),
                            Text(
                              'Hello!',
                              style: TextStyle(
                                fontSize: isNarrow ? 28 : 36,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                fontFamily: 'Poppins',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Welcome to Bvella Skin App',
                          style: TextStyle(
                            fontSize: isNarrow ? 15 : 18,
                            color: Colors.white.withOpacity(0.92),
                            fontFamily: 'Poppins',
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Main Card Section
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 0),
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 18 : 28,
                      vertical: isNarrow ? 22 : 32,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.pink.shade100.withOpacity(0.12),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Choose your access type',
                          style: TextStyle(
                            fontSize: isNarrow ? 18 : 22,
                            fontWeight: FontWeight.w700,
                            color: Colors.pink.shade400,
                            fontFamily: 'Poppins',
                          ),
                        ),
                        const SizedBox(height: 18),
                        // ...existing access buttons...
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final btnHeight = isNarrow ? 78.0 : 92.0;
                            final spacing = isNarrow ? 14.0 : 20.0;
                            return Column(
                              children: [
                                // Customer Button
                                SizedBox(
                                  width: double.infinity,
                                  height: btnHeight,
                                  child: ElevatedButton(
                                    onPressed: () =>
                                        Navigator.pushReplacementNamed(
                                          context,
                                          '/login',
                                        ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFF43F7E),
                                      foregroundColor: Colors.white,
                                      elevation: 10,
                                      shadowColor: Colors.pink.shade200,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 8,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        // Icon circle
                                        Container(
                                          width: btnHeight * 0.6,
                                          height: btnHeight * 0.6,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withOpacity(
                                              0.22,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.person,
                                            color: Color(0xFFF43F7E),
                                            size: 28,
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Customer',
                                                style: TextStyle(
                                                  fontSize: isNarrow ? 17 : 22,
                                                  fontWeight: FontWeight.w800,
                                                  fontFamily: 'Poppins',
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Book appointments & browse services',
                                                style: TextStyle(
                                                  fontSize: isNarrow ? 12 : 15,
                                                  color: Colors.white
                                                      .withOpacity(0.92),
                                                  fontFamily: 'Poppins',
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Icon(
                                          Icons.arrow_forward_ios,
                                          size: isNarrow ? 16 : 20,
                                          color: Colors.white.withOpacity(0.9),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                SizedBox(height: spacing),

                                // Therapist Button
                                SizedBox(
                                  width: double.infinity,
                                  height: btnHeight,
                                  child: ElevatedButton(
                                    onPressed: () => Navigator.pushNamed(
                                      context,
                                      '/therapist-login',
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.pink.shade300,
                                      foregroundColor: Colors.white,
                                      elevation: 10,
                                      shadowColor: Colors.pink.shade200,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 8,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: btnHeight * 0.6,
                                          height: btnHeight * 0.6,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withOpacity(
                                              0.18,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.local_hospital,
                                            color: Color(0xFFF43F7E),
                                            size: 26,
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Therapist',
                                                style: TextStyle(
                                                  fontSize: isNarrow ? 17 : 22,
                                                  fontWeight: FontWeight.w800,
                                                  fontFamily: 'Poppins',
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Manage appointments & patient care',
                                                style: TextStyle(
                                                  fontSize: isNarrow ? 12 : 15,
                                                  color: Colors.white
                                                      .withOpacity(0.95),
                                                  fontFamily: 'Poppins',
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Icon(
                                          Icons.arrow_forward_ios,
                                          size: isNarrow ? 16 : 20,
                                          color: Colors.white.withOpacity(0.9),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Version Info (muted)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.shade200,
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      'Unified App v1.0.0',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey[500],
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
