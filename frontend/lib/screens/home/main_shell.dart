import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/lang.dart';
import '../../services/consultation_repository.dart';
import '../../widgets/motion.dart';

/// Bottom navigation bar shared by the 4 main tabs.
/// The chosen tab's icon bounces, and the bell rings when a new notification arrives.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _rings = 0;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = LiveEvents.instance.events.listen((e) {
      if (e['type'] == 'notification' && mounted) setState(() => _rings++);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.navigationShell;
    // Hide the tabs while typing so the keyboard leaves enough room on small phones.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: TabFade(index: shell.currentIndex, child: shell),
      bottomNavigationBar: typing ? null : NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (index) {
          HapticFeedback.selectionClick();
          shell.goBranch(index, initialLocation: index == shell.currentIndex);
        },
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const BounceIn(child: Icon(Icons.home)),
              label: tr('Home')),
          NavigationDestination(
              icon: const Icon(Icons.folder_outlined),
              selectedIcon: const BounceIn(child: Icon(Icons.folder)),
              label: tr('Records')),
          NavigationDestination(
              icon: RingOnChange(signal: _rings, child: const Icon(Icons.notifications_outlined)),
              selectedIcon: const BounceIn(child: Icon(Icons.notifications)),
              label: tr('Alerts')),
          NavigationDestination(
              icon: const Icon(Icons.person_outline),
              selectedIcon: const BounceIn(child: Icon(Icons.person)),
              label: tr('Profile')),
        ],
      ),
    );
  }
}
