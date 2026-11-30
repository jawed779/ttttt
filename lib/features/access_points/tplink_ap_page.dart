import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class TpLinkAp {
  TpLinkAp({required this.id, required this.name, required this.ip, required this.model, required this.username, this.https = false});
  final String id, name, ip, model, username;
  final bool https;
  String get url => '${https ? 'https' : 'http'}://$ip/';
  Map<String, dynamic> toJson() => {'id':id,'name':name,'ip':ip,'model':model,'username':username,'https':https};
  factory TpLinkAp.fromJson(Map<String,dynamic> j) => TpLinkAp(id:j['id'],name:j['name'],ip:j['ip'],model:j['model'],username:j['username'] ?? 'admin',https:j['https'] == true);
}

class TpLinkApPage extends StatefulWidget {
  const TpLinkApPage({super.key});
  @override State<TpLinkApPage> createState() => _TpLinkApPageState();
}

class _TpLinkApPageState extends State<TpLinkApPage> {
  static const _vault = FlutterSecureStorage();
  static const _inventoryKey = 'tplink_ap_inventory_v1';
  final List<TpLinkAp> _aps = [];
  final Set<String> _selected = {};
  final Map<String,String> _states = {};
  bool _busy = false;
  String _status = 'برای شروع، Access Pointهای تحت مدیریت خود را ثبت کنید.';

  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_inventoryKey);
    if (raw != null) {
      try { _aps.addAll((jsonDecode(raw) as List).map((e)=>TpLinkAp.fromJson(Map<String,dynamic>.from(e)))); }
      catch (_) { _status = 'فهرست ذخیره‌شده قابل خواندن نیست؛ دستگاه‌ها را دوباره ثبت کنید.'; }
    }
    if (mounted) setState((){});
  }
  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_inventoryKey,jsonEncode(_aps.map((e)=>e.toJson()).toList()));
  }
  Future<void> _addOrEdit({TpLinkAp? old}) async {
    final name=TextEditingController(text:old?.name ?? '');
    final ip=TextEditingController(text:old?.ip ?? '');
    final user=TextEditingController(text:old?.username ?? 'admin');
    final pass=TextEditingController();
    String model=old?.model ?? 'EAP225-Outdoor';
    bool https=old?.https ?? false;
    final result=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:Text(old==null?'ثبت Access Point':'ویرایش Access Point'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'نام دستگاه')),
        TextField(controller:ip,keyboardType:TextInputType.url,textDirection:TextDirection.ltr,decoration:const InputDecoration(labelText:'IP یا Host')),
        DropdownButtonFormField<String>(value:model,decoration:const InputDecoration(labelText:'مدل'),items:const [
          DropdownMenuItem(value:'EAP225-Outdoor',child:Text('EAP225-Outdoor')),
          DropdownMenuItem(value:'TL-WA901ND',child:Text('TL-WA901ND')),
          DropdownMenuItem(value:'Archer C5',child:Text('Archer C5')),
        ],onChanged:(v){if(v!=null)local(()=>model=v);}),
        TextField(controller:user,textDirection:TextDirection.ltr,decoration:const InputDecoration(labelText:'نام کاربری پنل')),
        TextField(controller:pass,obscureText:true,textDirection:TextDirection.ltr,decoration:InputDecoration(labelText:old==null?'رمز پنل':'رمز جدید (خالی = بدون تغییر)')),
        SwitchListTile(value:https,onChanged:(v)=>local(()=>https=v),title:const Text('استفاده از HTTPS')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))],
    )));
    if(result==true){
      final host=ip.text.trim();
      if(name.text.trim().isEmpty || !RegExp(r'^[a-zA-Z0-9.-]+$').hasMatch(host)) {
        _toast('نام و IP/Host معتبر وارد کنید.');
      } else {
        final id=old?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
        final item=TpLinkAp(id:id,name:name.text.trim(),ip:host,model:model,username:user.text.trim(),https:https);
        final idx=_aps.indexWhere((e)=>e.id==id);
        if(idx<0){_aps.add(item);}else{_aps[idx]=item;}
        if(pass.text.isNotEmpty) await _vault.write(key:'tplink_ap_pass_$id',value:pass.text);
        await _persist();
        if(mounted)setState(()=>_status='اطلاعات ${item.name} ذخیره شد.');
      }
    }
    // Dialog controllers are intentionally not disposed: the dialog's exit animation may still use them.
  }
  void _toast(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> _probeSelected() async {
    final targets=_aps.where((e)=>_selected.contains(e.id)).toList();
    if(targets.isEmpty){_toast('حداقل یک AP را انتخاب کنید.');return;}
    setState(()=>_busy=true);
    await Future.wait(targets.map((ap)async{
      String result='بدون پاسخ';
      try {
        final socket=await Socket.connect(ap.ip,ap.https?443:80,timeout:const Duration(seconds:3));
        socket.destroy(); result='پورت مدیریت پاسخ می‌دهد';
      } on SocketException { result='پورت مدیریت در دسترس نیست'; }
      catch(e){result='خطا: $e';}
      _states[ap.id]=result;
      if(mounted)setState((){});
    }));
    if(mounted)setState((){_busy=false;_status='بررسی ${targets.length} دستگاه تمام شد. پاسخ پورت به معنی ورود موفق یا شناسایی کاربران نیست.';});
  }
  Future<void> _openPanel(TpLinkAp ap) async {
    try {
      final ok=await launchUrl(Uri.parse(ap.url),mode:LaunchMode.externalApplication);
      if(!ok) _toast('بازکردن پنل ${ap.name} ناموفق بود.');
    } catch(_) { _toast('مرورگری برای بازکردن پنل ${ap.name} پیدا نشد.'); }
  }
  Future<void> _bulkDisconnectInfo() async {
    final chosen=_aps.where((e)=>_selected.contains(e.id)).toList();
    if(chosen.isEmpty){_toast('ابتدا APها را انتخاب کنید.');return;}
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('قطع کاربران APهای انتخاب‌شده'),
      content:Text('تعداد دستگاه‌های انتخاب‌شده: ${chosen.length}\n\nدر این سه مدل، روش محلی و مستندِ یکسانی برای اخراج همه کلاینت‌ها از پنل مستقل وجود ندارد. پورت باز یا داشتن رمز پنل به‌تنهایی اجازه اجرای امن فرمان Kick را ثابت نمی‌کند.\n\nبرای جلوگیری از ارسال فرمان اشتباه، عملیات قطع هنوز برای این Adapterها فعال نشده است. برای EAP225-Outdoor باید روش مدیریت/نسخه Firmware و امکان استفاده از Omada Controller مشخص شود؛ TL-WA901ND و Archer C5 نیز به نسخه سخت‌افزار و Firmware وابسته‌اند.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن')),FilledButton(onPressed:(){Navigator.pop(ctx);if(chosen.isNotEmpty)_openPanel(chosen.first);},child:const Text('بازکردن پنل اولین AP'))],
    ));
  }
  Future<void> _delete(TpLinkAp ap) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف دستگاه'),content:Text('دستگاه ${ap.name} از فهرست حذف شود؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]))??false;
    if(!ok)return;
    _aps.removeWhere((e)=>e.id==ap.id);_selected.remove(ap.id);_states.remove(ap.id);
    await _vault.delete(key:'tplink_ap_pass_${ap.id}');await _persist();if(mounted)setState(()=>_status='دستگاه حذف شد.');
  }
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
    const Text('مدیریت گروهی TP-Link',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    const SizedBox(height:6),const Text('ثبت مستقل APها، نگهداری امن رمز پنل و بررسی دسترسی مدیریتی.'),
    const SizedBox(height:12),
    Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('دستگاه‌ها: ${_aps.length}  |  انتخاب‌شده: ${_selected.length}',style:const TextStyle(fontWeight:FontWeight.bold)),
      const SizedBox(height:8),Wrap(spacing:8,runSpacing:8,children:[
        FilledButton.icon(onPressed:()=>_addOrEdit(),icon:const Icon(Icons.add),label:const Text('افزودن AP')),
        OutlinedButton.icon(onPressed:_aps.isEmpty?null:()=>setState((){if(_selected.length==_aps.length){_selected.clear();}else{_selected..clear()..addAll(_aps.map((e)=>e.id));}}),icon:const Icon(Icons.select_all),label:const Text('انتخاب همه')),
        OutlinedButton.icon(onPressed:_busy?null:_probeSelected,icon:const Icon(Icons.network_check),label:const Text('بررسی APهای انتخابی')),
        OutlinedButton.icon(onPressed:_busy?null:_bulkDisconnectInfo,icon:const Icon(Icons.person_off),label:const Text('قطع کاربران گروهی')),
      ]),if(_busy)const LinearProgressIndicator(),Text(_status,style:Theme.of(context).textTheme.bodySmall),
    ]))),
    if(_aps.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(18),child:Text('هنوز Access Point ثبت نشده است.'))),
    ..._aps.map((ap)=>Card(child:CheckboxListTile(value:_selected.contains(ap.id),onChanged:(v)=>setState((){if(v==true){_selected.add(ap.id);}else{_selected.remove(ap.id);}}),title:Text(ap.name),subtitle:Text('${ap.model} • ${ap.ip}\n${_states[ap.id]??'هنوز بررسی نشده'}'),secondary:PopupMenuButton<String>(onSelected:(v){if(v=='edit')_addOrEdit(old:ap);if(v=='open')_openPanel(ap);if(v=='delete')_delete(ap);},itemBuilder:(_)=>const [PopupMenuItem(value:'open',child:Text('بازکردن پنل')),PopupMenuItem(value:'edit',child:Text('ویرایش')),PopupMenuItem(value:'delete',child:Text('حذف'))])))),
    const SizedBox(height:12),
    const Card(child:Padding(padding:EdgeInsets.all(12),child:Text('امنیت: رمز پنل هر AP در Android Keystore از طریق Secure Storage نگهداری می‌شود؛ رمز در فهرست عادی ذخیره نمی‌شود. این نسخه هنوز فرمان Kick/Deauthenticate را اجرا نمی‌کند و بررسی پورت فقط دسترسی TCP را نشان می‌دهد.'))),
  ]);
}
