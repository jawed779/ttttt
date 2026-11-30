import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import 'dhcp_card.dart';
import 'subnet_calc.dart';

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: const [
      PageTitle('ابزارهای شبکه'),
      DhcpCard(),
      _SubnetCard(),
      _LatencyCard(),
      _DnsCard(),
      _LimitsCard(),
    ]);
  }
}

// ───────────────────────── Subnet calculator ─────────────────────────

class _SubnetCard extends StatefulWidget {
  const _SubnetCard();
  @override
  State<_SubnetCard> createState() => _SubnetCardState();
}

class _SubnetCardState extends State<_SubnetCard> {
  final _input = TextEditingController(text: '192.168.1.10/24');
  SubnetInfo? _info;
  String? _error;

  @override
  void initState() {
    super.initState();
    _calc();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _calc() {
    final info = SubnetInfo.parse(_input.text);
    setState(() {
      _info = info;
      _error = info == null ? 'ورودی نامعتبر است. مثال: 192.168.1.10/24 یا 10.0.0.5 255.255.255.0' : null;
    });
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(width: 110, child: Text(label)),
          Expanded(child: Text(value, textDirection: TextDirection.ltr, textAlign: TextAlign.start)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final i = _info;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('ماشین‌حساب Subnet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: LtrTextField(controller: _input, label: 'IP/Prefix', hint: '192.168.1.10/24')),
            const SizedBox(width: 8),
            FilledButton(onPressed: _calc, child: const Text('محاسبه')),
          ]),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent))),
          if (i != null) ...[
            const SizedBox(height: 8),
            _line('Network', '${SubnetInfo.format(i.network)}/${i.prefix}'),
            _line('Netmask', SubnetInfo.format(i.mask)),
            _line('Wildcard', SubnetInfo.format(i.wildcard)),
            _line('Broadcast', SubnetInfo.format(i.broadcast)),
            _line('اولین هاست', SubnetInfo.format(i.firstHost)),
            _line('آخرین هاست', SubnetInfo.format(i.lastHost)),
            _line('هاست قابل‌استفاده', '${i.usableHosts}'),
          ],
        ]),
      ),
    );
  }
}

// ───────────────────────── TCP latency / reachability ─────────────────────────

class _LatencyCard extends StatefulWidget {
  const _LatencyCard();
  @override
  State<_LatencyCard> createState() => _LatencyCardState();
}

class _LatencyCardState extends State<_LatencyCard> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '80');
  bool _busy = false;
  String _result = 'ICMP ping در اندروید بدون دسترسی ویژه ممکن نیست؛ این ابزار با اتصال TCP تأخیر و قطعی را می‌سنجد.';

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      setState(() => _result = 'Host و پورت معتبر وارد کنید.');
      return;
    }
    setState(() {
      _busy = true;
      _result = 'در حال اندازه‌گیری…';
    });
    const attempts = 6;
    final times = <int>[];
    String? lastError;
    for (var i = 0; i < attempts; i++) {
      final sw = Stopwatch()..start();
      try {
        final s = await Socket.connect(host, port, timeout: const Duration(seconds: 2));
        sw.stop();
        s.destroy();
        times.add(sw.elapsedMilliseconds);
      } on SocketException catch (e) {
        lastError = e.message;
      } catch (e) {
        lastError = e.toString();
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (!mounted) return;
    final lost = attempts - times.length;
    var text = 'ارسال: $attempts • دریافت: ${times.length} • قطعی: ${(lost * 100 / attempts).round()}%';
    if (times.isNotEmpty) {
      final avg = times.reduce((a, b) => a + b) / times.length;
      final min = times.reduce((a, b) => a < b ? a : b);
      final max = times.reduce((a, b) => a > b ? a : b);
      text += '\nتأخیر (ms): کمینه $min • میانگین ${avg.toStringAsFixed(1)} • بیشینه $max';
    } else if (lastError != null) {
      text += '\nخطا: $lastError';
    }
    setState(() {
      _result = text;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('تأخیر و قطعی (TCP)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: LtrTextField(controller: _host, label: 'Host / IP', hint: '8.8.8.8', keyboardType: TextInputType.url)),
              const SizedBox(width: 8),
              SizedBox(width: 90, child: LtrTextField(controller: _port, label: 'Port', keyboardType: TextInputType.number)),
            ]),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: _busy ? null : _run, icon: const Icon(Icons.speed), label: const Text('شروع تست')),
            if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
            StatusText(_result),
          ]),
        ),
      );
}

// ───────────────────────── DNS lookup ─────────────────────────

class _DnsCard extends StatefulWidget {
  const _DnsCard();
  @override
  State<_DnsCard> createState() => _DnsCardState();
}

class _DnsCardState extends State<_DnsCard> {
  final _host = TextEditingController();
  bool _busy = false;
  String _result = 'نام دامنه را وارد کنید تا آدرس‌های آن از DNS گوشی پرسیده شود.';

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final host = _host.text.trim();
    if (host.isEmpty) return;
    setState(() {
      _busy = true;
      _result = 'در حال جستجو…';
    });
    try {
      final sw = Stopwatch()..start();
      final list = await InternetAddress.lookup(host).timeout(const Duration(seconds: 5));
      sw.stop();
      if (!mounted) return;
      setState(() => _result = '${list.map((a) => a.address).join('\n')}\n(${sw.elapsedMilliseconds} ms)');
    } catch (e) {
      if (mounted) setState(() => _result = 'پاسخی از DNS دریافت نشد: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('DNS Lookup', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: LtrTextField(controller: _host, label: 'دامنه', hint: 'example.com', keyboardType: TextInputType.url)),
              const SizedBox(width: 8),
              FilledButton(onPressed: _busy ? null : _lookup, child: const Text('جستجو')),
            ]),
            StatusText(_result),
          ]),
        ),
      );
}

// ───────────────────────── honest limitations ─────────────────────────

class _LimitsCard extends StatelessWidget {
  const _LimitsCard();
  @override
  Widget build(BuildContext context) => const Card(
        child: ExpansionTile(
          title: Text('محدودیت‌ها و سازگاری تجهیزات'),
          children: [
            ListTile(dense: true, leading: Icon(Icons.dns), title: Text('کشف DHCP Server غیرمجاز'), subtitle: Text('کارت «تشخیص DHCP غیرمجاز» روی ویندوز/دسکتاپ کار می‌کند. روی اندروید بدون root پورت 68 باز نمی‌شود؛ آنجا از DHCP Alert صفحه‌ی MikroTik استفاده کنید.')),
            ListTile(dense: true, leading: Icon(Icons.copy), title: Text('IP تکراری'), subtitle: Text('تحلیل ARP/Lease در صفحه MikroTik و جدول MAC در صفحه سوییچ کمک می‌کند؛ نتیجه قطعی نیست.')),
            ListTile(dense: true, leading: Icon(Icons.wifi), title: Text('TP-Link / Tenda / Mimosa / Ubiquiti'), subtitle: Text('تغییر SSID، رمز و Kick کلاینت به مدل و Firmware وابسته است و Adapter عمومی ادعا نمی‌شود.')),
            ListTile(dense: true, leading: Icon(Icons.cable), title: Text('Ethernet OTG'), subtitle: Text('اتصال با OTG ممکن است؛ نمایش اطلاعات PHY به سخت‌افزار و Android وابسته است.')),
          ],
        ),
      );
}
