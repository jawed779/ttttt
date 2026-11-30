# NetFix Pro — نسخه ۰.۲.۰ (بازبینی‌شده)

ابزار عیب‌یابی شبکه ISP برای اندروید (Flutter) با رابط دری/فارسی (راست‌به‌چپ).

## ساخت APK و EXE با GitHub (روش پیشنهادی)
1. یک مخزن (repo) در GitHub بسازید و **محتوای پوشه `netfix_pro`** را در ریشه‌ی آن آپلود کنید (پوشه‌ی مخفی `.github` هم باید باشد).
2. تب **Actions ← Build APK + EXE ← Run workflow** را بزنید. هر دو (APK و EXE) هم‌زمان ساخته می‌شوند.
3. بعد از ~۸–۱۰ دقیقه در پایین صفحه‌ی همان اجرا، بخش **Artifacts**:
   - `netfix-pro-apk` ← `netfix-pro.apk` (نصب روی اندروید)
   - `netfix-pro-windows` ← `netfix-pro-windows.zip` (استخراج کنید و `netfix_pro.exe` را اجرا کنید؛ فقط exe را جدا کپی نکنید، به فایل‌های کنارش نیاز دارد)
4. اختیاری: اگر تگ بزنید (مثلاً `v0.3.0`)، فایل‌ها خودکار در بخش **Releases** مخزن هم قرار می‌گیرند.

## ساخت APK

### روش ۱ — GitHub Actions (بدون نصب هیچ چیز)
1. یک مخزن (repo) خصوصی در GitHub بسازید و **محتوای پوشه `netfix_pro`** را در ریشه‌ی آن آپلود کنید (پوشه‌ی `.github` هم باید باشد).
2. تب **Actions ← Build APK ← Run workflow** را بزنید.
3. بعد از ~۵–۸ دقیقه، از بخش **Artifacts** فایل `netfix-pro-apk` (حاوی `app-release.apk`) را دانلود کنید.

### روش ۲ — Windows
Flutter SDK + Android Studio (با Command-line Tools) نصب کنید، سپس `build_apk_windows.bat` را اجرا کنید.
خروجی: `build\app\outputs\flutter-apk\app-release.apk`

> پوشه‌ی `android/` عمداً در پروژه نیست؛ اسکریپت‌ها با `flutter create` آن را تولید و سپس `android_overrides/AndroidManifest.xml` را روی آن کپی می‌کنند.
> APK با کلید debug امضا می‌شود (برای نصب مستقیم روی گوشی کافی است؛ برای انتشار در فروشگاه کلید release بسازید).

## تغییرات نسخه ۰.۲.۰
### باگ‌های رفع‌شده
- **SNMP**: Listen دوباره روی RawDatagramSocket خطای `Stream already listened` می‌داد و فقط یک ردیف خوانده می‌شد؛ اکنون یک Listener واحد + Retry + تطبیق request-id. پایان MIB در v1 (`noSuchName`) درست مدیریت می‌شود.
- **RouterOS API**: بعد از `!trap` پیام `!done` خوانده نمی‌شد و پروتکل از هم‌گام می‌افتاد (مثلاً نبودن بسته Hotspot کل «بروزرسانی» را خراب می‌کرد). اکنون همیشه تا `!done` خوانده می‌شود، فرمان‌ها صف‌بندی می‌شوند و بخشی که روتر نپذیرد فقط همان بخش را خالی می‌کند.
- **تغییر رمز**: `*current` در API معتبر نبود؛ اکنون کاربر با نام پیدا می‌شود و خطای روتر نمایش داده می‌شود.
- **اتصال TLS**: روتر با گواهی self-signed (حالت رایج) هرگز وصل نمی‌شد؛ اکنون گزینه‌ی پذیرش گواهی، انتخاب پورت و حالت بدون TLS (8728) وجود دارد.
- فعال/غیرفعال‌کردن DHCP Server با `set disabled=` (روش مطمئن در API).
- `dispose` کنترلرهای Dialog که در زمان انیمیشن خطای «used after dispose» می‌داد.
- حذف پروفایل روتر دیگر رمز APهای TP-Link را پاک نمی‌کند.
- اسکنر LAN: میزبانی که اتصال را فعالانه رد کند (RST) هم «فعال» حساب می‌شود؛ Worker-pool به‌جای Batch؛ دکمه‌ی توقف.
- Manifest: مجوزهای اضافه (`NEARBY_WIFI_DEVICES`, `CHANGE_WIFI_STATE`) و `usesCleartextTraffic` حذف، `<queries>` برای باز کردن پنل AP اضافه شد.
- کدِ مرده (`home_page.dart` قدیمی، `app_theme.dart` ناسازگار) و وابستگی بلااستفاده (`permission_handler`, `cupertino_icons`) حذف؛ `main.dart` که در چند خط فشرده شده بود به فایل‌های خوانا شکسته شد.

### امکانات جدید
- RTL کامل، ناوبری از صفحه‌ی خانه.
- MikroTik: نرخ لینک پورت‌های Ethernet، قطع اتصال تک‌تک کاربران PPP/Hotspot، خلاصه‌ی منابع (CPU/RAM/نسخه)، تحلیل تعارض IP (ARP × DHCP Lease)، پروفایل شامل پورت/TLS.
- SNMP: انتخاب v1/v2c، نام/توضیح دستگاه، پشتیبانی Q-BRIDGE (سوییچ‌های VLAN‌دار)، جستجو و کپی جدول MAC.
- ابزارها: ماشین‌حساب Subnet، تست تأخیر/قطعی TCP، DNS Lookup.
- AP: انتخاب همه، بررسی موازی.

## نسخه‌ی کامپیوتر (Windows)
همین کد بدون تغییر روی ویندوز هم ساخته می‌شود: در GitHub بخش **Actions ← Build Windows ← Run workflow**، بعد `netfix-pro-windows.zip` را دانلود و استخراج کنید و `netfix_pro.exe` را (ترجیحاً با Run as administrator) اجرا کنید.
- **تشخیص DHCP غیرمجاز** (کارت اول در «ابزارها») فقط روی دسکتاپ کار می‌کند: یک DHCP Discover می‌فرستد (IP نمی‌گیرد) و همه‌ی سرورهای پاسخ‌دهنده را نشان می‌دهد؛ IP سرور مجاز را بنویسید تا بقیه «غیرمجاز» علامت بخورند. در ویندوز اگر پورت 68 مشغول بود، IP کارت شبکه را در کادر بنویسید. تست روی دستگاه واقعی انجام نشده است.

## وضعیت تست (صادقانه)
این نسخه در محیطی بازنویسی شد که Flutter/Android SDK نداشت؛ **کامپایل و تست روی گوشی انجام نشده است**. مرحله‌ی `flutter analyze` در workflow هشدارها را نشان می‌دهد. قبل از استفاده‌ی عملیاتی روی تجهیزات آزمایشی تست کنید.

---
## اتصال MikroTik
- در RouterOS یک کاربر اختصاصی با دسترسی محدود بسازید.
- API-SSL را فعال کنید و پورت 8729 را فقط برای شبکه مدیریتی مجاز کنید.
- گواهی TLS معتبر تنظیم کنید؛ در شبکه عملیاتی از TLS با اعتبارسنجی گواهی استفاده شود.
- نسخه فعلی برای TLS به پورت 8729 وصل می‌شود. اگر گواهی self-signed دارید، اعتبارسنجی TLS باید در نسخه production به‌شکل امن مدیریت شود.

## محدودیت‌های صادقانه نسخه MVP
- LAN discovery با TCP probe است؛ دستگاه‌های خاموش یا دارای پورت بسته ممکن است دیده نشوند.
- کشف عمومی DHCP Offer، ARP conflict قطعی و MAC table سوییچ هنوز پیاده‌سازی نشده‌اند.
- تغییر SSID/DHCP و factory reset برای TP-Link/Tenda/Mimosa/Ubiquiti به adapter اختصاصی مدل/firmware نیاز دارد.
- نمایش نرخ لینک فیزیکی به اطلاعات پشتیبانی‌شده RouterOS یا SNMP وابسته است.
- قبل از استفاده عملیاتی، روی تجهیزات آزمایشی تست شود.


## مرحله دوم — Router-side AP / DHCP Visibility
این نسخه گسترش‌یافته از RouterOS API موارد زیر را می‌خواند:
- `/ip/arp/print`: جدول IP/MAC که خود روتر آموخته است.
- `/ip/dhcp-server/lease/print`: فهرست DHCP leaseها.
- `/ip/dhcp-server/alert/print`: تنظیمات DHCP Alert.
- امکان افزودن DHCP Alert روی اینترفیس انتخابی روتر (نیازمند دسترسی Write).

### نکات مهم
- DHCP Alert در RouterOS یک قابلیت سمت روتر برای تشخیص DHCP serverهای غیرمجاز است؛ این با DHCP Snooping در سوییچ متفاوت است.
- جدول ARP فقط همسایه‌هایی را نشان می‌دهد که روتر درباره آن‌ها اطلاعات دارد؛ تضمین نمی‌کند تمام APهای لایه ۲ کشف شوند.
- اگر چند دستگاه IP یکسان داشته باشند، جدول ARP ممکن است MAC جابه‌جا شونده یا ناقص نشان دهد. برای تشخیص بهتر، باید MAC address-table سوییچ مدیریت‌شده نیز خوانده شود.
- اجرای DHCP Alert تغییر پیکربندی است؛ فقط روی اینترفیس درست و شبکه تحت مدیریت خود فعال کنید.

## مرحله سوم: مدیریت سوییچ با SNMP
- صفحه جدید «سوییچ SNMP» برای خواندن وضعیت پورت‌ها، سرعت گزارش‌شده توسط SNMP و Bridge Forwarding Database (MAC table).
- پیاده‌سازی فعلی SNMP v1/v2c Read-only و GETNEXT walk است؛ SNMPv3 و OIDهای اختصاصی برندها در مراحل بعدی می‌آیند.
- در شبکه واقعی Community پیش‌فرض را تغییر دهید، دسترسی را Read-only و به IP مدیریت محدود کنید؛ v1/v2c رمزنگاری ندارد.
- خروجی MAC table بسته به مدل سوییچ و فعال بودن Bridge MIB متفاوت است. سرعت گزارش‌شده از IF-MIB ممکن است در بعضی مدل‌ها محدود یا ناموجود باشد.


## مرحله چهارم — قطع اتصال کاربران (Deauthentication / Disconnect)
- نمایش نشست‌های فعال PPP/PPPoE و MikroTik Hotspot.
- قطع نشست انتخابی در API layer و قطع گروهی تمام نشست‌های فعال PPP و/یا Hotspot.
- پیش از عملیات گروهی، تعداد نشست‌ها نمایش داده می‌شود و تأیید صریح اپراتور لازم است.
- این عملیات فقط نشست‌های فعال PPP/PPPoE و Hotspot را قطع می‌کند؛ به معنی قطع کلاینت‌های Wi-Fi روی هر Access Point یا قطع کاربران متصل به سوییچ نیست.
- کاربران PPP/Hotspot ممکن است با تنظیمات کلاینت، دوباره خودکار متصل شوند. برای جلوگیری از اتصال مجدد باید سرویس/اکانت/دسترسی آن‌ها جداگانه مدیریت شود.
- برای این عملیات از حساب RouterOS با مجوز مناسب (write روی PPP و Hotspot) استفاده کنید؛ دسترسی مدیریتی کامل را به‌صورت عمومی فعال نکنید.


## Stage 5 — Saved Router Profile & One-tap Deauthentication
- Router API host, username and password can be saved using Android secure storage (`flutter_secure_storage`).
- Deauthentication establishes a fresh RouterOS API-SSL connection from the saved profile when no live API session exists. It does not require the operator to be logged into Winbox or WebFig.
- The app refreshes active PPP/PPPoE and Hotspot sessions before confirmation and removing selected sessions.
- The phone must still have network reachability to the router API-SSL port (8729), and the saved RouterOS account must have suitable read/write permissions. This cannot work while the router is unreachable or the app is force-stopped.
- Use a dedicated least-privilege RouterOS account, restrict API-SSL to the phone/management subnet, and do not expose port 8729 to the public Internet.

## Stage 6 — TP-Link Multi-AP Inventory (independent web panels)
- Added an inventory page for EAP225-Outdoor, TL-WA901ND and Archer C5 devices, with per-device name, address, model, username and HTTPS preference.
- AP passwords are stored separately in Android secure storage; the ordinary inventory contains no password fields.
- Operators can select multiple APs, test whether the configured management TCP port is reachable, and open an individual device's web panel.
- A bulk disconnect action is surfaced with an explicit compatibility notice, but it does not send a fabricated Kick/Deauthentication request. Independent TP-Link firmware web interfaces differ, and a listening HTTP/HTTPS port does not establish an authenticated management API or a supported client-disconnect endpoint.
- EAP225-Outdoor may be managed in standalone mode or by Omada Controller depending on firmware/configuration. A real group-kick adapter requires the exact hardware revision, firmware build, and confirmed supported management interface. TL-WA901ND and Archer C5 likewise vary by hardware revision/firmware.
- No APK compilation or physical-device testing was possible in this environment. Run `flutter pub get`, `flutter analyze`, and test against a lab AP before operational deployment.

## Stage 7 notes
- MikroTik DHCP Server instances can now be enabled/disabled individually from the DHCP Server section. Each change requires confirmation because disabling DHCP can prevent clients from obtaining or renewing addresses.
- The SNMP interface page reads standard IF-MIB operational state and speed (`ifSpeed` / `ifHighSpeed`). TP-Link devices must have SNMP enabled and expose these OIDs; otherwise port speed is reported as unknown. The value is negotiated link capacity, not live traffic throughput.
- DHCP Snooping is not interchangeable with MikroTik DHCP Alert. DHCP Alert detects rogue DHCP servers on supported RouterOS interfaces but does not provide switch-level trusted/untrusted port enforcement. Vendor-specific implementation requires exact TP-Link model, hardware revision, firmware, and confirmation that the device supports DHCP Snooping.
- No APK build or physical-device test has been performed in this environment.
