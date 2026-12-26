[English](guide.md) | فارسی | [Русский](guide.ru.md) | [中文](guide.zh.md)

# راهنمای v2ray_box

این راهنما دربارهٔ نسخهٔ 2.0 از `v2ray_box` است. برای مروری کوتاه، [README](../README.md) را ببینید. فهرست تغییرات در [changelog](../CHANGELOG.md) آمده است.

برنامهٔ نمونه روی یک گوشی Android:

| | | | |
|---|---|---|---|
| ![Connected with Xray in VPN mode](images/android-connect.png) | ![Servers of a subscription with usage and delays](images/android-servers.png) | ![Routing, per-app proxy and options against blocking](images/android-settings.png) | ![Log, configuration, core versions and what the device supports](images/android-tools.png) |

## فهرست مطالب

1. [مفاهیم](#concepts)
2. [وضعیت پلتفرم‌ها](#platform-status)
3. [نصب](#installation)
4. [راه‌اندازی در Android](#android-setup)
5. [راه‌اندازی در iOS](#ios-setup)
6. [راه‌اندازی در دسکتاپ: macOS، Windows و Linux](#desktop-setup)
7. [مقداردهی اولیه](#initialisation)
8. [پروفایل‌ها](#profiles)
9. [پشتیبانی از پروتکل‌ها و روش‌های انتقال](#protocol-support)
10. [اتصال](#connecting)
11. [وضعیت، ترافیک، هشدارها و لاگ‌ها](#observation)
12. [خطاها](#errors)
13. [آزمون تأخیر](#delay-tests)
14. [اشتراک‌ها](#subscriptions)
15. [گزینه‌های پیکربندی](#configuration-options)
16. [پراکسی به تفکیک برنامه](#per-app-proxy)
17. [داده‌های جغرافیایی](#geo-data)
18. [گروه‌های سرور](#server-groups)
19. [رفتار در هر پلتفرم](#platform-behaviour)
20. [امنیت](#security)
21. [عیب‌یابی](#troubleshooting)
22. [مهاجرت از نسخهٔ ‎1.x](#migration)

<a id="concepts"></a>
## 1. مفاهیم

### دو هسته

این بسته هر اتصال را با یکی از دو برنامهٔ زیر اجرا می‌کند که به آن‌ها هسته می‌گوییم:

- هستهٔ [Xray-core](https://github.com/XTLS/Xray-core)، نسخهٔ v26.12.22
- هستهٔ [sing-box](https://github.com/SagerNet/sing-box)، نسخهٔ v1.14.11

برنامهٔ شما می‌تواند یکی از هسته‌ها یا هر دو را همراه داشته باشد. هسته برای هر اتصال جداگانه انتخاب می‌شود.

| انتخاب | چه زمانی |
|---|---|
| Xray | سرورها از XHTTP، mKCP، رمزنگاری VLESS یا MASQUE استفاده می‌کنند؛ به پین‌کردن گواهی نیاز دارید؛ می‌خواهید اتصال‌ها را میان چند سرور پخش کنید |
| sing-box | سرورها از TUIC، Hysteria 1، AnyTLS، Snell، SSH، Naive یا ShadowTLS استفاده می‌کنند؛ لینک‌ها می‌خواهند از بررسی گواهی صرف‌نظر شود؛ کاربران درون یک گروه در حال اجرا، سرور را دستی انتخاب می‌کنند |

بیشتر سرورهای دیگر روی هر دو هسته کار می‌کنند. متد `ProxyProfile.supports` پاسخ این پرسش را برای یک سرور مشخص می‌دهد؛ [بخش 9](#protocol-support) را ببینید.

### دو حالت

- **حالت VPN** (`VpnMode.vpn`، پیش‌فرض) ترافیک کل دستگاه را از یک تونل می‌فرستد.
- **حالت پراکسی** (`VpnMode.proxy`) فقط پورت‌های محلی SOCKS و HTTP را باز می‌کند. برنامه‌ها از طریق تنظیمات پراکسی خودشان از این پورت‌ها استفاده می‌کنند. در دسکتاپ، بسته می‌تواند پراکسی سیستم‌عامل را هم تنظیم کند.

پورت‌های محلی در هر دو حالت باز هستند.

### ساختار بسته

لینک‌های اشتراک‌گذاری، اشتراک‌ها و پیکربندی هسته‌ها در Dart و یک بار برای همهٔ پلتفرم‌ها پردازش می‌شوند. کد مخصوص هر پلتفرم فقط هسته را اجرا می‌کند، تونل را در اختیار دارد و وضعیت، ترافیک و لاگ‌ها را گزارش می‌دهد.

| پلتفرم | Xray | sing-box | تونل |
|---|---|---|---|
| Android | کتابخانه، درون پردازهٔ برنامه | پردازهٔ فرزند | `VpnService` |
| iOS | افزونهٔ تونل (packet tunnel) | یک افزونهٔ تونل دیگر | Network Extension |
| macOS، Windows، Linux | فایل اجرایی رسمی به‌صورت پردازهٔ فرزند | فایل اجرایی رسمی به‌صورت پردازهٔ فرزند | خود هسته آن را می‌سازد و در این صورت به دسترسی مدیر سیستم نیاز دارد |

در Android، پردازهٔ فرزند نمی‌تواند دستگاه تونل را دریافت کند. به همین دلیل در حالت VPN با sing-box، یک نمونهٔ کوچک از Xray تونل را می‌خواند و ترافیک را روی یک پورت محلی به sing-box می‌دهد. برای همین است که sing-box در حالت VPN در Android به کتابخانهٔ Xray هم نیاز دارد.

<a id="platform-status"></a>
## 2. وضعیت پلتفرم‌ها

نسخهٔ 2.0 از نو نوشته شده است و هنوز بعضی بخش‌های آن روی سخت‌افزار واقعی اجرا نشده‌اند. پیش از انتشار برنامه، ترکیب‌هایی را که برنامهٔ شما به کار می‌برد خودتان آزمایش کنید.

معنای ستون وضعیت:

- **شبیه‌ساز**: به‌صورت سرتاسری روی شبیه‌ساز Android اجرا شده و ترافیک آن به یک سرور رسیده است.
- **مک**: همان، روی یک دستگاه مک.
- **کانتینر**: همان، در یک کانتینر Linux.
- **بخشی**: بعضی بخش‌ها اجرا شده‌اند، اما هرگز کل مسیر اجرا نشده است.
- **اجرا نشده**: کد نوشته شده، اما این ترکیب هرگز اجرا نشده است.

| پلتفرم | حالت | هسته | وضعیت | جزئیات |
|---|---|---|---|---|
| Android | VPN | Xray | شبیه‌ساز | یک شبیه‌ساز: API 37، arm64، 18 بررسی سرتاسری. یک گوشی: Android 16، arm64، اتصال دستی با ساخت debug و release برنامهٔ نمونه. اجرا نشده: نسخهٔ قدیمی‌تر Android، x86_64، IPv6 درون تونل |
| Android | VPN | sing-box | شبیه‌ساز | مانند بالا |
| Android | پراکسی | هر دو | شبیه‌ساز | فقط بررسی‌های شبیه‌ساز؛ روی گوشی اجرا نشده |
| iOS | VPN | Xray | اجرا نشده | کد هسته در iOS Simulator و بیرون از افزونه اجرا شد. برنامهٔ نمونه با هر دو افزونه ساخته می‌شود، اما هیچ افزونه‌ای تاکنون اجرا نشده است |
| iOS | VPN | sing-box | اجرا نشده | مانند بالا |
| iOS | پراکسی | هر دو | اجرا نشده | حالت پراکسی از همان افزونه استفاده می‌کند. فقط کد هسته، آن هم در iOS Simulator، اجرا شد |
| iOS | آزمون تأخیر و اعتبارسنجی درون برنامه | sing-box | بخشی | در iOS Simulator اجرا شد، نه روی دستگاه |
| macOS | پراکسی | هر دو | مک | معماری arm64. به‌صورت نسخهٔ انتشار (release) با فایل‌های اجرایی رسمیِ همراه برنامه هم اجرا شد. پراکسی سیستم تنظیم و سپس بازگردانده شد. اجرا نشده: مک Intel، امضای Developer ID، فرایند notarization |
| macOS | VPN | هر دو | اجرا نشده | تونل به رمز عبور مدیر سیستم نیاز دارد و در هیچ آزمونی این رمز وارد نشده است |
| Windows | پراکسی، VPN | هر دو | اجرا نشده | فقط آزمون‌های واحد، با یک سیستم شبیه‌سازی‌شده |
| Linux | پراکسی | هر دو | کانتینر | معماری arm64. تنظیمات پراکسی GNOME و KDE 6 اعمال و سپس بازگردانده شد. اجرا نشده: x86_64، نشست دسکتاپ واقعی |
| Linux | VPN | هر دو | کانتینر | معماری arm64. با کاربر root، با file capabilities و با `sudo` اجرا شد. اجرا نشده: x86_64، پنجرهٔ درخواست رمز `pkexec`، یک systemd-resolved واقعی، نشست دسکتاپ واقعی |

عبور IPv6 از درون تونل در هیچ پلتفرمی آزمایش نشده است.

پیکربندی‌های تولیدشده جداگانه بررسی شدند. برای هر پروتکلِ [بخش 9](#protocol-support)، مگر جایی که جدول چیز دیگری بگوید، یک پیکربندی کلاینت با هستهٔ واقعی روی macOS و در حالت پراکسی اجرا شد و ترافیک را از یک سرور آزمایشی محلی عبور داد. روی آن سرور، Xray یا sing-box واقعی (یا سرور SSH خود macOS) اجرا می‌شد.

<a id="installation"></a>
## 3. نصب

پیش‌نیازها: Flutter 3.38.0 یا جدیدتر و Dart 3.10.4 یا جدیدتر.

```bash
flutter pub add v2ray_box
```

هسته‌ها بخشی از بسته نیستند و آن‌ها را با ابزاری که در بسته هست اضافه می‌کنید. این ابزار را در پوشهٔ ریشهٔ برنامه، برای هر پلتفرم برنامه یک بار اجرا کنید:

```bash
dart run v2ray_box:setup android # or ios, macos, windows, linux
```

| پلتفرم | کاری که ابزار انجام می‌دهد |
|---|---|
| `android`، `ios` | هسته‌ها را از کد منبع می‌سازد |
| `macos`، `windows`، `linux` | نسخه‌های رسمی هسته‌ها را دانلود می‌کند و پروژه را طوری تغییر می‌دهد که برنامه آن‌ها را در خود داشته باشد |

در همهٔ پلتفرم‌ها، `--core xray` یا `--core sing-box` فقط یک هسته را انتخاب می‌کند. بدون این گزینه هر دو هسته را می‌گیرید. دستور `dart run v2ray_box:setup --help` همهٔ گزینه‌ها را نشان می‌دهد.

پس از هر ارتقای بسته، ابزار را دوباره اجرا کنید. فایل‌های هسته حجیم‌اند و جای آن‌ها در Git نیست؛ بنابراین ابزار را روی هر رایانه‌ای که برنامه را می‌سازد، از جمله سرور ساخت (build server)، اجرا کنید.

برای Android و iOS، این ابزار اسکریپت‌های Bash را اجرا می‌کند. این اسکریپت‌ها فقط روی macOS اجرا شده‌اند. گزینه‌های بعد از `--` به همین اسکریپت‌ها داده می‌شوند. بدون `--core`، هر دو اسکریپت آن‌ها را دریافت می‌کنند. پس گزینه‌ای که فقط یکی از اسکریپت‌ها می‌شناسد به `--core` نیاز دارد:

```bash
dart run v2ray_box:setup android -- --android-abis arm64-v8a
dart run v2ray_box:setup android --core xray -- --libxray-ref v26.12.22
```

<a id="android-setup"></a>
## 4. راه‌اندازی در Android

حداقل نسخهٔ Android: 7.0 (API 24).

1. **هسته‌ها را بسازید.** به Git، Go، Python 3، `unzip`، یک JDK و Android SDK همراه با NDK نیاز دارید. خود Go نسخهٔ دقیق toolchain را دانلود می‌کند.

   ```bash
   dart run v2ray_box:setup android
   ```

   | هسته | خروجی |
   |---|---|
   | Xray | `android/app/libs/libxray.aar` |
   | sing-box | `android/app/src/main/jniLibs/<abi>/libsingbox.so` |

   گزینه‌های اسکریپت‌های ساخت، بعد از `--`:

   | گزینه | هسته | معنا | پیش‌فرض |
   |---|---|---|---|
   | `--android-abis <csv>` | هر دو | انواع پردازنده‌ای که برایشان ساخته می‌شود | `arm64-v8a,x86_64` |
   | `--android-api <level>` | هر دو | حداقل سطح API | `24` |
   | `--libxray-ref <ref>` | Xray | تگ، شاخه یا کامیت libXray | `v26.12.22` |
   | `--singbox-ref <ref>` | sing-box | تگ، شاخه یا کامیت sing-box | `v1.14.11` |
   | `--tags <csv>` | sing-box | تگ‌های ساخت (build tags) در sing-box | تگ‌های نسخهٔ انتشار Android در sing-box |

   برنامه می‌تواند فقط یک هسته داشته باشد. با Xray به‌تنهایی هر دو حالت کار می‌کنند. با sing-box به‌تنهایی فقط حالت پراکسی کار می‌کند، چون sing-box در حالت VPN به `libxray.aar` هم نیاز دارد.

2. **فایل `android/app/build.gradle.kts` را تغییر دهید.**

   ```kotlin
   android {
       defaultConfig {
           minSdk = 24 // or higher
       }
       // sing-box is an executable: Android must extract it to run it.
       packaging {
           jniLibs {
               useLegacyPackaging = true
           }
       }
   }

   // Xray-core
   dependencies {
       implementation(fileTree("libs") { include("*.aar") })
   }
   ```

3. **مانیفست را تغییر ندهید.** بسته سرویس‌ها و مجوزهایش را خودش اعلام می‌کند. آن‌ها را در برنامهٔ خود کپی نکنید و `usesCleartextTraffic` را هم اضافه نکنید.

4. **فقط برای انواع پردازنده‌ای بسازید که هسته دارند.**

   ```bash
   flutter build appbundle --target-platform android-arm64,android-x64
   ```

فایل‌های هستهٔ ساخته‌شده را وارد Git نکنید. این فایل‌ها حجیم‌اند و می‌توان آن‌ها را دوباره ساخت.

### حجم هسته‌ها در Android

اگر با گزینه‌های پیش‌فرض برای arm64 ساخته شوند، حجم `libsingbox.so` حدود 71 مگابایت و حجم کتابخانهٔ Xray حدود 32 مگابایت است. حجم فشردهٔ آن‌ها حدود 24 و 13 مگابایت می‌شود. اگر برنامهٔ شما به sing-box نیاز ندارد، آن را کنار بگذارید.

### انتشار در Google Play

- **اظهارنامهٔ VPN.** در Google Play، هر برنامه‌ای که از `VpnService` استفاده می‌کند باید فرم اظهارنامه‌ای را در Play Console تکمیل کند و کاربرد `VpnService` را در صفحهٔ معرفی برنامه در فروشگاه توضیح دهد. ترافیک میان دستگاه و سرور VPN باید رمزنگاری‌شده باشد. [الزامات Google](https://support.google.com/googleplay/android-developer/answer/12564964) را ببینید.
- **اظهارنامهٔ سرویس پیش‌زمینه.** در Google Play باید انواع سرویس پیش‌زمینه‌ای را که برنامه به کار می‌برد اعلام کنید. این بسته در حالت VPN از `systemExempted` و در حالت پراکسی از `specialUse` استفاده می‌کند. [توضیح Google](https://support.google.com/googleplay/android-developer/answer/13392821) را ببینید. برنامه‌ای که هرگز از حالت پراکسی استفاده نمی‌کند می‌تواند مجوز دوم را از مانیفست خود حذف کند:

  ```xml
  <manifest xmlns:android="http://schemas.android.com/apk/res/android"
      xmlns:tools="http://schemas.android.com/tools">
      <uses-permission
          android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE"
          tools:node="remove" />
  </manifest>
  ```

- **مجوز `QUERY_ALL_PACKAGES`.** بسته این مجوز را اعلام نمی‌کند. متد `getInstalledApps` بدون آن هم همهٔ برنامه‌هایی را که در لانچر آیکون دارند فهرست می‌کند. اگر برنامهٔ شما به همهٔ بسته‌های نصب‌شده نیاز دارد، این مجوز را در مانیفست خودتان اعلام کنید و دلیل آن را در Play Console توضیح دهید.

<a id="ios-setup"></a>
## 5. راه‌اندازی در iOS

حداقل نسخهٔ iOS: 15.0. این پلاگین از CocoaPods و Swift Package Manager پشتیبانی می‌کند.

اتصال VPN در iOS در برنامه‌ای جداگانه به نام افزونهٔ تونل (packet tunnel extension) اجرا می‌شود. نمی‌توان هر دو هسته را در یک افزونه لینک کرد: این ترکیب هنگام اجرا کرش می‌کند. **بنابراین برنامه‌ای که هر دو هسته را دارد به دو تارگت افزونه نیاز دارد.** برنامه‌ای که یک هسته دارد به یک تارگت نیاز دارد.

تونل در iOS Simulator اجرا نمی‌شود. به یک دستگاه واقعی و یک حساب توسعه‌دهندهٔ پولی Apple نیاز دارید. با Apple ID رایگان نمی‌توان قابلیت Network Extension را امضا کرد.

1. **هسته‌ها را بسازید.** به Xcode و Go 1.21 یا جدیدتر نیاز دارید.

   ```bash
   dart run v2ray_box:setup ios
   ```

   برای یک هسته، `--core xray` یا `--core sing-box` را اضافه کنید. خروجی، `ios/Frameworks/LibXray.xcframework` (حدود 116 مگابایت روی دیسک) و `ios/Frameworks/Libbox.xcframework` (حدود 382 مگابایت روی دیسک) است. هیچ‌کدام را وارد Git نکنید. گزینه‌های `--libxray-ref` (برای Xray) و `--singbox-ref` (برای sing-box) در اسکریپت، نسخهٔ دیگری را انتخاب می‌کنند. متغیر محیطی `CORE_GOPROXY` پراکسی دیگری برای ماژول‌های Go انتخاب می‌کند.

2. **کد منبع افزونه‌ها را بررسی کنید.** همان دستور، این فایل‌ها را در `ios/XrayTunnel/` و `ios/SingboxTunnel/` کپی کرده است. برنامه و افزونه باید با هم هماهنگ باشند؛ پس بعد از هر ارتقای بسته، این فایل‌ها را دوباره کپی کنید. ابزار در هر بار اجرا این کار را انجام می‌دهد. برای کپی بدون ساختن هسته‌ها:

   ```bash
   dart run v2ray_box:setup ios --sources-only
   ```

   همان گزینهٔ `--core` مرحلهٔ 1 را به کار ببرید. اگر `Info.plist` یا فایل entitlements از قبل وجود داشته باشد، بازنویسی نمی‌شود.

3. **تارگت‌های افزونه را در Xcode بسازید.** این کار را برای هر هسته یک بار انجام دهید. مسیر File > New > Target > Network Extension را انتخاب کنید، سپس نوع ارائه‌دهنده را Packet Tunnel و زبان را Swift بگذارید. نام تارگت را `XrayTunnel` یا `SingboxTunnel` بگذارید. فایل Swift تولیدشده را حذف کنید و فایل‌های پوشهٔ کپی‌شده را به تارگت اضافه کنید. هرگز `XrayTunnel.swift` و `SingboxTunnel.swift` را به یک تارگت واحد اضافه نکنید.

   این تنظیمات ساخت (build settings) را روی تارگت اعمال کنید (مثال برای Xray است):

   | تنظیم | مقدار |
   |---|---|
   | iOS Deployment Target | `15.0` |
   | `INFOPLIST_FILE` | `XrayTunnel/Info.plist` |
   | `GENERATE_INFOPLIST_FILE` | `NO` |
   | `CODE_SIGN_ENTITLEMENTS` | `XrayTunnel/PacketTunnel.entitlements` |
   | `V2RAY_BOX_ENGINE` | مقدار `xray` یا `singbox` |
   | `DEAD_CODE_STRIPPING` | مقدار `YES` (بدون آن Libbox لینک نمی‌شود) |

   مطمئن شوید که `Info.plist` در مرحلهٔ ساخت Copy Bundle Resources فهرست نشده است.

   فایل `ios/Flutter/Tunnel.xcconfig` را فقط با همین یک خط بسازید و آن را به‌عنوان پیکربندی پایهٔ (base configuration) تارگت افزونه انتخاب کنید:

   ```text
   #include "Generated.xcconfig"
   ```

   این فایل شمارهٔ نسخهٔ برنامه را به افزونه می‌دهد. در اینجا از `Debug.xcconfig` یا `Release.xcconfig` استفاده نکنید: با CocoaPods، این دو فایل پادهای برنامه را در افزونه لینک می‌کنند.

4. **فریم‌ورک را لینک کنید.** فریم‌ورک را با گزینهٔ **Do Not Embed** به تارگت افزونهٔ خودش اضافه کنید. سپس Other Linker Flags تارگت را تنظیم کنید:

   | تارگت | فریم‌ورک | Other Linker Flags |
   |---|---|---|
   | `XrayTunnel` | `LibXray.xcframework` | `-lresolv` |
   | `SingboxTunnel` | `Libbox.xcframework` | `-lresolv -lc++ -framework CoreText -framework UIKit` |

5. **قابلیت App Group را راه‌اندازی کنید.** برنامه و افزونه‌هایش داده‌ها را از طریق یک App Group به اشتراک می‌گذارند.
   - در سطح پروژه، تنظیم ساخت `V2RAY_BOX_APP_GROUP` را با مقداری مانند `group.com.example.app` اضافه کنید.
   - برای Runner و همهٔ افزونه‌ها، قابلیت‌های App Groups (با همین گروه) و Network Extensions (با Packet Tunnel) را اضافه کنید.
   - فایل entitlements مربوط به Runner به همان دو کلیدی نیاز دارد که در `PacketTunnel.entitlements` کپی‌شده آمده است.

6. **نام گروه را به برنامه بدهید.** این را به `ios/Runner/Info.plist` اضافه کنید:

   ```xml
   <key>V2rayBoxAppGroup</key>
   <string>$(V2RAY_BOX_APP_GROUP)</string>
   ```

   به‌جای آن می‌توانید `IosOptions(appGroup: ...)` را به `initialize` بدهید. بسته افزونه‌ها را خودش پیدا می‌کند. با `IosOptions` می‌توان شناسهٔ باندل (bundle identifier) آن‌ها را هم مشخص کرد.

7. **مراحل ساخت Runner را بررسی کنید.** مرحلهٔ "Embed Foundation Extensions" باید بالاتر از "Thin Binary" باشد. در غیر این صورت Xcode خطای چرخهٔ وابستگی می‌دهد.

<a id="ios-aux-core"></a>
### اختیاری: آزمون تأخیر و اعتبارسنجی درون برنامه

بدون این مرحله، `ping` در iOS فقط زمان باز شدن یک اتصال TCP را اندازه می‌گیرد و `checkConfigJson` خطایی با کد `unsupported` پرتاب می‌کند. این مرحله حدود 80 مگابایت به حجم برنامه اضافه می‌کند.

1. دستور `dart run v2ray_box:setup ios --sources-only --aux` را با همان گزینهٔ `--core` قبلی اجرا کنید. این دستور `ios/Runner/V2rayBoxAux/` را می‌سازد. فایل‌های این پوشه را به تارگت Runner اضافه کنید. این مرحله به `Libbox.xcframework` نیاز دارد، حتی در برنامه‌ای که فقط از Xray استفاده می‌کند.
2. فریم‌ورک `Libbox.xcframework` را با **Do Not Embed** به Runner لینک کنید و پرچم‌های لینکر تارگت `SingboxTunnel` را به Runner هم بدهید.
3. هسته را در `AppDelegate`، پیش از ثبت پلاگین‌ها، ثبت کنید:

   ```swift
   import Flutter
   import UIKit
   import v2ray_box

   @main
   @objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
     override func application(
       _ application: UIApplication,
       didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
     ) -> Bool {
       V2rayBoxPlugin.auxCore = LibboxAuxCore()
       return super.application(application, didFinishLaunchingWithOptions: launchOptions)
     }

     func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
       GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
     }
   }
   ```

فقط sing-box می‌تواند درون برنامه اجرا شود. سرورهایی که به Xray نیاز دارند در iOS همچنان با آزمون TCP سنجیده می‌شوند.

### انتشار در App Store

بخش 5.4 از [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) قواعدی برای برنامه‌های VPN دارد. از جمله: حساب توسعه‌دهنده باید متعلق به یک سازمان باشد؛ برنامه باید پیش از آنکه کاربر بتواند از سرویس استفاده کند، در یک صفحه بگوید چه داده‌هایی از کاربر جمع می‌کند؛ و برای مناطقی که پروانهٔ فعالیت لازم دارند، باید این پروانه در یادداشت‌های بازبینی (review notes) ذکر شود.

<a id="desktop-setup"></a>
## 6. راه‌اندازی در دسکتاپ: macOS، Windows و Linux

هر سه پلتفرم دسکتاپ یک پیاده‌سازی مشترک در Dart دارند. این پیاده‌سازی فایل‌های اجرایی رسمی `xray` و `sing-box` را به‌صورت پردازهٔ فرزند اجرا می‌کند. هیچ کد پلاگینی به زبان C++‎ یا Swift در کار نیست. آنچه تاکنون اجرا شده در [بخش 2](#platform-status) آمده است.

<a id="desktop-cores"></a>
### افزودن هسته‌ها

ابزار را برای هر پلتفرم دسکتاپ برنامه، پیش از `flutter build` یا `flutter run` اجرا کنید:

```bash
dart run v2ray_box:setup macos # or windows, linux
```

| گزینه | معنا | پیش‌فرض |
|---|---|---|
| `--core xray` یا `--core sing-box` | افزودن فقط یک هسته | هر دو |
| `--arch x64`، `--arch arm64` یا `--arch universal` | نوع پردازنده. مقدار `universal` فقط برای macOS وجود دارد | در macOS: `universal`؛ در Windows و Linux: نوع پردازندهٔ همین رایانه |
| `--force` | دانلود دوباره | خاموش |

این ابزار دو کار انجام می‌دهد:

1. نسخه‌های رسمی را دانلود می‌کند، مقدار SHA-256 آن‌ها را بررسی می‌کند و فایل‌ها را در `<platform>/cores` می‌گذارد. این پوشه را Git نادیده می‌گیرد.
2. پروژهٔ برنامه را یک بار تغییر می‌دهد تا در هر ساخت، هسته‌ها در برنامه کپی شوند. این تغییر را کامیت کنید.

| پلتفرم | فایل تغییرکرده | جای هسته‌ها در برنامهٔ ساخته‌شده |
|---|---|---|
| macOS | `macos/Runner.xcodeproj/project.pbxproj` | `Contents/Helpers` |
| Windows | `windows/CMakeLists.txt` | پوشهٔ `cores` کنار فایل اجرایی |
| Linux | `linux/CMakeLists.txt` | پوشهٔ `cores` کنار فایل اجرایی |

اگر `<platform>/cores` وجود نداشته باشد، برنامه همچنان ساخته می‌شود، اما با یک هشدار. در این حالت اتصال با خطای `core_missing` شکست می‌خورد.

### گزینه‌ها

کلاس `DesktopOptions` سه فیلد دارد:

| فیلد | معنا | پیش‌فرض |
|---|---|---|
| `coreDirectory` | پوشه‌ای که فایل‌های اجرایی `xray` و `sing-box` اول در آن جست‌وجو می‌شوند. هسته‌ای که آنجا نباشد از خود برنامه برداشته می‌شود | ندارد |
| `dataDirectory` | پوشهٔ تنظیمات، داده‌های جغرافیایی و کش هسته‌ها | پوشه‌ای متعلق به کاربر فعلی؛ [بخش 20](#security) را ببینید |
| `elevationPrompt` | در macOS: متن پنجرهٔ درخواست رمز عبور در حالت VPN | جمله‌ای انگلیسی همراه با نام برنامه |

```dart
await box.initialize(
  desktop: const DesktopOptions(
    elevationPrompt: 'Example VPN needs your password to start the tunnel.',
  ),
);
```

<a id="macos-setup"></a>
### راه‌اندازی در macOS

- **حجم.** پیش‌فرض، برنامه‌ای universal برای Apple silicon و Intel است. در این صورت حجم هسته‌ها حدود 67 مگابایت (Xray) و 151 مگابایت (sing-box) می‌شود. گزینهٔ `--arch arm64` این حجم را نصف می‌کند، اما هسته‌ها دیگر روی مک‌های Intel اجرا نمی‌شوند.
- **امضا.** یک مرحلهٔ ساخت، هسته‌ها را با هویت امضای برنامهٔ شما و با hardened runtime امضا می‌کند. لازم نیست کاری انجام دهید. امضای Developer ID و فرایند notarization آزمایش نشده‌اند.
- **محیط App Sandbox.** در پروژه‌های جدید Flutter، محیط App Sandbox روشن است. درون آن فقط حالت پراکسی بدون پراکسی سیستم کار می‌کند و حالت VPN با خطای `unsupported` شکست می‌خورد. برای حالت VPN و پراکسی سیستم، مقدار `com.apple.security.app-sandbox` را در `macos/Runner/DebugProfile.entitlements` و `macos/Runner/Release.entitlements` برابر `false` بگذارید. چنین برنامه‌ای را نمی‌توان در Mac App Store منتشر کرد.
- **نگه داشتن sandbox.** کلیدهای `com.apple.security.network.client` و `com.apple.security.network.server` را با مقدار `true` به هر دو فایل اضافه کنید. در برنامه، `VpnMode.proxy` را انتخاب کنید و `ConfigOptions.systemProxy` را برابر `false` بگذارید.
- **بدون افزونهٔ شبکه.** در macOS، برنامه نه به entitlement مربوط به Network Extensions نیاز دارد و نه به تارگت packet tunnel.

<a id="windows-setup"></a>
### راه‌اندازی در Windows

- ابزار، `wintun.dll` را که حالت VPN لازم دارد و `libcronet.dll` مربوط به sing-box را هم اضافه می‌کند. این دو فایل کنار هسته‌ها هستند.
- حالت VPN پنجرهٔ User Account Control را نشان می‌دهد.
- هنوز هیچ چیز روی Windows اجرا نشده است. پیش از انتشار برنامه، حالت پراکسی، پراکسی سیستم و حالت VPN را خودتان آزمایش کنید.

<a id="linux-setup"></a>
### راه‌اندازی در Linux

- **برای اجرای ابزار** به `unzip` نیاز دارید.
- **کتابخانهٔ C.** نسخهٔ رسمی sing-box به glibc نیاز دارد و روی Alpine Linux اجرا نمی‌شود.
- **حالت VPN** هسته را با `pkexec` اجرا می‌کند که رمز عبور می‌خواهد. این برنامه در بستهٔ `polkit` و در بعضی سیستم‌ها در بستهٔ `policykit-1` است.
- **حالت VPN بدون درخواست رمز.** به هسته‌ها اختیار ساختن تونل را بدهید، برای مثال در اسکریپت نصب بستهٔ خودتان:

  ```bash
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/xray
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/sing-box
  ```

  از آن پس، هر کاربر آن رایانه می‌تواند این هسته‌ها را با همین اختیار اجرا کند. بسته این اختیار را با برنامهٔ `getcap` می‌خواند که در `PATH`، در `/usr/sbin` و در `/sbin` دنبال آن می‌گردد. اگر چیزی پیدا نکند، از `pkexec` استفاده می‌شود. با Xray ممکن است سیستم همچنان برای تغییر تنظیمات DNS اجازه بخواهد.
- **حالت VPN با Xray به systemd-resolved** و برنامهٔ آن، `resolvectl`، نیاز دارد. بعضی سیستم‌ها، مانند Debian، آن را به‌طور پیش‌فرض نصب نمی‌کنند. بدون آن، شروع اتصال با پیامی شکست می‌خورد که sing-box را به‌عنوان جایگزین نام می‌برد. خود sing-box به آن نیاز ندارد.
- **قالب AppImage.** فایل‌های درون یک AppImage سوارشده (mounted) را فقط کاربر خودش می‌تواند بخواند. بنابراین `pkexec` احتمالاً نمی‌تواند هسته‌های درون آن را اجرا کند. این موضوع آزمایش نشده است. بهتر است از بستهٔ deb، rpm یا tar استفاده کنید.

<a id="core-licences"></a>
### پروانه‌های هسته‌ها

هستهٔ sing-box با پروانهٔ GPL-3.0-or-later و هستهٔ Xray-core با پروانهٔ MPL-2.0 منتشر می‌شود. پروانهٔ MIT این بسته چیزی از آن را تغییر نمی‌دهد. وقتی برنامه‌ای را همراه با یک هسته توزیع می‌کنید، در هر پلتفرمی که باشد، باید پروانهٔ آن هسته را رعایت کنید. پیش از انتشار این موضوع را بررسی کنید، به‌ویژه برای sing-box: پروانهٔ GPL دربارهٔ کد منبعی که باید در اختیار دیگران بگذارید هم قواعدی دارد.

در دسکتاپ، ابزار فایل‌های پروانه را با نام‌های `LICENSE-xray`، `LICENSE-sing-box` و در Windows نیز `LICENSE-Wintun` به برنامه اضافه می‌کند. این فایل‌ها در macOS در `Contents/Resources` و در Windows و Linux در `cores` هستند. در Android و iOS آن‌ها را خودتان اضافه کنید.

<a id="initialisation"></a>
## 7. مقداردهی اولیه

متد `initialize` را یک بار و پیش از هر متد دیگری صدا بزنید.

```dart
import 'package:v2ray_box/v2ray_box.dart';

final box = V2rayBox();

await box.initialize(
  notification: const NotificationOptions(stopButtonText: 'Disconnect'),
  android: const AndroidOptions(quickSettingsTile: true),
  ios: const IosOptions(onDemand: true),
);
```

سازندهٔ `V2rayBox()` همیشه همان یک شیء را برمی‌گرداند. `V2rayBox.instance` هم همان شیء است. صدا زدن دوبارهٔ `initialize` مشکلی ایجاد نمی‌کند.

| پارامتر | ذخیره میان اجراهای برنامه | محتوا |
|---|---|---|
| `notification` | بله. برای حفظ مقدار ذخیره‌شده، آن را ننویسید | اعلان در Android |
| `options` | بله. برای حفظ مقدار ذخیره‌شده، آن را ننویسید | شیء `ConfigOptions`؛ [بخش 15](#configuration-options) را ببینید |
| `android` | خیر. در هر اجرا آن را بدهید | `AndroidOptions` |
| `ios` | خیر. در هر اجرا آن را بدهید | `IosOptions` |
| `desktop` | خیر. در هر اجرا آن را بدهید | `DesktopOptions` |

کلاس `NotificationOptions` (Android):

| فیلد | پیش‌فرض | معنا |
|---|---|---|
| `title` | نام پروفایل | عنوان اعلان |
| `stopButtonText` | "Stop" | متن دکمهٔ توقف |
| `iconName` | آیکون برنامه | نام یک منبع drawable، بدون پسوند |
| `showSpeed` | `true` | نمایش سرعت لحظه‌ای در متن اعلان |

متد `setNotificationOptions` این مقدارها را بعداً تغییر می‌دهد.

کلاس `AndroidOptions`:

| فیلد | پیش‌فرض | معنا |
|---|---|---|
| `startOnBoot` | `false` | پس از روشن شدن دستگاه، آخرین اتصال دوباره برقرار شود |
| `quickSettingsTile` | `false` | کاشی Quick Settings برای قطع و وصل آخرین اتصال ارائه شود |
| `askNotificationPermission` | `true` | در Android 13 و جدیدتر، هنگام شروع اتصال، مجوز اعلان درخواست شود. اگر برنامهٔ شما خودش این مجوز را می‌خواهد، آن را `false` بگذارید |

کلاس `IosOptions`:

| فیلد | پیش‌فرض | معنا |
|---|---|---|
| `appGroup` | مقدار `V2rayBoxAppGroup` در `Info.plist` | شناسهٔ App Group مشترک با افزونه‌ها |
| `xrayTunnelBundleId`، `singboxTunnelBundleId` | در خود برنامه پیدا می‌شود | شناسهٔ باندل افزونه‌ها |
| `vpnDescription` | نام نمایشی برنامه | نام VPN در برنامهٔ Settings |
| `onDemand` | `false` | خود iOS بتواند تونل را دوباره برقرار کند |
| `killSwitch` | `false` | وقتی تونل قطع است، ترافیک مسدود شود |

تنظیمات ذخیره‌شدهٔ اتصال، متدهای خودشان را دارند:

| تنظیم | پیش‌فرض | متدها |
|---|---|---|
| هسته | `CoreEngine.xray` | `getCoreEngine`، `setCoreEngine` |
| حالت | مقدار `VpnMode.vpn` در Android و iOS، `VpnMode.proxy` در macOS، Windows و Linux | `getServiceMode`، `setServiceMode` |
| گزینه‌ها | `ConfigOptions()` | `configOptions`، `setConfigOptions` |

این تنظیمات از اتصال بعدی به بعد اعمال می‌شوند. برای اعمال گزینه‌های جدید روی اتصال در حال اجرا، `restart` را صدا بزنید.

برای اینکه بدانید دستگاه فعلی چه توانایی‌هایی دارد، از `getCoreInfo` بپرسید:

```dart
final info = await box.getCoreInfo();
print('Xray: ${info.xray.available}, ${info.xray.version}');
print('sing-box: ${info.singbox.available}, ${info.singbox.version}');

if (!info.supports(PlatformCapability.vpn)) {
  await box.setServiceMode(VpnMode.proxy);
}
```

| قابلیت | معنا |
|---|---|
| `PlatformCapability.vpn` | حالت VPN کار می‌کند |
| `PlatformCapability.proxy` | حالت پراکسی کار می‌کند |
| `PlatformCapability.perApp` | پراکسی به تفکیک برنامه کار می‌کند |
| `PlatformCapability.systemProxy` | بسته می‌تواند پراکسی سیستم‌عامل را تنظیم کند |
| `PlatformCapability.auxXray`، `PlatformCapability.auxSingbox` | نمونهٔ دومی از این هسته می‌تواند برای آزمون تأخیر اجرا شود |

اگر برنامهٔ شما فقط یک هسته دارد، آن را با `setCoreEngine` انتخاب کنید و تنظیم هسته را به کاربر نشان ندهید.

<a id="profiles"></a>
## 8. پروفایل‌ها

هر `ProxyProfile` یک سرور را توصیف می‌کند و به هسته وابسته نیست.

### خواندن لینک اشتراک‌گذاری

```dart
final profile = ProxyProfile.parse(link); // throws FormatException
print('${profile.name}: ${profile.protocol.displayName}');
print('${profile.address}:${profile.port}');

final maybe = ProxyProfile.tryParse(link); // null instead of an error
```

| پروتکل | طرح‌واره‌ها (scheme) | شکل | پورت پیش‌فرض |
|---|---|---|---|
| VLESS | `vless` | `vless://uuid@host:port?...#name` | ندارد |
| VMess | `vmess` | شکل `vmess://` همراه با JSON به‌صورت Base64، یا `vmess://uuid@host:port?...#name` | ندارد |
| Trojan | `trojan` | `trojan://password@host:port?...#name` | 443 |
| Shadowsocks | `ss` | شکل `ss://base64(method:password)@host:port?plugin=...#name`، و شکل قدیمی‌تر که تمام آن Base64 است | ندارد |
| Hysteria2 | `hysteria2`، `hy2` | `hy2://password@host:port?...#name` | 443 |
| Hysteria 1 | `hysteria`، `hy` | `hysteria://host:port?auth=...#name` | 443 |
| TUIC v5 | `tuic` | `tuic://uuid:password@host:port?...#name` | 443 |
| WireGuard | `wireguard`، `wg` | `wireguard://privatekey@host:port?publickey=...&address=...#name` | 51820 |
| SSH | `ssh` | `ssh://user:password@host:port?pk=...&hk=...#name` | 22 |
| SOCKS | `socks`، `socks4`، `socks4a`، `socks5`، `socks5h` | شکل `socks://user:password@host:port#name`؛ بخش کاربر می‌تواند Base64 باشد | ندارد |
| پراکسی HTTP | `http`، `https` | شکل `https://user:password@host:port#name`، بدون مسیر | ندارد |
| AnyTLS | `anytls` | `anytls://password@host:port?...#name` | 443 |
| Naive | `naive`، `naive+https`، `naive+quic` | `naive+https://user:password@host:port#name` | 443 |
| Snell | `snell` | `snell://psk@host:port?version=...#name` | ندارد |
| MASQUE | `masque` | `masque://host:port?...#name` | 443 |

لینک `http` یا `https` که پورت نداشته باشد یا مسیر داشته باشد، یک نشانی وب به حساب می‌آید و پذیرفته نمی‌شود.

پارامترهای رایج:

| پارامتر | معنا |
|---|---|
| `type` | روش انتقال: `tcp`، `ws`، `grpc`، `httpupgrade`، `xhttp`، `kcp`، `http`، `quic` |
| `security` | مقدار `none`، `tls` یا `reality` |
| `sni`، `alpn`، `fp` | نام سرور، پروتکل‌ها و اثر انگشت مرورگر در TLS |
| `pbk`، `sid`، `spx`، `pqv` | کلید عمومی، short ID، مسیر spider و کلید ML-DSA-65 در REALITY |
| `insecure` یا `allowInsecure` | صرف‌نظر از بررسی گواهی |
| `pcs`، `vcn` | هش‌های پذیرفته‌شدهٔ گواهی و نام‌های پذیرفته‌شدهٔ گواهی (فقط Xray) |
| `ech` | قابلیت Encrypted Client Hello |
| `host`، `path`، `serviceName`، `mode`، `extra` | تنظیمات روش انتقال |
| `fm` | شیء `finalmask` در Xray به‌صورت JSON |
| `mport`، `hop-interval` | جابه‌جایی پورت (port hopping) در Hysteria |
| `plugin` | پلاگین Shadowsocks |

در نام پارامترها، بزرگی و کوچکی حروف و تفاوت `-` و `_` اهمیتی ندارد.

### ساختن پروفایل در کد

```dart
const server = ProxyProfile(
  protocol: ProxyProtocol.vless,
  name: 'My server',
  address: 'example.com',
  port: 443,
  username: '00000000-0000-0000-0000-000000000000',
  transport: TransportSettings(type: TransportType.ws, path: '/ws'),
  tls: TlsSettings(security: TlsSecurity.tls, serverName: 'example.com'),
);
final shareLink = server.toLink();
```

مقدارهایی که فقط به یک پروتکل مربوط‌اند در `options` قرار می‌گیرند. نام کلیدها در کلاس `ProfileOption` آمده است، برای مثال `ProfileOption.flow` و `ProfileOption.method`.

### ذخیرهٔ پروفایل‌ها

این بسته فهرست سرورها را ذخیره نمی‌کند. این کار بر عهدهٔ برنامهٔ شماست. از `toJson` و `ProxyProfile.fromJson` استفاده کنید. این دو همه چیز را نگه می‌دارند، حتی آنچه در لینک اشتراک‌گذاری نمی‌گنجد، مانند زنجیره‌ای از سرورها.

متد `toLink` برای `ProxyProtocol.custom` و `ProxyProtocol.shadowtls` که قالب لینک ندارند، `UnsupportedError` پرتاب می‌کند.

پروفایل‌ها رمز عبور و کلید در خود دارند؛ پس آن‌ها را در جای امنی ذخیره کنید. خروجی `ProxyProfile.toString` اطلاعات محرمانهٔ ورود را در بر ندارد.

### خواندن چند پروفایل

```dart
final found = ProxyProfile.parseAll(text);
```

متد `parseAll` این ورودی‌ها را می‌پذیرد: لینک‌های اشتراک‌گذاری، هر لینک در یک خط؛ همان متن به‌صورت Base64؛ یک پیکربندی sing-box؛ یک پیکربندی Xray؛ و فهرستی از پیکربندی‌های Xray. از موردهایی که نتواند بخواند می‌گذرد.

از پیکربندی هسته، سرور، روش انتقال و تنظیمات امنیتی را برمی‌دارد. تنظیم‌های ریز محلی، مانند `sockopt` یا `multiplex`، کنار گذاشته می‌شوند. اگر `ProxyProfile` نتواند یک outbound را توصیف کند، آن outbound به پروفایلی با پروتکل `ProxyProtocol.custom` تبدیل می‌شود. چنین پروفایلی فقط روی همان هسته‌ای اجرا می‌شود که برایش نوشته شده است.

فایل‌های YAML مربوط به Clash، فایل‌های `.conf` مربوط به WireGuard و لینک‌های `ssr://` پشتیبانی نمی‌شوند.

### پیکربندی JSON هسته

برای اجرای یک پیکربندی کامل هسته بدون تغییر، [بخش 10](#raw-json) را ببینید. برای دیدن پیکربندی‌ای که بسته می‌سازد:

```dart
final json = box.buildConfig([profile], engine: CoreEngine.singbox);
```

متد `checkConfigJson` از هسته می‌پرسد که آیا یک پیکربندی معتبر است یا نه. متن خالی یعنی معتبر است.

```dart
final problem = await box.checkConfigJson(json);
if (problem.isNotEmpty) print(problem);
```

در iOS، این کار به [مرحلهٔ اختیاری](#ios-aux-core) راه‌اندازی نیاز دارد و فقط با sing-box کار می‌کند.

<a id="protocol-support"></a>
## 9. پشتیبانی از پروتکل‌ها و روش‌های انتقال

```dart
if (!profile.supports(CoreEngine.xray)) {
  print(profile.unsupportedReason(CoreEngine.xray));
}
```

اگر هستهٔ انتخاب‌شده نتواند سروری را اجرا کند، اتصال به آن بی‌درنگ با کد `unsupported` شکست می‌خورد. پیام خطا دلیل را می‌گوید و معمولاً هسته‌ای را که کار می‌کند نام می‌برد.

### پروتکل‌ها

| پروتکل | Xray | sing-box | توضیح |
|---|---|---|---|
| VLESS | بله | بله | |
| پروتکل VLESS با Vision flow | بله | بله | |
| پروتکل VLESS با رمزنگاری (ML-KEM-768) | بله | خیر | |
| VMess | بله | بله | |
| Trojan | بله | بله | |
| پروتکل Shadowsocks، رمزهای AEAD و 2022 | بله | بله | |
| پروتکل Shadowsocks همراه با روش انتقال یا TLS | بله | خیر | |
| پروتکل Shadowsocks با simple-obfs در حالت HTTP | بله | بله | |
| پروتکل Shadowsocks با v2ray-plugin یا ShadowTLS | خیر | بله | |
| Hysteria2 | بله | بله | شامل Salamander، Gecko و جابه‌جایی پورت |
| Hysteria 1 | خیر | بله | |
| TUIC v5 | خیر | بله | |
| WireGuard | بله | بله | برای sing-box، نکتهٔ زیر جدول را ببینید |
| SSH | خیر | بله | |
| SOCKS5 | بله | بله | |
| SOCKS4، SOCKS4a | خیر | بله | |
| پراکسی HTTP و HTTPS | بله | بله | |
| AnyTLS | خیر | بله | |
| Snell v4، v6 | خیر | بله | |
| Naive | خیر | بله | آزمایش نشده است. نسخهٔ sing-box که برای Android ساخته می‌شود آن را ندارد |
| MASQUE | بله | خیر | گونهٔ WARP فقط توسط هسته بررسی شد، بدون ترافیک |
| AmneziaWG | خیر | خیر | |

نکته دربارهٔ WireGuard با sing-box: در آزمون‌های macOS، دست‌دهی (handshake) با سروری روی همان مک کامل نشد، مگر وقتی که ترافیک از یک detour از نوع `direct` می‌گذشت. علت آن معلوم نیست. پیش از آنکه به آن تکیه کنید، آن را در iOS و macOS با یک سرور راه دور آزمایش کنید.

### روش‌های انتقال

| روش انتقال | مقدار در لینک | Xray | sing-box |
|---|---|---|---|
| TCP (raw) | `tcp` | بله | بله |
| پروتکل TCP با هدر HTTP | `tcp` و `headerType=http` | بله | بله، اما نه همراه با TLS |
| WebSocket | `ws` | بله | بله |
| gRPC | `grpc` | بله | بله |
| HTTPUpgrade | `httpupgrade` | بله | بله |
| XHTTP | `xhttp` | بله | خیر |
| mKCP | `kcp` | بله | خیر |
| HTTP/2 | `http` یا `h2` | خیر، از Xray حذف شده است | بله |
| QUIC | `quic` | خیر، از Xray حذف شده است | بله |

### لایهٔ امنیت

| قابلیت | Xray | sing-box |
|---|---|---|
| TLS | بله | بله |
| REALITY | بله، روی TCP، XHTTP و gRPC | بله |
| قابلیت REALITY با کلید ML-DSA-65 (`pqv`) | بله | خیر |
| اثر انگشت uTLS (`fp`) | بله | بله. اثر انگشتی که sing-box نشناسد به `chrome` تبدیل می‌شود |
| قابلیت Encrypted Client Hello (`ech`) | بله | بله |
| صرف‌نظر از بررسی گواهی (`insecure=1`) | خیر، از Xray حذف شده است | بله |
| هش‌ها یا نام‌های پذیرفته‌شدهٔ گواهی (`pcs`، `vcn`) | بله | خیر |
| پروتکل VLESS بدون رمزنگاری، یا Trojan بدون TLS، به یک نشانی عمومی | خیر، Xray آن را نمی‌پذیرد | بله |

اگر sing-box قرار باشد یک بررسی امنیتی را که لینک خواسته است بی‌سروصدا نادیده بگیرد، بسته اجازهٔ استفاده از sing-box را نمی‌دهد.

<a id="connecting"></a>
## 10. اتصال

### یک سرور

```dart
if (!await box.checkVpnPermission() && !await box.requestVpnPermission()) {
  return; // the user refused
}
try {
  await box.connect(link, name: 'My server');
} on V2rayBoxException catch (e) {
  print('${e.code}: ${e.message}');
}
```

در Android، پیش از اتصال در حالت VPN، مجوز VPN را درخواست کنید. بدون آن، `connect` با خطای `permission_denied` شکست می‌خورد. حالت پراکسی به این مجوز نیاز ندارد. در iOS، پنجرهٔ مجوز وقتی نشان داده می‌شود که آن را درخواست کنید، یا در نخستین اتصال. iOS در حالت پراکسی هم به این مجوز نیاز دارد. در دسکتاپ، هر دو متد همیشه `true` برمی‌گردانند. سیستم هنگام شروع اتصال در حالت VPN دسترسی مدیر سیستم را می‌خواهد و اگر کاربر آن را رد کند، هشدار `elevation_denied` می‌رسد.

متد `connect` زمانی برمی‌گردد که پلتفرم درخواست را پذیرفته باشد، نه زمانی که اتصال برقرار شده باشد. برای نتیجه، وضعیت را دنبال کنید و برای خطاهایی که دیرتر رخ می‌دهند، هشدارها را. [بخش 11](#observation) را ببینید.

متد `connectProfile` همین کار را با یک `ProxyProfile` انجام می‌دهد:

```dart
await box.connectProfile(profile, engine: CoreEngine.singbox);
```

پارامتر `engine` در همهٔ متدهای اتصال اختیاری است. بدون آن، هستهٔ ذخیره‌شده به کار می‌رود.

### زنجیره‌ای از دو سرور

```dart
await box.connectProfile(exitServer, detour: entryServer);
```

دستگاه به `entryServer` وصل می‌شود و از آنجا به `exitServer`. هستهٔ انتخاب‌شده باید از هر دو پشتیبانی کند.

### چند سرور

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.urlTest,
  name: 'Fastest server',
);
```

| گروه | رفتار | Xray | sing-box |
|---|---|---|---|
| گروه `urlTest` (پیش‌فرض) | از سریع‌ترین سرور استفاده می‌کند و همهٔ سرورها را به‌طور منظم می‌آزماید | بله | بله |
| `selector` | از سروری استفاده می‌کند که با `selectOutbound` انتخاب می‌کنید | خیر | بله |
| `loadBalance` | اتصال‌ها را میان همهٔ سرورها پخش می‌کند | بله | خیر |

هستهٔ انتخاب‌شده باید از همهٔ سرورهای فهرست پشتیبانی کند. گزینه‌های `connectionTestUrl` و `connectionTestInterval` در `ConfigOptions` آزمون‌ها را کنترل می‌کنند. [بخش 18](#server-groups) را هم ببینید.

<a id="raw-json"></a>
### پیکربندی کامل هسته

```dart
await box.connectWithJson(configJson, name: 'Custom');
```

هسته از روی JSON تشخیص داده می‌شود. برای تعیین آن به دست خودتان، `engine` را بدهید. بسته فقط چیزهایی را که کم است اضافه می‌کند:

- یک inbound تونل در حالت VPN
- یک پورت پراکسی محلی، اگر وجود نداشته باشد
- بخش‌هایی که شمارنده‌های ترافیک لازم دارند

چیز دیگری را تغییر نمی‌دهد، با یک استثنا: در Android، بخش inbound نوع `tun` از پیکربندی sing-box حذف می‌شود، چون پردازهٔ فرزند نمی‌تواند آن را باز کند. بخش‌های DNS و مسیریابی `ConfigOptions` روی پیکربندی شما اعمال نمی‌شوند.

نام کاربری و رمز `proxyUsername` و `proxyPassword` فقط روی پورت محلی‌ای اعمال می‌شود که خود بسته اضافه کند. هر inbound که در پیکربندی شما باشد تنظیمات خودش را حفظ می‌کند. بسته از نام کاربری و رمز چنین ورودی‌ای خبر ندارد:

- اگر inbound شما به نام کاربری و رمز نیاز داشته باشد، `pingConnected` و دانلود از طریق اتصال کار نمی‌کنند.
- در Android با sing-box در حالت VPN، تونل ترافیکش را به inbound نوع SOCKS یا mixed شما می‌فرستد. این inbound نباید نام کاربری و رمز بخواهد.
- در دسکتاپ، اگر inbound شما نام کاربری و رمز می‌خواهد، `ConfigOptions.systemProxy` را برابر `false` بگذارید.

برای پیکربندی sing-box در Android، به دو نکتهٔ دیگر توجه کنید:

- سرور DNS از نوع `local` در پردازهٔ فرزند کار نمی‌کند. از سروری با نشانی مشخص استفاده کنید، مانند `{"type": "udp", "server": "1.1.1.1"}`.
- در حالت VPN، درخواست‌های DNS دستگاه مانند ترافیک دیگر به پورت محلی می‌رسند. بسته هیچ قاعدهٔ DNS به پیکربندی شما اضافه نمی‌کند. اگر بخش `dns` پیکربندی شما باید به آن‌ها پاسخ دهد، یک قاعدهٔ مسیریابی با عمل `hijack-dns` اضافه کنید.

### جایگزینی، راه‌اندازی دوباره و قطع اتصال

اگر در حین یک اتصال، یکی از متدهای اتصال را صدا بزنید، اتصال جدید جای قبلی را می‌گیرد. لازم نیست اول اتصال را قطع کنید. در Android، تونل قدیمی تا وقتی تونل جدید جایش را بگیرد برقرار می‌ماند.

```dart
await box.restart(); // the same servers, with the current options and mode
await box.disconnect();
```

متد `restart` پس از پایان اتصال هم کار می‌کند. اگر هنوز هیچ اتصالی برقرار نشده باشد، خطای `start_failed` پرتاب می‌کند.

### پس از بسته شدن برنامه

در Android و iOS، با بسته شدن برنامه اتصال ادامه پیدا می‌کند. پس از اجرای بعدی، `initialize` دوباره آن را پیدا می‌کند. سپس `watchStatus`، `watchStats`، `pingConnected` و متدهای گروه مانند قبل کار می‌کنند. متد `getActiveConnection` مشخصات اتصالِ در حال اجرا را برمی‌گرداند: هسته، حالت، سرورها، پورت‌های محلی و زمان شروع. برنامه لازم نیست آن‌ها را ذخیره کند.

```dart
await box.initialize();
final active = await box.getActiveConnection();
if (active != null) {
  print('Still connected: ${active.name}, since ${active.startedAt}');
}
```

در دسکتاپ، اتصال همراه با برنامه پایان می‌یابد. آخرین اتصال ذخیره می‌شود؛ بنابراین `restart` می‌تواند پس از `initialize` بعدی آن را دوباره برقرار کند.

<a id="observation"></a>
## 11. وضعیت، ترافیک، هشدارها و لاگ‌ها

```dart
final subscriptions = [
  box.watchStatus().listen((status) => print('Status: ${status.name}')),
  box.watchStats().listen(
    (s) => print('${s.formattedUplink} up, ${s.formattedDownlink} down'),
  ),
  box.watchAlerts().listen((alert) => print('${alert.type}: ${alert.message}')),
  box.watchLogs().listen((entry) => print(entry.message)),
];
```

وقتی دیگر به این شنونده‌ها (subscription) نیاز ندارید، آن‌ها را لغو کنید.

**وضعیت.** متد `watchStatus` ابتدا وضعیت فعلی و سپس هر تغییر را می‌فرستد: `stopped`، `starting`، `started`، `stopping`. شروعی که شکست بخورد از `starting` به `stopped` می‌رود و یک هشدار می‌فرستد.

**ترافیک.** متد `watchStats` در طول اتصال هر ثانیه یک مقدار می‌فرستد. سرعت‌ها بر حسب بایت بر ثانیه‌اند. مقدارهای `uplinkTotal` و `downlinkTotal` از شروع اتصال شمرده می‌شوند. اگر خواندن مقدار ناموفق باشد، چیزی فرستاده نمی‌شود. مقدارهای `connectionsIn` و `connectionsOut` در پلتفرم‌ها و هسته‌هایی که آن‌ها را گزارش نمی‌دهند 0 می‌ماند.

متد `getTotalTraffic` ترافیک همهٔ اتصال‌ها را از آخرین `resetTotalTraffic` به بعد برمی‌گرداند. اگر سیستم پردازه را ببندد، تا 10 ثانیه از ترافیک در Android، تا 60 ثانیه در iOS و تا 30 ثانیه در دسکتاپ شمرده نمی‌شود. در VLESS، هستهٔ Xray هدر درخواست را نمی‌شمارد؛ برای همین ممکن است درخواست‌های کوچک 0 بایت ارسال نشان دهند.

**لاگ‌ها.** متد `getLogs` آخرین خط‌ها را برمی‌گرداند، حداکثر 500 خط. متد `clearLogs` لاگ را خالی می‌کند. پس از آن، جریان زنده یک مورد با `cleared` برابر `true` می‌فرستد. گزینهٔ `ConfigOptions.logLevel` تعیین می‌کند هسته چقدر لاگ بنویسد.

**هشدارها.** هر هشدار یک `type` ثابت و یک `message` برای توسعه‌دهندگان دارد. این پیام معمولاً متن خود هسته است. نام‌ها در `VpnAlertType` آمده‌اند:

| نوع | معنا | چه باید کرد |
|---|---|---|
| `permission_denied` | کاربر اجازهٔ VPN را نداده یا مجوز را پس گرفته است | متد `requestVpnPermission` را صدا بزنید |
| `core_missing` | هستهٔ انتخاب‌شده در برنامه نیست | هسته را اضافه کنید یا هستهٔ دیگر را انتخاب کنید |
| `invalid_config` | هسته پیکربندی را نپذیرفت | پیام و لاگ را بخوانید |
| `start_failed` | هسته یا تونل شروع به کار نکرد | پیام و لاگ را بخوانید |
| `core_crashed` | هسته در حین اتصال متوقف شد | اتصال دوباره را به کاربر پیشنهاد دهید |
| `revoked` | یک برنامهٔ VPN دیگر جای آن را گرفت، یا کاربر VPN را در تنظیمات سیستم لغو کرد (Android) | آن را قطع‌شده نشان دهید |
| `elevation_denied` | کاربر دسترسی مدیر سیستم را رد کرد (دسکتاپ، حالت VPN) | حالت پراکسی را پیشنهاد دهید |
| `unknown` | هشداری بدون نام شناخته‌شده. در Linux و در macOS App Sandbox همچنین: پراکسی سیستم را نمی‌توان تنظیم کرد، اما اتصال کار می‌کند | پیام را نشان دهید |

<a id="errors"></a>
## 12. خطاها

متدهایی که کاری انجام می‌دهند `V2rayBoxException` پرتاب می‌کنند. مقدار `code` یکی از ثابت‌های `V2rayBoxErrorCode` است. مقدار `message` برای توسعه‌دهنده یا لاگ در نظر گرفته شده است.

| کد | معنا |
|---|---|
| `unsupported` | این پلتفرم یا این هسته چنین قابلیتی ندارد، یا هسته نمی‌تواند این سرور را اجرا کند |
| `core_missing` | هستهٔ انتخاب‌شده در برنامه نیست |
| `permission_denied` | مجوز VPN داده نشده است |
| `invalid_config` | یک لینک، گزینه یا پیکربندی معتبر نیست، یا داده‌های جغرافیایی موجود نیست |
| `start_failed` | هسته یا تونل شروع به کار نکرد، یا اتصالی وجود ندارد |
| `elevation_denied` | کاربر دسترسی مدیر سیستم را رد کرد (دسکتاپ، حالت VPN). به‌صورت هشدار می‌رسد |
| `busy` | تنها جای موجود برای هستهٔ دوم اشغال است |
| `network` | یک دانلود ناموفق بود: اشتراک یا داده‌های جغرافیایی |

متد `ProxyProfile.parse` به‌جای آن `FormatException` پرتاب می‌کند.

مشکل می‌تواند به دو شکل ظاهر شود. آنچه بی‌درنگ معلوم است، مانند نبود هسته، از خود متد اتصال پرتاب می‌شود. آنچه دیرتر رخ می‌دهد، مانند توقف هسته، به‌صورت هشدار می‌رسد. هر دو را مدیریت کنید.

<a id="delay-tests"></a>
## 13. آزمون تأخیر

```dart
final delay = await box.ping(link); // milliseconds, or -1

final results = box.watchPingResults().listen(
  (r) => print('${r.profile.name}: ${r.delay}'),
);
final delays = await box.pingAll(links, timeout: 5000);
await results.cancel();

await box.pingAll(links, mode: PingMode.tcp);
await box.pingProfiles(profiles);
final current = await box.pingConnected();
```

| حالت | چه چیزی را اندازه می‌گیرد |
|---|---|
| حالت `PingMode.real` (پیش‌فرض) | یک درخواست HTTP از طریق سرور پراکسی |
| `PingMode.tcp` | زمان باز شدن یک اتصال TCP به سرور. سریع است، اما نشان نمی‌دهد که پراکسی کار می‌کند یا نه |

جایی که هیچ هسته‌ای درون برنامه نتواند سروری را اجرا کند (در iOS، سروری که فقط Xray از آن پشتیبانی می‌کند)، `PingMode.real` به‌جای آن زمان اتصال TCP را اندازه می‌گیرد.

| پارامتر | پیش‌فرض | معنا |
|---|---|---|
| `timeout` | `7000` | میلی‌ثانیه برای هر سرور |
| `concurrency` | `10` | تعداد سرورهایی که هم‌زمان آزموده می‌شوند (`pingAll`، `pingProfiles`) |

آزمون واقعی، هستهٔ دومی را در کنار اتصال اجرا می‌کند و چه اتصالی در حال اجرا باشد و چه نباشد کار می‌کند. اگر هستهٔ انتخاب‌شده بتواند سرور را اجرا کند از همان استفاده می‌شود، وگرنه از هستهٔ دیگر. اگر هیچ هسته‌ای قابل استفاده نباشد، بسته به‌جای آن زمان TCP را اندازه می‌گیرد.

آزمون TCP برای سرورهایی که فقط از UDP استفاده می‌کنند همیشه ‎-1 برمی‌گرداند: Hysteria، Hysteria2، TUIC، WireGuard، mKCP، QUIC، و MASQUE یا Naive روی QUIC.

| پلتفرم | آزمون واقعی |
|---|---|
| Android | با هر هسته‌ای که در برنامه باشد |
| iOS | با sing-box، پس از انجام [مرحلهٔ اختیاری](#ios-aux-core). در غیر این صورت فقط TCP |
| دسکتاپ | با هر هسته‌ای که در برنامه باشد |

در دسکتاپ و در حالت VPN، درخواست‌های آزمون Xray احتمالاً از اتصال در حال اجرا می‌گذرند و در این صورت تأخیر آن را هم در بر می‌گیرد. این موضوع بررسی نشده است. آزمون‌های sing-box به‌جای این کار به رابط شبکه متصل (bind) می‌شوند.

متد `pingConnected` یک درخواست را از طریق اتصال در حال اجرا اندازه می‌گیرد. اگر اتصالی نباشد، ‎-1 برمی‌گرداند. گزینهٔ `ConfigOptions.connectionTestUrl` نشانی‌ای است که همهٔ آزمون‌های واقعی به آن درخواست می‌فرستند.

<a id="subscriptions"></a>
## 14. اشتراک‌ها

```dart
final sub = await box.fetchSubscription('https://example.com/sub/token');
print('${sub.title}: ${sub.profiles.length} servers');

final usage = sub.userInfo;
if (usage != null) {
  print('Remaining bytes: ${usage.remaining ?? 'no limit'}');
  print('Expires: ${usage.expire ?? 'never or unknown'}');
}
```

| پارامتر | پیش‌فرض | معنا |
|---|---|---|
| `userAgent` | `v2ray_box/2.0` | بعضی ارائه‌دهندگان قالب خروجی را بر اساس این مقدار انتخاب می‌کنند |
| `timeout` | 20 ثانیه | محدودیت زمانی کل دانلود |
| `throughProxy` | `false` | استفاده از اتصال در حال اجرا، اگر وجود داشته باشد |

| فیلد | منبع |
|---|---|
| `profiles` | سرورهایی که خواندنشان ممکن بود |
| `title` | مقدار `profile-title`، یا نام فایل |
| `updateInterval` | `profile-update-interval` |
| `userInfo` | `subscription-userinfo`: `upload`، `download`، `total`، `expire`، `remaining` |
| `supportUrl`، `webPageUrl` | `support-url`، `profile-web-page-url` |

قالب‌های پذیرفته‌شده همان قالب‌های `ProxyProfile.parseAll` در [بخش 8](#profiles) هستند. اگر برنامهٔ شما متن را خودش دانلود می‌کند، از `Subscription.parse(body, headers: headers)` استفاده کنید و نام هدرها را با حروف کوچک بدهید.

بسته اشتراک‌ها را ذخیره نمی‌کند و خودبه‌خود به‌روزشان نمی‌کند. دانلود ناموفق خطایی با کد `network` پرتاب می‌کند. پیام خطا هرگز نشانی را در بر ندارد، چون نشانی اشتراک‌ها محرمانه است.

<a id="configuration-options"></a>
## 15. گزینه‌های پیکربندی

کلاس `ConfigOptions` پیکربندی‌هایی را که بسته می‌سازد کنترل می‌کند. شیء آن پس از ساخته شدن قابل تغییر نیست؛ با `copyWith` از آن یک کپی بسازید.

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    logLevel: LogLevel.info,
    dns: const DnsOptions(remote: 'https://1.1.1.1/dns-query'),
    fragment: const FragmentOptions(enabled: true),
  ),
);
await box.restart(); // only when connected
```

### گزینه‌های عمومی

| گزینه | پیش‌فرض | هسته‌ها | معنا |
|---|---|---|---|
| `logLevel` | `LogLevel.warning` | هر دو | `debug`، `info`، `warning`، `error` یا `none` |
| `ipv6Mode` | `Ipv6Mode.disable` | هر دو | `disable`، `preferIpv4`، `preferIpv6` یا `only` |
| `sniffing` | `true` | هر دو | خواندن نام مقصد از ترافیک HTTP، TLS و QUIC، تا قاعده‌های دامنه برای برنامه‌هایی که به یک نشانی IP وصل می‌شوند هم کار کنند |
| `sniffRouteOnly` | `false` | Xray | استفاده از آن نام فقط برای مسیریابی و حفظ نشانی اصلی |
| `connectionTestUrl` | `https://www.gstatic.com/generate_204` | هر دو | نشانی مورد استفاده در آزمون تأخیر و گروه‌های `urlTest`. گروه‌های sing-box به `https` نیاز دارند |
| `connectionTestInterval` | 10 دقیقه | هر دو | فاصلهٔ زمانی آزمودن سرورهای یک گروه |

**ترافیک IPv6 در حالت VPN.** با مقدار پیش‌فرض `Ipv6Mode.disable`، فقط IPv4 از تونل می‌گذرد. سرنوشت ترافیک IPv6 به پلتفرم بستگی دارد:

| پلتفرم | Xray | sing-box |
|---|---|---|
| Android | خود Android آن را مسدود می‌کند | خود Android آن را مسدود می‌کند |
| iOS | وارد تونل می‌شود و آنجا رد می‌شود | به sing-box بستگی دارد |
| macOS | **تونل را دور می‌زند** | **تونل را دور می‌زند** |
| Windows | با یک فیلتر Windows مسدود می‌شود که پیکربندی از Xray می‌خواهد آن را اضافه کند | تا وقتی `TunOptions.strictRoute` روشن است (پیش‌فرض) مسدود می‌شود |
| Linux | **تونل را دور می‌زند** | تا وقتی `TunOptions.strictRoute` روشن است (پیش‌فرض) مسدود می‌شود |

ردیف‌های iOS و دسکتاپ از کد منبع و مستندات هسته‌ها گرفته شده‌اند و آزمایش نشده‌اند. «تونل را دور می‌زند» یعنی در شبکه‌ای که IPv6 دارد، وب‌سایت‌ها می‌توانند نشانی واقعی IPv6 کاربر را ببینند. برای حالت VPN در دسکتاپ، `Ipv6Mode.preferIpv4` را انتخاب کنید تا IPv6 هم از تونل بگذرد:

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(ipv6Mode: Ipv6Mode.preferIpv4),
);
```

این تنظیم هم در شبکه‌ای با IPv6 آزمایش نشده است.

### پورت‌های محلی و اشتراک‌گذاری اتصال

| گزینه | پیش‌فرض | هسته‌ها | معنا |
|---|---|---|---|
| `socksPort` | `2080` | هر دو | پورت SOCKS5. با sing-box، این پورت درخواست‌های پراکسی HTTP را هم می‌پذیرد |
| `httpPort` | `2081` | Xray | پورت پراکسی HTTP |
| `allowLan` | `false` | هر دو | باز کردن پورت‌ها برای دستگاه‌های دیگر شبکه |
| `proxyUsername`، `proxyPassword` | خالی | هر دو | نام کاربری و رمز پورت‌ها |
| `systemProxy` | `true` | هر دو | دسکتاپ، حالت پراکسی: تنظیم پراکسی سیستم‌عامل در طول اتصال. با `proxyUsername` قابل ترکیب نیست |

مقدار 0 برای هر اتصال یک پورت آزاد انتخاب می‌کند. شمارهٔ انتخاب‌شده را از `getActiveConnection` بخوانید.

وقتی `allowLan` را روشن می‌کنید، نام کاربری و رمز عبور هم تعیین کنید. در غیر این صورت هر کسی در شبکه می‌تواند از اتصال استفاده کند.

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    allowLan: true,
    proxyUsername: 'user',
    proxyPassword: 'a long password',
    systemProxy: false, // needed on desktop in proxy mode
  ),
);
```

در دسکتاپ و در حالت پراکسی، نام کاربری و رمز با `systemProxy` جمع نمی‌شود، چون سیستم‌عامل‌ها چنین نام کاربری و رمزی را به‌شکل قابل اعتماد منتقل نمی‌کنند. گزینهٔ `systemProxy` به‌طور پیش‌فرض روشن است. اگر هر دو تنظیم شده باشند، متدهای اتصال خطای `unsupported` پرتاب می‌کنند. اگر آن را `false` بگذارید، باید پورت‌های محلی را در برنامه‌ها دستی تنظیم کرد.

### مسیریابی

گزینهٔ `routing` یک شیء `RoutingOptions` می‌گیرد. هر دو هسته همهٔ آن را رعایت می‌کنند.

| گزینه | پیش‌فرض | نیاز به داده‌های جغرافیایی | معنا |
|---|---|---|---|
| `bypassLan` | `true` | خیر | فرستادن مستقیم نشانی‌های خصوصی و link-local |
| `directRegion` | ندارد | بله | فرستادن مستقیم ترافیک یک کشور: `ir`، `cn`، `ru` یا کد دوحرفی دیگر |
| `blockAds` | `false` | بله | مسدود کردن دامنه‌های تبلیغاتی |
| `blockQuic` | `false` | خیر | مسدود کردن پورت 443 در UDP، تا مرورگرها از TCP استفاده کنند |
| `rules` | خالی | فقط با `geosite:` یا `geoip:` | قاعده‌های خودتان |

ترتیب چنین است: `blockQuic`، قاعده‌های خودتان، `bypassLan`، `blockAds`، `directRegion`. نخستین تطابق تعیین‌کننده است. هر چیز دیگر از پراکسی می‌گذرد.

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    routing: const RoutingOptions(
      directRegion: 'ir',
      blockAds: true,
      rules: [
        RoutingRule(
          name: 'Company network',
          target: RouteTarget.direct,
          domains: ['company.example', 'full:vpn.example.com'],
        ),
        RoutingRule(
          name: 'No torrents',
          target: RouteTarget.block,
          protocols: ['bittorrent'],
        ),
      ],
    ),
  ),
);
```

فیلدهای `RoutingRule`:

| فیلد | مقدارها |
|---|---|
| `target` | `RouteTarget.proxy`، `RouteTarget.direct` یا `RouteTarget.block` |
| `domains` | مقدار `example.com` با خود دامنه و زیردامنه‌هایش تطبیق می‌کند. پیشوندها: `full:`، `keyword:`، `regexp:`، `geosite:` |
| `ips` | نشانی‌ها، بازه‌هایی مانند `10.0.0.0/8`، `private`، یا `geoip:` همراه با کد کشور |
| `ports` | `443` یا `1000-2000` |
| `network` | مقدار `tcp` یا `udp`؛ اگر تنظیم نشود، هر دو |
| `protocols` | مقدارهای `http`، `tls`، `quic`، `bittorrent`. به `sniffing` نیاز دارد |
| `name`، `enabled` | یک برچسب برای برنامهٔ شما، و یک کلید برای روشن و خاموش کردن قاعده |

یک قاعده وقتی تطبیق می‌کند که یک دامنه یا یک نشانی تطبیق کند. پورت‌ها، شبکه و پروتکل‌ها آن را محدودتر می‌کنند.

در حالت VPN، گزینهٔ `bypassLan` در Android و iOS و با هر دو هسته، نشانی‌های خصوصی را بیرون از تونل نگه می‌دارد؛ بنابراین هسته هرگز این ترافیک را نمی‌بیند. اگر قاعده‌های خودتان باید روی نشانی‌های خصوصی اعمال شوند، آن را `false` بگذارید.

برای پاک کردن `directRegion` با `copyWith`، یک متن خالی بدهید.

### تنظیمات DNS

گزینهٔ `dns` یک شیء `DnsOptions` می‌گیرد.

| گزینه | پیش‌فرض | معنا |
|---|---|---|
| `remote` | `https://8.8.8.8/dns-query` | سرور DNS برای نام‌هایی که از پراکسی می‌گذرند. دسترسی به آن از طریق پراکسی است |
| `direct` | `1.1.1.1` | سرور DNS برای نام خود سرور پراکسی و نام‌هایی که مستقیم می‌روند. باید یک نشانی IP باشد |
| `fakeDns` | `false` | پاسخ دادن با نشانی‌های ساختگی، تا پراکسی نام‌ها را تبدیل کند. فقط در حالت VPN |

| شکل نشانی | Xray | sing-box |
|---|---|---|
| `8.8.8.8` | بله | بله |
| `tcp://8.8.8.8` | بله | بله |
| `https://8.8.8.8/dns-query` | بله | بله |
| `tls://8.8.8.8` | خیر | بله |

### تکه‌تکه کردن TLS و نویز

این گزینه‌ها تشخیص اتصال را برای فیلتر شبکه سخت‌تر می‌کنند. گزینهٔ `fragment` یک شیء `FragmentOptions` می‌گیرد.

| گزینه | پیش‌فرض | هسته‌ها | معنا |
|---|---|---|---|
| `enabled` | `false` | هر دو | تکه‌تکه کردن نخستین پیام TLS |
| `packets` | `tlshello` | Xray | چه چیزی تکه‌تکه شود: `tlshello`، یا بازه‌ای از بسته‌های شبکه مانند `1-3` |
| `length` | `50-100` | Xray | اندازهٔ تکه‌ها به بایت |
| `delay` | `10-20` | Xray | مکث میان تکه‌ها به میلی‌ثانیه |
| `noise` | `false` | Xray | فرستادن بسته‌های تصادفی پیش از نخستین بستهٔ UDP در Hysteria2، WireGuard و mKCP |
| `noiseLength` | `10-20` | Xray | اندازهٔ این بسته‌ها به بایت |
| `noiseDelay` | `10-16` | Xray | مکث پس از هر یک از این بسته‌ها به میلی‌ثانیه |

هستهٔ sing-box اندازه‌ها و مکث‌ها را خودش انتخاب می‌کند و نمی‌تواند نخستین پیام REALITY را تکه‌تکه کند. گزینهٔ `noise` بدون `enabled` هم کار می‌کند. اگر لینکی پارامتر `fm` خودش را داشته باشد، Xray از همان استفاده می‌کند و این گزینه‌ها را نادیده می‌گیرد.

### قابلیت Mux

با Mux چند اتصال روی یک اتصال منتقل می‌شوند. گزینهٔ `mux` یک شیء `MuxOptions` می‌گیرد.

| گزینه | پیش‌فرض | هسته‌ها | معنا |
|---|---|---|---|
| `enabled` | `false` | هر دو | روشن کردن mux |
| `maxStreams` | `8` | هر دو | تعداد اتصال‌ها روی یک اتصال واقعی |
| `protocol` | `h2mux` | sing-box | `h2mux`، `smux` یا `yamux` |
| `padding` | `false` | sing-box | افزودن padding |

دو هسته از روش‌های متفاوتی استفاده می‌کنند. sing-box به سرور sing-box با multiplex روشن نیاز دارد. Xray به سرور Xray یا V2Ray نیاز دارد.

| هسته | کاربرد |
|---|---|
| Xray | برای VLESS و VMess، اما نه روی XHTTP. با Vision flow، فقط UDP |
| sing-box | برای VLESS، VMess، Trojan و Shadowsocks، اما نه با Vision flow |

برای سرورهای دیگر، این گزینه اثری ندارد.

### تونل

گزینهٔ `tun` یک شیء `TunOptions` می‌گیرد و در حالت VPN اعمال می‌شود.

| گزینه | پیش‌فرض | هسته‌ها | معنا |
|---|---|---|---|
| `mtu` | `1500` | هر دو | اندازهٔ بسته‌های شبکه در تونل |
| `stack` | `TunStack.mixed` | sing-box | مقدار `mixed`، `system` یا `gvisor`. در Android اثری ندارد |
| `strictRoute` | `true` | هستهٔ sing-box، در Windows و Linux | جلوگیری از دور زدن تونل توسط ترافیک |

<a id="per-app-proxy"></a>
## 16. پراکسی به تفکیک برنامه

فقط در Android و در حالت VPN. پلتفرم‌های دیگر این تنظیم را نادیده می‌گیرند.

```dart
final apps = await box.getInstalledApps();
print(apps.map((app) => app.name).join(', '));

await box.setPerAppProxyList(
  ['com.android.chrome'],
  PerAppProxyMode.include,
);
await box.setPerAppProxyMode(PerAppProxyMode.include);
await box.restart(); // only when connected
```

| حالت | رفتار |
|---|---|
| حالت `off` (پیش‌فرض) | همهٔ برنامه‌ها از تونل استفاده می‌کنند |
| `include` | فقط برنامه‌های فهرست از تونل استفاده می‌کنند |
| `exclude` | همهٔ برنامه‌ها به‌جز برنامه‌های فهرست از تونل استفاده می‌کنند |

حالت‌های `include` و `exclude` هر کدام فهرست خودشان را دارند. متد `getAppIcon` آیکون یک برنامه را به‌صورت PNG در قالب Base64 برمی‌گرداند.

اگر حالت `include` باشد و هیچ‌یک از برنامه‌های فهرست نصب نباشد، همهٔ برنامه‌ها از تونل استفاده می‌کنند و این موضوع در لاگ نوشته می‌شود.

<a id="geo-data"></a>
## 17. داده‌های جغرافیایی

گزینه‌های `directRegion` و `blockAds` و قاعده‌های دارای `geosite:` یا `geoip:` به فهرست‌هایی از دامنه‌ها و نشانی‌ها نیاز دارند. گزینه‌های پیش‌فرض به آن‌ها نیاز ندارند.

**هستهٔ Xray** دو فایل `geoip.dat` و `geosite.dat` را می‌خواند. پیش از اتصال با چنین گزینه‌ای، آن‌ها را دانلود کنید. در غیر این صورت اتصال با خطای `invalid_config` شکست می‌خورد. در دسکتاپ، نسخهٔ رسمی Xray هر دو فایل را در خود دارد و `initialize`، اگر هنوز فایلی نباشد، آن‌ها را نصب می‌کند. آنجا `update` فقط برای فایل‌های جدیدتر لازم است.

```dart
if (!await box.geoAssets.isInstalled()) {
  await box.geoAssets.update();
}
for (final file in await box.geoAssets.status()) {
  print('${file.name}: ${file.size} bytes, ${file.updatedAt}');
}
```

متد `update` اگر اتصالی در حال اجرا باشد از آن استفاده می‌کند. برای دانلود مستقیم، `throughProxy: false` را بدهید. هستهٔ در حال اجرا فایل‌های جدید را پس از راه‌اندازی دوباره می‌خواند.

این فایل‌ها از [Loyalsoldier/v2ray-rules-dat](https://github.com/Loyalsoldier/v2ray-rules-dat) گرفته می‌شوند. متد `setSources` نشانی‌ها را تغییر می‌دهد و `setSources(null)` آن‌ها را به حالت اول برمی‌گرداند:

```dart
await box.geoAssets.setSources({
  'geoip.dat': 'https://example.com/geoip.dat',
});
```

**هستهٔ sing-box** از این فایل‌ها استفاده نمی‌کند. فهرست‌های لازم را هنگام شروع، از طریق پراکسی دانلود می‌کند و نگه می‌دارد. اگر فهرستی هرگز دانلود نشده باشد و سرور در دسترس نباشد، sing-box شروع به کار نمی‌کند.

<a id="server-groups"></a>
## 18. گروه‌های سرور

با sing-box می‌توانید یک گروه در حال اجرا را بررسی کنید و تغییر دهید.

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.selector,
  engine: CoreEngine.singbox,
);
```

وقتی وضعیت `started` است:

```dart
final groups = await box.getOutboundGroups();
for (final group in groups) {
  await box.urlTestGroup(group.tag);
}
for (final group in await box.getOutboundGroups()) {
  print('${group.tag} uses ${group.selected}');
  for (final item in group.items) {
    print('${item.name} (${item.type}): ${item.delay} ms');
  }
  if (group.isSelectable) {
    await box.selectOutbound(group.tag, group.items.last.tag);
  }
}
```

متد `urlTestGroup` زمانی برمی‌گردد که تأخیرهای جدید ذخیره شده باشند. گروهی که `connectProfiles` می‌سازد تگ `proxy` دارد. تأخیر ‎-1 یعنی نتیجه‌ای وجود ندارد.

با Xray، متد `getOutboundGroups` فهرست خالی برمی‌گرداند، چون Xray سرور را خودش انتخاب می‌کند. متدهای `selectOutbound` و `urlTestGroup` خطایی با کد `unsupported` پرتاب می‌کنند.

<a id="platform-behaviour"></a>
## 19. رفتار در هر پلتفرم

### رفتار در Android

- **برنامهٔ خود شما بیرون از تونل است.** در حالت VPN، درخواست‌های برنامهٔ شما مستقیم به شبکه می‌روند، نه از طریق پراکسی. هسته‌ها به‌عنوان بخشی از برنامه اجرا می‌شوند و ترافیک آن‌ها نباید به تونل برگردد. اگر درخواستی از برنامهٔ شما باید از پراکسی بگذرد، از پورت محلی استفاده کنید.
- **اعلان.** هر اتصال یک اعلان با دکمهٔ توقف نشان می‌دهد. برای ترجمهٔ متن‌های آن، رشته‌های `v2ray_box_channel`، `v2ray_box_connecting`، `v2ray_box_connected` و `v2ray_box_stop` را در برنامهٔ خود تعریف کنید.
- **شروع پس از روشن شدن دستگاه.** با `AndroidOptions(startOnBoot: true)`، پس از روشن شدن دستگاه، آخرین اتصال دوباره شروع می‌شود. در حالت VPN، این کار به مجوز VPN از یک اتصال قبلی نیاز دارد.
- **قابلیت Always-on VPN.** تنظیمات سیستمی "Always-on VPN" و "Block connections without VPN" بدون کدنویسی کار می‌کنند. این دو از آخرین اتصال استفاده می‌کنند که باید در حالت VPN بوده باشد.
- **کاشی Quick Settings.** با `AndroidOptions(quickSettingsTile: true)`، کاربر می‌تواند کاشی‌ای اضافه کند که آخرین اتصال را قطع و وصل می‌کند. اگر آخرین اتصال یا مجوز وجود نداشته باشد، کاشی برنامه را باز می‌کند.
- **پایان پردازه.** اگر Android کل پردازه را ببندد، فقط always-on VPN اتصال را برمی‌گرداند.
- **تغییر شبکه.** وقتی دستگاه میان Wi-Fi و دادهٔ همراه جابه‌جا می‌شود، اتصال‌های باز بسته می‌شوند و برنامه‌ها دوباره وصل می‌شوند.

### رفتار در iOS

به یاد داشته باشید که هیچ‌کدام از این‌ها هنوز روی دستگاه اجرا نشده است؛ [بخش 2](#platform-status) را ببینید.

- **اتصال بر حسب نیاز (On demand).** با `IosOptions(onDemand: true)`، هر وقت ترافیکی باشد iOS تونل را دوباره شروع می‌کند، حتی پس از کرش یا راه‌اندازی دوبارهٔ دستگاه، تا زمانی که برنامهٔ شما اتصال را قطع کند.
- **قطع اضطراری (Kill switch).** با `IosOptions(killSwitch: true)`، همهٔ ترافیک باید از تونل بگذرد و وقتی تونل قطع است مسدود می‌شود. تا وقتی `bypassLan` روشن است، شبکهٔ محلی در دسترس می‌ماند. وقتی کاربر اتصال را قطع کند، iOS این انسداد را برمی‌دارد. برای بازگشت اتصال پس از کرش، آن را با `onDemand` ترکیب کنید.
- **هر دو گزینه** فقط در حالت VPN و از اتصال بعدی به بعد اعمال می‌شوند.
- **حالت پراکسی** هم نماد VPN را نشان می‌دهد. افزونه پورت‌های محلی را باز نگه می‌دارد، اما ترافیکی به تونل فرستاده نمی‌شود.
- **برنامهٔ Settings.** کاربر می‌تواند VPN را در برنامهٔ Settings روشن کند. در این صورت آخرین اتصال به کار می‌رود.
- **حافظه.** در iOS، حافظهٔ افزونه محدود است. اگر هسته از این حد فراتر برود، iOS آن را می‌بندد و برنامهٔ شما هشدار `core_crashed` را دریافت می‌کند. مصرف حافظه روی دستگاه هنوز اندازه‌گیری نشده است.
- **نسخهٔ هسته‌ها.** متد `getCoreInfo` نسخهٔ یک هسته را فقط پس از یک بار اجرای آن هسته می‌داند، مگر برای sing-box وقتی در خود برنامه لینک شده باشد.

### رفتار در دسکتاپ

بعضی از موارد این فهرست آزمایش نشده‌اند. هیچ چیز روی Windows اجرا نشده است. در macOS، حالت VPN با پنجرهٔ رمز عبور و تغییر DNS آن هرگز اجرا نشده است. در Linux، پنجرهٔ درخواست رمز `pkexec` هرگز نمایش داده نشده است. [بخش 2](#platform-status) را ببینید.

- **اتصال همراه با برنامه پایان می‌یابد.** هسته هرگز پس از برنامه زنده نمی‌ماند، حتی وقتی برنامه کرش کند یا به‌اجبار بسته شود.
- **تنظیمات سیستم بازگردانده می‌شود.** بسته، پراکسی سیستم و در macOS سرورهای DNS را هنگام پایان اتصال و هنگام بسته شدن اجباری برنامه بازمی‌گرداند. پس از قطع برق، `initialize` بعدی آن‌ها را بازمی‌گرداند.
- **حالت VPN به دسترسی مدیر سیستم نیاز دارد.** سیستم این دسترسی را در هر اتصال، هر `restart` و هر تغییر سرور می‌خواهد، چون هر یک از این‌ها هستهٔ جدیدی را اجرا می‌کند. اگر خود برنامه با root یا مدیر سیستم اجرا شود، یا در Linux وقتی هسته [اختیار](#linux-setup) ساختن تونل را داشته باشد، درخواستی نشان داده نمی‌شود.

  | سیستم | درخواست |
  |---|---|
  | macOS | پنجرهٔ رمز عبور. متن آن را `DesktopOptions.elevationPrompt` تعیین می‌کند |
  | Windows | پنجرهٔ User Account Control |
  | Linux | `pkexec` |

  اگر کاربر رد کند، برنامهٔ شما هشدار `elevation_denied` را دریافت می‌کند و وضعیت به `stopped` برمی‌گردد. آزمون‌های خودکار نمی‌توانند به این درخواست پاسخ دهند.
- **پراکسی سیستم.** در حالت پراکسی، بسته در طول اتصال پراکسی سیستم‌عامل را تنظیم می‌کند. فقط برنامه‌هایی که از این تنظیم پیروی می‌کنند از پراکسی استفاده می‌کنند. برای خاموش کردن آن، `ConfigOptions.systemProxy` را برابر `false` بگذارید.

  | سیستم | چه چیزی تغییر می‌کند |
  |---|---|
  | macOS | تنظیمات پراکسی همهٔ سرویس‌های شبکه، مانند Wi-Fi و Ethernet |
  | Windows | تنظیمات پراکسی کاربر فعلی |
  | Linux | تنظیمات پراکسی GNOME (`gsettings`) و KDE 5 و 6 (`kwriteconfig`) |

- **سیستم Linux بدون تنظیمات GNOME یا KDE.** قابلیت `PlatformCapability.systemProxy` وجود ندارد. اتصال شروع می‌شود و هشداری از نوع `unknown` می‌گوید که پراکسی سیستم تنظیم نشده است. باید پورت‌های محلی را در برنامه‌ها دستی تنظیم کرد.
- **تنظیم DNS در macOS.** در حالت VPN، بسته در طول اتصال سرورهای DNS همهٔ سرویس‌های شبکه را تنظیم می‌کند. در غیر این صورت، درخواست‌ها به یک سرور DNS در شبکهٔ محلی وارد تونل نمی‌شدند.
- **محدودیت‌های پراکسی سیستم در macOS.** تا وقتی VPN دیگری متصل است، macOS از تنظیمات پراکسی همان VPN استفاده می‌کند و پراکسی سیستم اثری ندارد. اگر پراکسی قبلی رمز عبور داشته باشد، بدون رمز عبور بازگردانده می‌شود.

<a id="security"></a>
## 20. امنیت

### محل ذخیرهٔ داده‌ها

| پلتفرم | آخرین اتصال، همراه با اطلاعات محرمانهٔ ورود | تنظیمات |
|---|---|---|
| Android | فضای خصوصی برنامه که هرگز جزو نسخهٔ پشتیبان نیست (`noBackupFilesDir/v2ray_box`) | همان پوشه |
| iOS | کانتینر App Group، با علامت مستثنا از نسخهٔ پشتیبان، قابل خواندن پس از نخستین باز شدن قفل دستگاه | همان پوشه |
| macOS، Windows، Linux | فایل `settings.json` در پوشهٔ داده. در macOS و Linux فقط خود کاربر می‌تواند این فایل را بخواند | همان فایل |

پوشهٔ داده در دسکتاپ، که در آن `<app>` نام فایل اجرایی برنامهٔ شماست:

| سیستم | پوشه |
|---|---|
| macOS | `~/Library/Application Support/<app>/v2ray_box` |
| Windows | `%LOCALAPPDATA%\<app>\v2ray_box` |
| Linux | پوشهٔ `$XDG_DATA_HOME/<app>/v2ray_box`، یا `~/.local/share/<app>/v2ray_box` |

گزینهٔ `DesktopOptions.dataDirectory` پوشهٔ دیگری را انتخاب می‌کند. در Windows پوشه‌ای را انتخاب کنید که کاربران دیگر نتوانند بخوانند، چون آنجا بسته به خود پوشه تکیه می‌کند.

- آخرین اتصال ذخیره می‌شود تا شروع اتصال بدون برنامهٔ شما ممکن باشد: پس از روشن شدن دستگاه، از کاشی، با always-on VPN، با on demand یا از برنامهٔ Settings. در دسکتاپ، `restart` پس از اجرای دوبارهٔ برنامه به آن نیاز دارد.
- تنظیمات هیچ سروری را در بر ندارد، اما `ConfigOptions` و از جمله `proxyPassword` را در خود دارد.
- در iOS، هستهٔ sing-box یک رونوشت از پیکربندی را برای خودش در همان پوشهٔ App Group نگه می‌دارد.
- در Android، پیکربندی‌ها از طریق حافظه به هسته می‌رسند و برای آن در فایلی نوشته نمی‌شوند.
- در دسکتاپ هم همین‌طور است، با یک استثنا: وقتی هسته از طریق درخواست دسترسی مدیر سیستم در حالت VPN شروع می‌شود، پیکربندی در یک فایل خصوصی در پوشهٔ `run` از پوشهٔ داده نوشته می‌شود. این فایل به محض اجرا شدن هسته حذف می‌شود.
- در دسکتاپ، پوشهٔ داده از نسخهٔ پشتیبان مستثنا نشده است.

### مشکل ‎#7 در نسخهٔ ‎1.x

نسخهٔ ‎1.x در Android، پیکربندی‌های دارای اطلاعات محرمانهٔ ورود را در پوشهٔ حافظهٔ خارجی برنامه می‌نوشت، جایی که نرم‌افزارهای دیگر می‌توانستند آن‌ها را بخوانند. نسخهٔ 2.0 از این پوشه استفاده نمی‌کند. نخستین `initialize` فایل‌هایی را که ‎1.x آنجا گذاشته است حذف می‌کند: `active_config.json`، `singbox_config.json` و `ping_*.json`. اگر برنامهٔ شما روی دستگاه‌هایی استفاده می‌شده که به آن‌ها اعتماد ندارید، تعویض اطلاعات ورود سرورها را در نظر بگیرید.

### توصیه‌ها

- لینک‌ها، پروفایل‌ها به‌صورت JSON و پیکربندی‌ها را در لاگ ننویسید. آن‌ها اطلاعات محرمانهٔ ورود را در خود دارند. در سطح‌های `info` و `debug`، لاگ هسته می‌تواند نشانی‌های بازدیدشده را هم نشان دهد.
- برای حالت VPN در دسکتاپ، `ipv6Mode` را برابر `Ipv6Mode.preferIpv4` بگذارید. با مقدار پیش‌فرض، ترافیک IPv6 می‌تواند تونل را دور بزند و نشانی واقعی کاربر را نشان دهد. جدول [بخش 15](#configuration-options) را ببینید.
- هنگام استفاده از `allowLan`، نام کاربری و رمز عبور تعیین کنید. در دسکتاپ و در حالت پراکسی، این کار به `systemProxy: false` هم نیاز دارد.
- با لینک‌های دارای `insecure=1` با احتیاط رفتار کنید. این لینک‌ها بررسی‌ای را که در برابر سرور جعلی محافظت می‌کند خاموش می‌کنند.
- همهٔ برنامه‌های دستگاه می‌توانند از پورت‌های محلی استفاده کنند. اگر این موضوع مشکل‌ساز است، نام کاربری و رمز عبور تعیین کنید، با همان محدودیت در دسکتاپ.

<a id="troubleshooting"></a>
## 21. عیب‌یابی

**یک لینک با sing-box کار می‌کند، اما Xray می‌گوید دیگر نمی‌تواند از بررسی گواهی صرف‌نظر کند.**
لینک `insecure=1` دارد. Xray این قابلیت را حذف کرده است. از sing-box استفاده کنید، هش گواهی (`pcs`) را به لینک اضافه کنید، یا اگر گواهی معتبر است `insecure` را حذف کنید.

**خطای `unsupported` برای سروری که با ‎1.x کار می‌کرد.**
هسته‌های فعلی بعضی قابلیت‌ها را کنار گذاشته‌اند. Xray دیگر روش‌های انتقال HTTP/2 و QUIC را ندارد و VLESS بدون رمزنگاری به نشانی‌های عمومی را نمی‌پذیرد. مقدار `unsupportedReason` را برای هر دو هسته چاپ کنید؛ [بخش 9](#protocol-support) را ببینید.

**خطای `core_missing` در Android، با اینکه فایل‌ها در پروژه هستند.**
- فایل `libsingbox.so` باید در `jniLibs/<abi>` باشد و `useLegacyPackaging` باید `true` باشد.
- نوع پردازندهٔ دستگاه باید یکی از انواعی باشد که هسته برای آن‌ها ساخته شده است.
- فایل `libxray.aar` مربوط به ‎1.x رابط دیگری دارد و مانند نبود هسته به حساب می‌آید. آن را دوباره بسازید.
- هستهٔ sing-box در حالت VPN به `libxray.aar` هم نیاز دارد.

**خطای `core_missing` در iOS.**
برنامه برای هستهٔ انتخاب‌شده افزونه‌ای ندارد. بررسی کنید که افزونه در Runner جاسازی (embed) شده و `V2RAY_BOX_ENGINE` روی تارگت آن تنظیم شده باشد.

**متد `initialize` در iOS با پیامی دربارهٔ App Group شکست می‌خورد.**
تارگت Runner یا provisioning profile آن این گروه را ندارد، یا برنامه نام گروه را نمی‌داند. مرحله‌های 5 و 6 را در [بخش 5](#ios-setup) ببینید.

**اتصال در iOS شروع می‌شود و با پیامی دربارهٔ App Group شکست می‌خورد.**
افزونه این گروه را ندارد. entitlements تارگت افزونه را بررسی کنید.

**برنامهٔ iOS یا افزونهٔ آن با پیام `cgo callback before cgo call` کرش می‌کند.**
هر دو هسته در یک برنامهٔ واحد لینک شده‌اند. برای هر هسته یک افزونه به کار ببرید. اگر `Libbox` را در Runner لینک می‌کنید، `LibXray` را آنجا لینک نکنید.

**اتصال با این پیام شکست می‌خورد که گزینه‌های مسیریابی به داده‌های جغرافیایی نیاز دارند.**
اول `geoAssets.update()` را صدا بزنید؛ [بخش 17](#geo-data) را ببینید.

**هستهٔ sing-box بار اول با `directRegion` یا `blockAds` شروع به کار نمی‌کند.**
هستهٔ sing-box باید فهرست‌هایش را از طریق نخستین سرور دانلود کند. اگر این سرور در دسترس نباشد، sing-box متوقف می‌شود. یک بار با سرور دیگری وصل شوید. پس از آن فهرست‌ها ذخیره شده‌اند.

**وضعیت `started` است، اما هیچ صفحه‌ای باز نمی‌شود.**
سرور را با `pingConnected` بررسی کنید. وضعیت `started` یعنی هسته در حال اجراست، نه اینکه سرور پاسخ می‌دهد. سپس `logLevel` را برابر `LogLevel.info` بگذارید و لاگ را بخوانید.

**سرویس DNS در Android با پیکربندی JSON خودم برای sing-box کار نمی‌کند.**
دو نکتهٔ [بخش 10](#raw-json) را ببینید.

**متد `ping` در iOS برای همهٔ سرورهای Hysteria2، TUIC یا WireGuard مقدار ‎-1 برمی‌گرداند.**
بدون [مرحلهٔ اختیاری](#ios-aux-core)، فقط آزمون TCP در دسترس است و این آزمون نمی‌تواند این سرورها را بیازماید.

**پروتکل Naive در Android کار نمی‌کند.**
نسخهٔ پیش‌فرض sing-box که برای Android ساخته می‌شود Naive را ندارد.

**حجم برنامه بیش از حد زیاد است.**
فقط یک هسته همراه برنامه بگذارید و فقط برای انواع پردازنده‌ای که لازم دارید بسازید. حجم‌ها را در [بخش 4](#android-setup) و [بخش 5](#ios-setup) ببینید.

**متد `checkConfigJson` در Android خطایی با کد `busy` پرتاب می‌کند.**
یک آزمون تأخیر با Xray در حال اجراست. پس از پایان آن دوباره تلاش کنید.

**خطای `core_missing` در دسکتاپ.**
دستور `dart run v2ray_box:setup` را برای آن پلتفرم اجرا کنید و برنامه را دوباره بسازید. اگر هسته‌ها نباشند، هنگام ساخت هشداری چاپ می‌شود.

**متد `getCoreInfo` می‌گوید هسته‌ای در دسترس نیست، با اینکه در برنامه هست.**
هسته نمی‌تواند روی این رایانه اجرا شود. نوع پردازنده (`--arch`) را بررسی کنید. در سیستم‌های Linux بدون glibc، مانند Alpine، نسخهٔ رسمی sing-box اجرا نمی‌شود.

**حالت VPN در macOS خطای `unsupported` پرتاب می‌کند.**
محیط App Sandbox روشن است. از حالت پراکسی استفاده کنید یا sandbox را خاموش کنید؛ [بخش 6](#macos-setup) را ببینید.

**متد `connect` در دسکتاپ و در حالت پراکسی خطای `unsupported` پرتاب می‌کند.**
در گزینه‌ها برای پورت‌های محلی نام کاربری و رمز تعیین شده و `systemProxy` روشن است. `systemProxy` را برابر `false` بگذارید یا نام کاربری و رمز را حذف کنید.

**اتصال در دسکتاپ با این پیام شکست می‌خورد که یک پورت در حال استفاده است.**
برنامهٔ دیگری از این پورت استفاده می‌کند. شمارهٔ دیگری انتخاب کنید یا `socksPort` و `httpPort` را برابر 0 بگذارید.

**در حالت VPN در دسکتاپ، یک وب‌سایت نشانی واقعی IPv6 کاربر را نشان می‌دهد.**
با گزینه‌های پیش‌فرض، IPv6 می‌تواند تونل را دور بزند. `ipv6Mode` را برابر `Ipv6Mode.preferIpv4` بگذارید؛ [بخش 15](#configuration-options) را ببینید.

**هستهٔ Xray در Linux در حالت VPN شروع به کار نمی‌کند.**
اگر پیام از systemd-resolved نام می‌برد، برنامهٔ `resolvectl` وجود ندارد یا کار نمی‌کند. systemd-resolved را نصب کنید یا از sing-box استفاده کنید.

**حالت VPN در Linux شکست می‌خورد و پنجرهٔ رمز عبور ظاهر نمی‌شود.**
بسته‌ای را که `pkexec` در آن است (`polkit` یا `policykit-1`) نصب کنید. نشست دسکتاپ به یک عامل polkit (polkit agent) هم نیاز دارد که پنجرهٔ درخواست را نشان دهد. راه جایگزین، استفاده از `setcap` است؛ [بخش 6](#linux-setup) را ببینید.

**در Linux، برنامه‌ها از پراکسی استفاده نمی‌کنند.**
بسته فقط می‌تواند پراکسی سیستم را برای GNOME و KDE تنظیم کند و بعضی برنامه‌ها از این تنظیم پیروی نمی‌کنند. نشانی `127.0.0.1` و پورت محلی را در تنظیمات آن برنامه وارد کنید، یا از حالت VPN استفاده کنید.

**سروری با نام دامنهٔ بین‌المللی وصل نمی‌شود.**
چنین نام‌هایی همان‌طور که نوشته شده‌اند منتقل می‌شوند. از شکلی استفاده کنید که با `xn--` شروع می‌شود.

<a id="migration"></a>
## 22. مهاجرت از نسخهٔ ‎1.x

### رفتارهای تغییرکرده

- متدها دیگر هنگام شکست `false` برنمی‌گردانند. آن‌ها `Future<void>` برمی‌گردانند و `V2rayBoxException` پرتاب می‌کنند.
- تنظیمات ‎1.x خوانده نمی‌شود. برنامه یک بار با گزینه‌های پیش‌فرض شروع می‌کند.
- پورت‌ها تغییر کرده‌اند: `mixedPort` به `socksPort` تبدیل شده و `httpPort` هم برای Xray اضافه شده است.
- پارامترهای `mux` و `mux-max-streams` در لینک نادیده گرفته می‌شوند. به‌جای آن‌ها از `ConfigOptions.mux` استفاده کنید.
- گزینه‌های `ConfigOptions` از اتصال بعدی به بعد اعمال می‌شوند و `restart` لینکی نمی‌گیرد.

### متدها

| 1.x | 2.0 |
|---|---|
| `initialize(notificationStopButtonText:, notificationIconName:)` | `initialize(notification: NotificationOptions(...))` |
| `connect(link, notificationTitle:)` | `connect(link)`، و `NotificationOptions.title` |
| `restart(link)` | متد `restart()`، یا برای سرور دیگر `connect(link)` |
| متدهای `setCoreEngine('singbox')`، `getCoreEngine()` به‌صورت متن | متدهای `setCoreEngine(CoreEngine.singbox)`، `getCoreEngine()` به‌صورت `CoreEngine` |
| متد `getCoreInfo()` به‌صورت map | `CoreInfo` |
| متدهای `watchAlerts()`، `watchLogs()`، `watchPingResults()` با map | `VpnAlert`، `LogEntry`، `PingResult` |
| `parseSubscription(link)` | `fetchSubscription(url)` یا `Subscription.parse(body)` |
| `parseConfig(link)` | متد `ProxyProfile.parse(link)`؛ برای بررسی توسط هسته، `buildConfig` و `checkConfigJson` |
| `formatConfig(json)` | `JsonEncoder.withIndent` از `dart:convert` |
| `availablePort()` | پورت 0 در `ConfigOptions` |
| `getPlatformVersion`، `proxyDisplayType`، `setLocale`، `generateSubscriptionLink`، `setClashMode` | حذف شده‌اند |

این متدها هنوز کار می‌کنند، اما منسوخ (deprecated) شده‌اند:

| منسوخ | جایگزین |
|---|---|
| `generateConfig(link)` | `buildConfig([ProxyProfile.parse(link)])` |
| `parseConfigLink(link)` | `ProxyProfile.parse(link)` |
| `isValidConfigLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `formatBytes(bytes)` | `VpnStats.formatBytes(bytes)` |
| `setPingTestUrl`، `getPingTestUrl` | `ConfigOptions.connectionTestUrl` |
| `setDebugMode`، `getDebugMode` | `ConfigOptions.logLevel` |
| `setNotificationTitle`، `setNotificationStopButtonText`، `setNotificationIcon` | `setNotificationOptions` |

متد `parseConfigLink` اکنون یک `ProxyProfile` برمی‌گرداند و `FormatException` پرتاب می‌کند.

### مدل‌ها

| 1.x | 2.0 |
|---|---|
| `VpnConfig`، `VpnConfig.fromLink(link)` | `ProxyProfile`، `ProxyProfile.parse(link)` |
| `VpnConfig.isValidLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `VpnConfig.server` | `ProxyProfile.address` |
| `VpnConfig.protocolDisplayName` | `ProxyProfile.protocol.displayName` |
| `VpnConfig.link` | `ProxyProfile.toLink()` |
| `VpnConfig.id`، `ping`، `isSelected` | این مقدارها را در برنامهٔ خودتان نگه دارید |

| کلاس `ConfigOptions` در ‎1.x | 2.0 |
|---|---|
| `blockAds`، `bypassLan` | `routing.blockAds`، `routing.bypassLan` |
| گزینه‌های `logLevel`، `ipv6Mode` به‌صورت متن | `LogLevel`، `Ipv6Mode` |
| `remoteDnsAddress`، `directDnsAddress` | گزینه‌های `dns.remote`، `dns.direct`. دومی باید یک نشانی IP باشد؛ `local` دیگر پذیرفته نمی‌شود |
| `enableFakeDns` | `dns.fakeDns` |
| `mixedPort` | گزینهٔ `socksPort`، و برای Xray گزینهٔ `httpPort` |
| `mtu`، `strictRoute` | گزینهٔ `tun.mtu` (پیش‌فرض 1500، قبلاً 9000)، `tun.strictRoute` |
| گزینهٔ `urlTestInterval` به ثانیه | گزینهٔ `connectionTestInterval` به‌صورت `Duration` |
| `allowConnectionFromLan` | `allowLan` |
| `setSystemProxy` | `systemProxy` |
| `enableTun` | `setServiceMode` |
| `resolveDestination`، `localDnsPort`، `enableClashApi`، `clashApiPort`، `enableDnsRouting` | حذف شده‌اند؛ خود بسته تصمیم می‌گیرد |

### پروژهٔ Android

1. سرویس‌های `com.example.v2ray_box.bg.VPNService` و `com.example.v2ray_box.bg.ProxyService` را از مانیفست خود حذف کنید.
2. مجوزهایی را که برای ‎1.x کپی کرده بودید، `usesCleartextTraffic` و، اگر برنامهٔ شما به آن نیاز ندارد، `QUERY_ALL_PACKAGES` را حذف کنید.
3. فایل‌های `libxray.aar` و `libsingbox.so` را با `dart run v2ray_box:setup android` دوباره بسازید. این دستور جای اسکریپت‌هایی را می‌گیرد که از `example/scripts/` کپی کرده بودید و به‌طور پیش‌فرض نسخه‌های ثابتی را می‌سازد.

### پروژهٔ iOS

1. حداقل نسخهٔ iOS را 15.0 بگذارید.
2. تارگت افزونهٔ قدیمی و `PacketTunnelProvider.swift` را حذف کنید. این دو با 2.0 کار نمی‌کنند. مطابق [بخش 5](#ios-setup)، برای هر هسته یک افزونه بسازید.
3. وابستگی `Libbox` را از تنظیمات پادها حذف کنید، از جمله قلاب (hook) درون Podfile که پیوندهای نمادین (symbolic link) می‌ساخت.
4. کلید `AppGroupIdentifier` در افزونه را با `V2rayBoxAppGroup` در `Info.plist` برنامه جایگزین کنید. گروه keychain دیگر لازم نیست.
5. فریم‌ورک‌ها را با `dart run v2ray_box:setup ios` دوباره بسازید. گزینه‌های `--apple-tool` و `--singbox-apple-dir` اسکریپت دیگر وجود ندارند.

### پروژهٔ macOS

1. فایل‌های اجرایی‌ای را که در `macos/Frameworks/` گذاشته بودید حذف کنید.
2. دستور `dart run v2ray_box:setup macos` را اجرا و پروژهٔ تغییرکردهٔ Xcode را کامیت کنید؛ [بخش 6](#macos-setup) را ببینید.
3. اگر entitlement مربوط به Network Extensions و تارگت packet tunnel را برای ‎1.x اضافه کرده بودید، آن‌ها را حذف کنید.
4. حالت را انتخاب کنید. نسخهٔ ‎1.x در macOS فقط حالت پراکسی داشت و حالت پراکسی همچنان پیش‌فرض دسکتاپ است. حالت VPN جدید است و رمز عبور مدیر سیستم را می‌خواهد: برای استفاده از آن `setServiceMode(VpnMode.vpn)` را صدا بزنید.

پشتیبانی از Windows و Linux در نسخهٔ 2.0 اضافه شده است.
