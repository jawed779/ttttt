import 'package:flutter/material.dart';
import 'package:network_info_plus/network_info_plus.dart';

import '../../core/widgets.dart';

/// Dashboard. [onNavigate] switches the bottom-navigation tab.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _ip = 'در حال دریافت…';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String text;
    try {
      final ip = await NetworkInfo().getWifiIP();
      text = ip ?? 'Wi-Fi IP در دسترس نیست (به شبکه وصل شوید)';
    } catch (e) {
      text = 'خطا در خواندن IP: $e';
    }
    if (mounted) setState(() => _ip = text);
  }

  Widget _tile(IconData icon, String title, String sub, int tab) => Card(
        child: ListTile(
          leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
          title: Text(title),
          subtitle: Text(sub),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => widget.onNavigate(tab),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const PageTitle('مدیریت و عیب‌یابی شبکه'),
      Card(
        child: ListTile(
          leading: const Icon(Icons.phone_android),
          title: const Text('IP گوشی'),
          subtitle: Text(_ip, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
          trailing: IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ),
      ),
      _tile(Icons.radar, 'کشف دستگاه‌ها', 'اسکن LAN و پورت‌های مدیریتی', 1),
      _tile(Icons.router, 'MikroTik', 'وضعیت روتر، DHCP، کاربران PPP/Hotspot', 2),
      _tile(Icons.hub, 'سوییچ (SNMP)', 'وضعیت پورت، سرعت لینک، جدول MAC', 3),
      _tile(Icons.wifi, 'Access Point (TP-Link)', 'فهرست APها و بررسی دسترسی', 4),
      _tile(Icons.build, 'ابزارها', 'Subnet، تأخیر TCP، DNS', 5),
      const NoteCard('این برنامه فقط برای تجهیزات و شبکه‌هایی است که اجازه مدیریت آن‌ها را دارید.'),
    ]);
  }
}
