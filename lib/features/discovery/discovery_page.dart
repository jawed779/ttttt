import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:network_info_plus/network_info_plus.dart';

import '../../core/widgets.dart';
import '../../models/network_device.dart';
import 'lan_scanner.dart';

class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({super.key});
  @override
  State<DiscoveryPage> createState() => _DiscoveryPageState();
}

class _DiscoveryPageState extends State<DiscoveryPage> {
  final _prefix = TextEditingController();
  final _scanner = LanScanner();
  List<NetworkDevice> _found = [];
  bool _busy = false;
  int _done = 0;
  String _status = 'سه بخش اول Subnet را وارد کنید یا از IP وای‌فای استفاده کنید.';

  @override
  void initState() {
    super.initState();
    _detectPrefix();
  }

  Future<void> _detectPrefix() async {
    try {
      final ip = await NetworkInfo().getWifiIP();
      final parts = ip?.split('.') ?? const <String>[];
      if (parts.length == 4 && mounted) {
        setState(() => _prefix.text = parts.take(3).join('.'));
      }
    } catch (_) {
      // Wi-Fi IP not available (Ethernet/OTG, permissions…): user types it.
    }
  }

  bool _validPrefix(String s) {
    final parts = s.split('.');
    if (parts.length != 3) return false;
    return parts.every((p) {
      final n = int.tryParse(p);
      return n != null && n >= 0 && n <= 255 && p == n.toString();
    });
  }

  Future<void> _scan() async {
    final prefix = _prefix.text.trim();
    if (!_validPrefix(prefix)) {
      setState(() => _status = 'فرمت نادرست است؛ مثال: 192.168.1');
      return;
    }
    setState(() {
      _busy = true;
      _found = [];
      _done = 0;
      _status = 'اسکن در حال اجراست…';
    });
    try {
      final result = await _scanner.scanSubnet(prefix, onProgress: (done, total) {
        if (mounted) setState(() => _done = done);
      });
      if (!mounted) return;
      setState(() {
        _found = result;
        _status = _done < 254
            ? 'اسکن متوقف شد؛ ${result.length} میزبان تا اینجا پیدا شد.'
            : 'تمام شد؛ ${result.length} میزبان پاسخ‌گو.';
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'خطا: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyAll() async {
    final text = _found.map((d) => '${d.ip}\t${d.likelyType}\t${d.openPorts.join(',')}').join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _status = 'فهرست در کلیپ‌بورد کپی شد.');
  }

  @override
  void dispose() {
    _scanner.cancel();
    _prefix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      const PageTitle('کشف شبکه (LAN Discovery)'),
      LtrTextField(controller: _prefix, label: 'سه بخش اول Subnet', hint: '192.168.1', keyboardType: TextInputType.number),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.radar),
            label: Text(_busy ? 'اسکن $_done / 254' : 'شروع اسکن'),
          ),
        ),
        if (_busy) ...[
          const SizedBox(width: 8),
          OutlinedButton(onPressed: _scanner.cancel, child: const Text('توقف')),
        ],
        if (!_busy && _found.isNotEmpty) ...[
          const SizedBox(width: 8),
          OutlinedButton.icon(onPressed: _copyAll, icon: const Icon(Icons.copy), label: const Text('کپی')),
        ],
      ]),
      if (_busy) Padding(padding: const EdgeInsets.only(top: 8), child: LinearProgressIndicator(value: _done / 254)),
      StatusText(_status),
      ..._found.map((d) => Card(
            child: ListTile(
              leading: Icon(d.openPorts.contains(8291) || d.openPorts.contains(8728) || d.openPorts.contains(8729)
                  ? Icons.router
                  : Icons.devices),
              title: Text(d.ip, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
              subtitle: Text('${d.likelyType}\nپورت‌های باز: ${d.portSummary}'),
              isThreeLine: true,
              onLongPress: () => Clipboard.setData(ClipboardData(text: d.ip)),
            ),
          )),
      if (_found.isEmpty && !_busy)
        const NoteCard('هر میزبانی که حداقل یکی از پورت‌های رایج مدیریتی را باز کند، یا اتصال را فعالانه رد کند (RST)، پیدا می‌شود. دستگاهی که همه بسته‌ها را بی‌صدا دور بریزد دیده نمی‌شود. برای مشاهده IP هر دستگاه، نگه‌داشتن طولانی روی آن را کپی می‌کند.'),
    ]);
  }
}
