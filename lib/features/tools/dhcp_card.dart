import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import 'dhcp_probe.dart';

/// Rogue-DHCP detector card (active DISCOVER probe).
class DhcpCard extends StatefulWidget {
  const DhcpCard({super.key});
  @override
  State<DhcpCard> createState() => _DhcpCardState();
}

class _DhcpCardState extends State<DhcpCard> {
  final _nic = TextEditingController();
  final _trusted = TextEditingController();
  bool _busy = false;
  String _status = 'یک DHCP Discover ارسال می‌شود (هیچ IP‌ای گرفته نمی‌شود) و پاسخ همه‌ی سرورهای DHCP همین شبکه نمایش داده می‌شود.';
  List<DhcpOffer> _offers = [];

  @override
  void dispose() {
    _nic.dispose();
    _trusted.dispose();
    super.dispose();
  }

  Set<String> get _trustedSet =>
      _trusted.text.split(RegExp(r'[,\s،]+')).where((s) => s.isNotEmpty).toSet();

  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _offers = [];
      _status = 'در حال جستجو (حدود ۶ ثانیه)…';
    });
    try {
      final offers = await DhcpProbe().discover(localIp: _nic.text.trim());
      if (!mounted) return;
      final trusted = _trustedSet;
      final rogue = trusted.isEmpty ? <DhcpOffer>[] : offers.where((o) => !trusted.contains(o.serverId) && !trusted.contains(o.source)).toList();
      setState(() {
        _offers = offers;
        if (offers.isEmpty) {
          _status = 'هیچ پاسخی نیامد. شاید این شبکه DHCP ندارد، کارت شبکه‌ی درست انتخاب نشده، یا فایروال UDP 68 را بسته است.';
        } else if (trusted.isEmpty) {
          _status = '${offers.length} سرور DHCP پاسخ داد.${offers.length > 1 ? ' بیش از یکی است: اگر فقط یکی مجاز است، بقیه غیرمجازند. IP سرور مجاز را در کادر بالا بنویسید.' : ''}';
        } else {
          _status = rogue.isEmpty
              ? 'فقط سرور مجاز پاسخ داد؛ سرور غیرمجازی دیده نشد.'
              : '⚠ ${rogue.length} سرور غیرمجاز پیدا شد!';
        }
      });
    } on SocketException catch (e) {
      if (mounted) {
        setState(() => _status = 'باز کردن پورت UDP 68 ممکن نشد (${e.message}). روی اندروید بدون root معمولاً ممکن نیست؛ روی ویندوز برنامه را با Run as administrator اجرا کنید و IP کارت شبکه را وارد کنید.');
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'خطا: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trusted = _trustedSet;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('تشخیص DHCP غیرمجاز (Rogue DHCP)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          LtrTextField(controller: _nic, label: 'IP کارت شبکه (اختیاری)', hint: '192.168.1.50', keyboardType: TextInputType.url),
          const SizedBox(height: 8),
          LtrTextField(controller: _trusted, label: 'IP سرور(های) DHCP مجاز (با کاما)', hint: '192.168.1.1'),
          const SizedBox(height: 8),
          FilledButton.icon(onPressed: _busy ? null : _scan, icon: const Icon(Icons.search), label: const Text('جستجوی سرورهای DHCP')),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
          StatusText(_status),
          for (final o in _offers)
            Builder(builder: (context) {
              final bad = trusted.isNotEmpty && !trusted.contains(o.serverId) && !trusted.contains(o.source);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(bad ? Icons.gpp_bad : Icons.dns, color: bad ? Colors.redAccent : Colors.green),
                title: Text('${o.serverId}${bad ? '  — غیرمجاز' : ''}', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                subtitle: Text('IP پیشنهادی: ${o.offeredIp} • Mask: ${o.mask ?? '-'}\nGateway: ${o.router ?? '-'} • DNS: ${o.dns.isEmpty ? '-' : o.dns.join(', ')}${o.leaseSeconds == null ? '' : ' • Lease: ${o.leaseSeconds}s'}'),
                isThreeLine: true,
              );
            }),
        ]),
      ),
    );
  }
}
