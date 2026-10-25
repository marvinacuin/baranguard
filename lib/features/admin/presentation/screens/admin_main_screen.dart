import 'package:flutter/material.dart';

import 'admin_dashboard_screen.dart';
import 'admin_reports_screen.dart';
import 'admin_profile_screen.dart';
import 'admin_map_screen.dart';

class AdminMainScreen extends StatefulWidget {
  const AdminMainScreen({super.key});

  @override
  State<AdminMainScreen> createState() => _AdminMainScreenState();
}

class _AdminMainScreenState extends State<AdminMainScreen> {
  int currentIndex = 0;

  final pages = const [
    AdminDashboardScreen(),
    AdminReportsScreen(),
    AdminMapScreen(),
    AdminProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      body: pages[currentIndex],

      bottomNavigationBar: keyboardVisible
          ? null
          : NavigationBar(
              selectedIndex: currentIndex,

              onDestinationSelected: (index) {
                setState(() {
                  currentIndex = index;
                });
              },

              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: "Home"),

                NavigationDestination(
                  icon: Icon(Icons.list_alt),
                  label: "Reports",
                ),

                NavigationDestination(icon: Icon(Icons.map), label: "Map"),

                NavigationDestination(
                  icon: Icon(Icons.person),
                  label: "Profile",
                ),
              ],
            ),
    );
  }
}
