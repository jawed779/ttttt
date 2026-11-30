import 'package:flutter/material.dart';

import 'core/app_theme.dart';
import 'features/access_points/tplink_ap_page.dart';
import 'features/dashboard/home_page.dart';
import 'features/discovery/discovery_page.dart';
import 'features/mikrotik/mikrotik_page.dart';
import 'features/snmp/switch_snmp_page.dart';
import 'features/tools/tools_page.dart';

void main() => runApp(const NetFixApp());

class NetFixApp extends StatelessWidget {
  const NetFixApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NetFix Pro',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        // The UI is Persian/Dari: force right-to-left layout.
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const Shell(),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  void _go(int index) => setState(() => _tab = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('NetFix Pro')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900), // readable on desktop
            child: IndexedStack(index: _tab, children: [
          HomePage(onNavigate: _go),
          const DiscoveryPage(),
          const MikroTikPage(),
          const SwitchSnmpPage(),
          const TpLinkApPage(),
          const ToolsPage(),
            ]),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'خانه'),
          NavigationDestination(icon: Icon(Icons.radar), label: 'کشف شبکه'),
          NavigationDestination(icon: Icon(Icons.router), label: 'میکروتیک'),
          NavigationDestination(icon: Icon(Icons.hub), label: 'سوییچ'),
          NavigationDestination(icon: Icon(Icons.wifi), label: 'AP'),
          NavigationDestination(icon: Icon(Icons.build), label: 'ابزارها'),
        ],
      ),
    );
  }
}
