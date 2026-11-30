@echo off
chcp 65001 >nul
setlocal
where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter در PATH پیدا نشد. ابتدا Flutter SDK را نصب و PATH را تنظیم کنید.
  pause
  exit /b 1
)
echo [1/5] بررسی Flutter
call flutter doctor
echo [2/5] ساخت پروژه Android
call flutter create --platforms=android --org com.netfix --project-name netfix_pro .
if errorlevel 1 goto fail
echo [3/5] اعمال Manifest برنامه
copy /Y android_overrides\AndroidManifest.xml android\app\src\main\AndroidManifest.xml
if errorlevel 1 goto fail
echo [4/5] دریافت وابستگی‌ها
call flutter pub get
if errorlevel 1 goto fail
echo [5/5] ساخت APK نسخه Release
call flutter build apk --release
if errorlevel 1 goto fail
echo.
echo موفق! فایل APK:
echo build\app\outputs\flutter-apk\app-release.apk
pause
exit /b 0
:fail
echo ساخت APK ناموفق بود. متن خطای بالا را بررسی کنید.
pause
exit /b 1
