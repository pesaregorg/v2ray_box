[English](guide.md) | [فارسی](guide.fa.md) | Русский | [中文](guide.zh.md)

# Руководство по v2ray_box

Это руководство относится к `v2ray_box` 2.0. Краткий обзор см. в
[README](../README.md), список изменений — в
[журнале изменений](../CHANGELOG.md).

Пример приложения на телефоне с Android:

| | | | |
|---|---|---|---|
| ![Connected with Xray in VPN mode](images/android-connect.png) | ![Servers of a subscription with usage and delays](images/android-servers.png) | ![Routing, per-app proxy and options against blocking](images/android-settings.png) | ![Log, configuration, core versions and what the device supports](images/android-tools.png) |

## Содержание

1. [Основные понятия](#concepts)
2. [Состояние платформ](#platform-status)
3. [Установка](#installation)
4. [Настройка Android](#android-setup)
5. [Настройка iOS](#ios-setup)
6. [Настройка настольных платформ: macOS, Windows, Linux](#desktop-setup)
7. [Инициализация](#initialisation)
8. [Профили](#profiles)
9. [Поддержка протоколов и транспортов](#protocol-support)
10. [Подключение](#connecting)
11. [Статус, трафик, оповещения и журналы](#observation)
12. [Ошибки](#errors)
13. [Проверка задержки](#delay-tests)
14. [Подписки](#subscriptions)
15. [Параметры конфигурации](#configuration-options)
16. [Прокси для отдельных приложений](#per-app-proxy)
17. [Геоданные](#geo-data)
18. [Группы серверов](#server-groups)
19. [Поведение на разных платформах](#platform-behaviour)
20. [Безопасность](#security)
21. [Устранение неполадок](#troubleshooting)
22. [Переход с версии 1.x](#migration)

<a id="concepts"></a>
## 1. Основные понятия

### Два ядра

Подключение обслуживает одна из двух программ, которые называются ядрами:

- [Xray-core](https://github.com/XTLS/Xray-core), версия v26.12.22
- [sing-box](https://github.com/SagerNet/sing-box), версия v1.14.11

Приложение может поставляться с одним ядром или с обоими. Ядро выбирается для
каждого подключения.

| Выбирайте | Когда |
|---|---|
| Xray | Серверы используют XHTTP, mKCP, шифрование VLESS или MASQUE; нужна привязка к сертификату (certificate pinning); нужно распределять соединения между несколькими серверами |
| sing-box | Серверы используют TUIC, Hysteria 1, AnyTLS, Snell, SSH, Naive или ShadowTLS; ссылки требуют пропускать проверку сертификата; пользователи вручную выбирают сервер внутри работающей группы |

Большинство остальных серверов работает на обоих ядрах. Для конкретного сервера
ответ дает `ProxyProfile.supports`; см. [раздел 9](#protocol-support).

### Два режима

- **Режим VPN** (`VpnMode.vpn`, по умолчанию) направляет трафик всего устройства
  через туннель.
- **Режим прокси** (`VpnMode.proxy`) только открывает локальные порты SOCKS и
  HTTP. Приложения используют их через собственные настройки прокси. На
  настольных платформах пакет может также задать прокси операционной системы.

Локальные порты открыты в обоих режимах.

### Как устроен пакет

Share-ссылки, подписки и конфигурации ядер обрабатываются в Dart, один раз для
всех платформ. Платформенный код только запускает ядро, управляет туннелем и
сообщает статус, трафик и журналы.

| Платформа | Xray | sing-box | Туннель |
|---|---|---|---|
| Android | Библиотека внутри процесса приложения | Дочерний процесс | `VpnService` |
| iOS | Расширение туннеля (packet tunnel) | Второе расширение туннеля | Network Extension |
| macOS, Windows, Linux | Официальный исполняемый файл как дочерний процесс | Официальный исполняемый файл как дочерний процесс | Создается ядром, которому для этого нужны права администратора |

На Android дочерний процесс не может получить устройство туннеля. Поэтому в
режиме VPN с sing-box небольшой экземпляр Xray читает туннель и передает трафик
в sing-box через локальный порт. По этой причине sing-box в режиме VPN на
Android требует и библиотеку Xray.

<a id="platform-status"></a>
## 2. Состояние платформ

Версия 2.0 написана заново, и не все ее части запускались на реальных
устройствах. Перед выпуском приложения проверьте те сочетания, которые оно
использует.

Значения в столбце «Состояние»:

- **Эмулятор**: полностью отработало на эмуляторе Android, трафик дошел до
  сервера.
- **Mac**: то же самое, на одном Mac.
- **Контейнер**: то же самое, в контейнере Linux.
- **Частично**: отдельные части запускались, но весь путь целиком — ни разу.
- **Не запускалось**: код написан, но это сочетание не запускалось ни разу.

| Платформа | Режим | Ядро | Состояние | Подробности |
|---|---|---|---|---|
| Android | VPN | Xray | Эмулятор | Один эмулятор: API 37, arm64, 18 сквозных проверок. Один телефон: Android 16, arm64, ручное подключение в отладочной и релизной сборке примера приложения. Не запускалось: более старая версия Android, x86_64, IPv6 внутри туннеля |
| Android | VPN | sing-box | Эмулятор | То же, что выше |
| Android | Прокси | оба | Эмулятор | Только проверки на эмуляторе; на телефоне не запускалось |
| iOS | VPN | Xray | Не запускалось | Код ядра работал в симуляторе, вне расширения. Пример приложения собирается с обоими расширениями, но ни одно расширение ни разу не запускалось |
| iOS | VPN | sing-box | Не запускалось | То же, что выше |
| iOS | Прокси | оба | Не запускалось | Режим прокси использует то же расширение. Запускался только код ядра, в симуляторе |
| iOS | Проверка задержки и конфигурации в приложении | sing-box | Частично | Работало в симуляторе, но не на устройстве |
| macOS | Прокси | оба | Mac | arm64. Работало и в виде релизной сборки со встроенными официальными исполняемыми файлами. Системный прокси устанавливался и восстанавливался. Не запускалось: Mac с процессором Intel, подпись Developer ID, нотаризация |
| macOS | VPN | оба | Не запускалось | Туннелю нужен пароль администратора, и ни в одном тесте его не вводили |
| Windows | Прокси, VPN | оба | Не запускалось | Только модульные тесты с имитацией системы |
| Linux | Прокси | оба | Контейнер | arm64. Настройки прокси GNOME и KDE 6 устанавливались и восстанавливались. Не запускалось: x86_64, реальный сеанс рабочего стола |
| Linux | VPN | оба | Контейнер | arm64. Работало от имени root, с file capabilities и с `sudo`. Не запускалось: x86_64, запрос `pkexec`, реальный systemd-resolved, реальный сеанс рабочего стола |

IPv6 внутри туннеля не проверялся ни на одной платформе.

Создаваемые конфигурации проверялись отдельно. Для каждого протокола из
[раздела 9](#protocol-support), если в таблице не указано иное, клиентская
конфигурация запускалась с настоящим ядром на macOS в режиме прокси и передавала
трафик через локальный тестовый сервер, на котором работал настоящий Xray или
sing-box (либо SSH-сервер macOS).

<a id="installation"></a>
## 3. Установка

Требования: Flutter 3.38.0 или новее и Dart 3.10.4 или новее.

```bash
flutter pub add v2ray_box
```

Ядра не входят в состав пакета. Их добавляет инструмент из пакета. Запустите его
в корневой папке приложения, по одному разу для каждой платформы приложения:

```bash
dart run v2ray_box:setup android # or ios, macos, windows, linux
```

| Платформа | Что делает инструмент |
|---|---|
| `android`, `ios` | Собирает ядра из исходного кода |
| `macos`, `windows`, `linux` | Скачивает официальные выпуски ядер и изменяет проект так, чтобы они вошли в приложение |

На любой платформе `--core xray` или `--core sing-box` выбирает одно ядро. Без
этой опции вы получите оба. `dart run v2ray_box:setup --help` выводит все опции.

Запускайте инструмент заново после каждого обновления пакета. Файлы ядер большие,
и хранить их в Git не следует, поэтому запускайте инструмент на каждом
компьютере, где собирается приложение, в том числе на сервере сборки.

Для Android и iOS инструмент запускает скрипты Bash. Они запускались только на
macOS. Опции после `--` передаются этим скриптам. Без `--core` их получают оба
скрипта, поэтому для опции, известной только одному из них, нужен `--core`:

```bash
dart run v2ray_box:setup android -- --android-abis arm64-v8a
dart run v2ray_box:setup android --core xray -- --libxray-ref v26.12.22
```

<a id="android-setup"></a>
## 4. Настройка Android

Минимальная версия Android: 7.0 (API 24).

1. **Соберите ядра.** Понадобятся Git, Go, Python 3, `unzip`, JDK и Android SDK
   с NDK. Go сам скачивает точно ту версию инструментария, которая нужна.

   ```bash
   dart run v2ray_box:setup android
   ```

   | Ядро | Результат |
   |---|---|
   | Xray | `android/app/libs/libxray.aar` |
   | sing-box | `android/app/src/main/jniLibs/<abi>/libsingbox.so` |

   Опции скриптов сборки, после `--`:

   | Опция | Ядро | Значение | По умолчанию |
   |---|---|---|---|
   | `--android-abis <csv>` | оба | Типы процессоров, для которых выполняется сборка | `arm64-v8a,x86_64` |
   | `--android-api <level>` | оба | Минимальный уровень API | `24` |
   | `--libxray-ref <ref>` | Xray | Тег, ветка или коммит libXray | `v26.12.22` |
   | `--singbox-ref <ref>` | sing-box | Тег, ветка или коммит sing-box | `v1.14.11` |
   | `--tags <csv>` | sing-box | Теги сборки sing-box | теги официальной сборки sing-box для Android |

   Приложение может поставляться только с одним ядром. Если это Xray, работают
   оба режима. Если это sing-box, работает только режим прокси, потому что
   sing-box в режиме VPN требует еще и `libxray.aar`.

2. **Измените `android/app/build.gradle.kts`.**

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

3. **Не изменяйте манифест.** Пакет сам объявляет свои службы и разрешения. Не
   копируйте их в свое приложение и не добавляйте `usesCleartextTraffic`.

4. **Собирайте приложение только для тех типов процессоров, для которых есть
   ядра.**

   ```bash
   flutter build appbundle --target-platform android-arm64,android-x64
   ```

Не храните собранные файлы ядер в Git. Они большие, и их можно собрать заново.

### Размер ядер на Android

При сборке для arm64 с опциями по умолчанию `libsingbox.so` занимает около 71 МБ,
а библиотека Xray — около 32 МБ. В сжатом виде — около 24 МБ и 13 МБ. Если
sing-box вашему приложению не нужен, не включайте его.

### Google Play

- **Декларация VPN.** Google Play требует, чтобы для каждого приложения,
  использующего `VpnService`, была заполнена форма декларации в Play Console, а
  использование `VpnService` было описано на странице приложения в магазине.
  Трафик между устройством и VPN-сервером должен быть зашифрован. См.
  [требования Google](https://support.google.com/googleplay/android-developer/answer/12564964).
- **Декларация активных служб.** Google Play требует декларировать типы активных
  служб (foreground service), которые использует приложение. Пакет использует
  `systemExempted` в режиме VPN и `specialUse` в режиме прокси. См.
  [описание Google](https://support.google.com/googleplay/android-developer/answer/13392821).
  Приложение, которое никогда не использует режим прокси, может удалить второе
  разрешение из своего манифеста:

  ```xml
  <manifest xmlns:android="http://schemas.android.com/apk/res/android"
      xmlns:tools="http://schemas.android.com/tools">
      <uses-permission
          android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE"
          tools:node="remove" />
  </manifest>
  ```

- **`QUERY_ALL_PACKAGES`.** Пакет не объявляет это разрешение. `getInstalledApps`
  и без него возвращает все приложения, у которых есть значок в лаунчере. Если
  вашему приложению нужны все пакеты, объявите разрешение в собственном манифесте
  и обоснуйте его в Play Console.

<a id="ios-setup"></a>
## 5. Настройка iOS

Минимальная версия iOS: 15.0. Плагин поддерживает CocoaPods и Swift Package
Manager.

На iOS VPN работает в отдельной программе — расширении туннеля (packet tunnel
extension). Два ядра нельзя скомпоновать в одно расширение: такое сочетание
аварийно завершается при запуске. **Поэтому приложению с обоими ядрами нужны две
цели (target) расширений.** Приложению с одним ядром нужна одна.

В iOS Simulator туннель не работает. Нужны физическое устройство и платная
учетная запись разработчика Apple. С бесплатным Apple ID нельзя подписать
приложение с возможностью Network Extension.

1. **Соберите ядра.** Понадобятся Xcode и Go 1.21 или новее.

   ```bash
   dart run v2ray_box:setup ios
   ```

   Чтобы собрать одно ядро, добавьте `--core xray` или `--core sing-box`.
   Результат — `ios/Frameworks/LibXray.xcframework` (около 116 МБ на диске) и
   `ios/Frameworks/Libbox.xcframework` (около 382 МБ на диске). Не храните их в
   Git. Опции скриптов `--libxray-ref` (Xray) и `--singbox-ref` (sing-box)
   выбирают другую версию. Переменная окружения `CORE_GOPROXY` задает другой
   прокси модулей Go.

2. **Проверьте исходные файлы расширений.** Та же команда скопировала их в
   `ios/XrayTunnel/` и `ios/SingboxTunnel/`. Приложение и расширение должны
   соответствовать друг другу, поэтому копируйте исходные файлы заново после
   каждого обновления пакета. Инструмент делает это при каждом запуске. Чтобы
   скопировать файлы без сборки ядер:

   ```bash
   dart run v2ray_box:setup ios --sources-only
   ```

   Используйте ту же опцию `--core`, что и на шаге 1. Существующие `Info.plist` и
   файл entitlements не перезаписываются.

3. **Создайте цели расширений в Xcode.** Сделайте это по одному разу для каждого
   ядра. Выберите File > New > Target > Network Extension, затем тип провайдера
   Packet Tunnel и язык Swift. Назовите цель `XrayTunnel` или `SingboxTunnel`.
   Удалите созданный файл Swift и добавьте в цель файлы из скопированной папки.
   Никогда не добавляйте `XrayTunnel.swift` и `SingboxTunnel.swift` в одну и ту
   же цель.

   Задайте для цели следующие параметры сборки (пример для Xray):

   | Параметр | Значение |
   |---|---|
   | iOS Deployment Target | `15.0` |
   | `INFOPLIST_FILE` | `XrayTunnel/Info.plist` |
   | `GENERATE_INFOPLIST_FILE` | `NO` |
   | `CODE_SIGN_ENTITLEMENTS` | `XrayTunnel/PacketTunnel.entitlements` |
   | `V2RAY_BOX_ENGINE` | `xray` или `singbox` |
   | `DEAD_CODE_STRIPPING` | `YES` (без этого Libbox не компонуется) |

   Убедитесь, что `Info.plist` не указан в фазе сборки Copy Bundle Resources.

   Создайте файл `ios/Flutter/Tunnel.xcconfig` с единственной строкой,
   приведенной ниже, и выберите его как базовую конфигурацию цели расширения:

   ```text
   #include "Generated.xcconfig"
   ```

   Так расширение получает номер версии приложения. Не используйте здесь
   `Debug.xcconfig` или `Release.xcconfig`: с CocoaPods они компонуют pod-модули
   приложения в расширение.

4. **Подключите фреймворк.** Добавьте фреймворк в цель соответствующего
   расширения с вариантом **Do Not Embed**. Затем задайте для цели Other Linker
   Flags:

   | Цель | Фреймворк | Other Linker Flags |
   |---|---|---|
   | `XrayTunnel` | `LibXray.xcframework` | `-lresolv` |
   | `SingboxTunnel` | `Libbox.xcframework` | `-lresolv -lc++ -framework CoreText -framework UIKit` |

5. **Настройте App Group.** Приложение и его расширения обмениваются данными
   через App Group.
   - Добавьте на уровне проекта параметр сборки `V2RAY_BOX_APP_GROUP` со
     значением вида `group.com.example.app`.
   - Для Runner и для каждого расширения добавьте возможности (capabilities) App
     Groups (с этой группой) и Network Extensions (с Packet Tunnel).
   - В файле entitlements цели Runner нужны те же два ключа, что и в
     скопированном `PacketTunnel.entitlements`.

6. **Сообщите приложению имя группы.** Добавьте в `ios/Runner/Info.plist`:

   ```xml
   <key>V2rayBoxAppGroup</key>
   <string>$(V2RAY_BOX_APP_GROUP)</string>
   ```

   Вместо этого можно передать `IosOptions(appGroup: ...)` в `initialize`. Пакет
   сам находит расширения. В `IosOptions` можно также указать их идентификаторы
   пакетов (bundle identifier).

7. **Проверьте фазы сборки Runner.** «Embed Foundation Extensions» должна стоять
   выше «Thin Binary». Иначе Xcode сообщит о циклической зависимости.

<a id="ios-aux-core"></a>
### Дополнительно: проверка задержки и конфигурации внутри приложения

Без этого шага `ping` на iOS измеряет только время установки TCP-соединения, а
`checkConfigJson` выдает ошибку с кодом `unsupported`. Этот шаг увеличивает
приложение примерно на 80 МБ.

1. Выполните `dart run v2ray_box:setup ios --sources-only --aux` с той же опцией
   `--core`, что и раньше. Команда создаст `ios/Runner/V2rayBoxAux/`. Добавьте
   файлы из этой папки в цель Runner. Для этого шага нужен `Libbox.xcframework`,
   даже если приложение использует только Xray.
2. Подключите `Libbox.xcframework` к Runner с вариантом **Do Not Embed** и
   задайте для Runner флаги компоновщика цели `SingboxTunnel`.
3. Зарегистрируйте ядро в `AppDelegate` до регистрации плагинов:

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

Внутри приложения может работать только sing-box. Серверы, которым нужен Xray,
на iOS по-прежнему проверяются по TCP.

### App Store

В разделе 5.4
[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
есть правила для VPN-приложений. Среди них: учетная запись разработчика должна
принадлежать организации; приложение должно сообщать на экране, какие данные
пользователя оно собирает, до того как пользователь сможет воспользоваться
сервисом; для территорий, где требуется лицензия, ее нужно указать в примечаниях
для проверки.

<a id="desktop-setup"></a>
## 6. Настройка настольных платформ: macOS, Windows, Linux

У трех настольных платформ общая реализация на Dart. Она запускает официальные
исполняемые файлы `xray` и `sing-box` как дочерние процессы. Кода плагина на C++
или Swift здесь нет. Что уже запускалось, указано в
[разделе 2](#platform-status).

<a id="desktop-cores"></a>
### Добавление ядер

Запустите инструмент для каждой настольной платформы приложения до
`flutter build` или `flutter run`:

```bash
dart run v2ray_box:setup macos # or windows, linux
```

| Опция | Значение | По умолчанию |
|---|---|---|
| `--core xray` или `--core sing-box` | Добавить только одно ядро | оба |
| `--arch x64`, `--arch arm64` или `--arch universal` | Тип процессора. `universal` есть только для macOS | macOS: `universal`; Windows и Linux: тип процессора этого компьютера |
| `--force` | Скачать заново | выключено |

Инструмент делает две вещи:

1. Скачивает официальные выпуски, проверяет их значения SHA-256 и помещает файлы
   в `<platform>/cores`. Git игнорирует эту папку.
2. Один раз изменяет проект приложения, чтобы каждая сборка копировала ядра в
   приложение. Закоммитьте это изменение.

| Платформа | Измененный файл | Где находятся ядра в собранном приложении |
|---|---|---|
| macOS | `macos/Runner.xcodeproj/project.pbxproj` | `Contents/Helpers` |
| Windows | `windows/CMakeLists.txt` | папка `cores` рядом с исполняемым файлом |
| Linux | `linux/CMakeLists.txt` | папка `cores` рядом с исполняемым файлом |

Если папки `<platform>/cores` нет, приложение все равно соберется, но с
предупреждением. Подключение тогда завершится ошибкой `core_missing`.

### Параметры

У `DesktopOptions` три поля:

| Поле | Значение | По умолчанию |
|---|---|---|
| `coreDirectory` | Папка, в которой исполняемые файлы `xray` и `sing-box` ищутся в первую очередь. Ядро, которого там нет, берется из приложения | нет |
| `dataDirectory` | Папка для настроек, геоданных и кэша ядер | папка текущего пользователя; см. [раздел 20](#security) |
| `elevationPrompt` | macOS: текст запроса пароля в режиме VPN | предложение на английском языке с названием приложения |

```dart
await box.initialize(
  desktop: const DesktopOptions(
    elevationPrompt: 'Example VPN needs your password to start the tunnel.',
  ),
);
```

<a id="macos-setup"></a>
### macOS

- **Размер.** По умолчанию собирается универсальное приложение для Apple silicon
  и Intel. Ядра тогда занимают около 67 МБ (Xray) и 151 МБ (sing-box).
  `--arch arm64` уменьшает этот объем вдвое, но на компьютерах Mac с процессором
  Intel ядра работать не будут.
- **Подпись.** Фаза сборки подписывает ядра с тем же удостоверением (signing
  identity), что и ваше приложение, и с включенным hardened runtime. Вам ничего
  делать не нужно. Подпись Developer ID и нотаризация не проверялись.
- **App Sandbox.** В новых проектах Flutter режим App Sandbox включен. В нем
  работает только режим прокси без системного прокси, а режим VPN завершается
  ошибкой `unsupported`. Для режима VPN и системного прокси установите
  `com.apple.security.app-sandbox` в `false` в файлах
  `macos/Runner/DebugProfile.entitlements` и
  `macos/Runner/Release.entitlements`. Такое приложение нельзя опубликовать в Mac
  App Store.
- **Если песочница нужна.** Добавьте в оба файла
  `com.apple.security.network.client` и `com.apple.security.network.server` со
  значением `true`. В приложении выберите `VpnMode.proxy` и установите
  `ConfigOptions.systemProxy` в `false`.
- **Без сетевого расширения.** На macOS приложению не нужны ни entitlement
  Network Extensions, ни цель Packet Tunnel.

<a id="windows-setup"></a>
### Windows

- Инструмент добавляет также `wintun.dll`, необходимый для режима VPN, и
  `libcronet.dll` из sing-box. Они лежат рядом с ядрами.
- В режиме VPN появляется запрос контроля учетных записей (UAC).
- На Windows пока ничего не запускалось. Перед выпуском приложения сами проверьте
  режим прокси, системный прокси и режим VPN.

<a id="linux-setup"></a>
### Linux

- **Для запуска инструмента** нужен `unzip`.
- **Библиотека C.** Официальный sing-box требует glibc. На Alpine Linux он не
  работает.
- **Режим VPN** запускает ядро через `pkexec`, который запрашивает пароль. Он
  входит в пакет `polkit`, а в некоторых системах — в `policykit-1`.
- **Режим VPN без запроса пароля.** Дайте ядрам право создавать туннель,
  например в установочном скрипте вашего пакета:

  ```bash
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/xray
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/sing-box
  ```

  После этого любой пользователь компьютера сможет запускать эти ядра с таким
  правом. Пакет проверяет наличие права программой `getcap`, которую ищет в
  `PATH`, в `/usr/sbin` и в `/sbin`. Если найти ее не удается, используется
  `pkexec`. С Xray система может все же запросить разрешение на изменение
  настроек DNS.
- **Xray в режиме VPN требует systemd-resolved** и его программу `resolvectl`. В
  некоторых системах, например в Debian, они не установлены по умолчанию. Без них
  запуск завершается ошибкой, в сообщении которой sing-box указан как
  альтернатива. Для sing-box они не нужны.
- **AppImage.** Файлы в смонтированном AppImage может читать только его
  пользователь. Поэтому `pkexec`, вероятно, не сможет запустить из него ядра. Это
  не проверялось. Лучше используйте пакет deb, rpm или tar.

<a id="core-licences"></a>
### Лицензии ядер

sing-box распространяется по лицензии GPL-3.0-or-later, а Xray-core — по MPL-2.0.
Лицензия MIT этого пакета этого не меняет. Распространяя приложение с ядром, на
любой платформе, вы обязаны соблюдать лицензию этого ядра. Проверьте это до
публикации, прежде всего для sing-box: GPL содержит также правила об исходном
коде, который вы обязаны предоставлять.

На настольных платформах инструмент добавляет в приложение файлы лицензий:
`LICENSE-xray`, `LICENSE-sing-box` и, на Windows, `LICENSE-Wintun`. На macOS они
находятся в `Contents/Resources`, на Windows и Linux — в `cores`. На Android и
iOS добавьте их сами.

<a id="initialisation"></a>
## 7. Инициализация

Вызовите `initialize` один раз, до всех остальных методов.

```dart
import 'package:v2ray_box/v2ray_box.dart';

final box = V2rayBox();

await box.initialize(
  notification: const NotificationOptions(stopButtonText: 'Disconnect'),
  android: const AndroidOptions(quickSettingsTile: true),
  ios: const IosOptions(onDemand: true),
);
```

`V2rayBox()` всегда возвращает один и тот же объект. `V2rayBox.instance` — это
тот же объект. Повторный вызов `initialize` безопасен.

| Параметр | Сохраняется между запусками приложения | Содержимое |
|---|---|---|
| `notification` | Да. Не указывайте, чтобы оставить сохраненное значение | Уведомление на Android |
| `options` | Да. Не указывайте, чтобы оставить сохраненное значение | `ConfigOptions`; см. [раздел 15](#configuration-options) |
| `android` | Нет. Передавайте при каждом запуске | `AndroidOptions` |
| `ios` | Нет. Передавайте при каждом запуске | `IosOptions` |
| `desktop` | Нет. Передавайте при каждом запуске | `DesktopOptions` |

`NotificationOptions` (Android):

| Поле | По умолчанию | Значение |
|---|---|---|
| `title` | имя профиля | Заголовок уведомления |
| `stopButtonText` | «Stop» | Надпись на кнопке остановки |
| `iconName` | значок приложения | Имя ресурса drawable без расширения |
| `showSpeed` | `true` | Показывать в тексте текущую скорость |

Позже их можно изменить с помощью `setNotificationOptions`.

`AndroidOptions`:

| Поле | По умолчанию | Значение |
|---|---|---|
| `startOnBoot` | `false` | Восстанавливать последнее подключение после запуска устройства |
| `quickSettingsTile` | `false` | Предоставлять плитку Quick Settings, которая включает и выключает последнее подключение |
| `askNotificationPermission` | `true` | Запрашивать разрешение на уведомления на Android 13 и новее при запуске подключения. Установите `false`, если приложение запрашивает его само |

`IosOptions`:

| Поле | По умолчанию | Значение |
|---|---|---|
| `appGroup` | `V2rayBoxAppGroup` в `Info.plist` | App Group, общая с расширениями |
| `xrayTunnelBundleId`, `singboxTunnelBundleId` | определяются по приложению | Идентификаторы пакетов расширений |
| `vpnDescription` | отображаемое имя приложения | Имя VPN в приложении «Настройки» |
| `onDemand` | `false` | Разрешить iOS самостоятельно восстанавливать туннель |
| `killSwitch` | `false` | Блокировать трафик, когда туннель не работает |

Для сохраняемых настроек подключения есть отдельные методы:

| Настройка | По умолчанию | Методы |
|---|---|---|
| Ядро | `CoreEngine.xray` | `getCoreEngine`, `setCoreEngine` |
| Режим | `VpnMode.vpn` на Android и iOS, `VpnMode.proxy` на macOS, Windows и Linux | `getServiceMode`, `setServiceMode` |
| Параметры | `ConfigOptions()` | `configOptions`, `setConfigOptions` |

Они действуют начиная со следующего подключения. Чтобы применить новые параметры
к работающему подключению, вызовите `restart`.

Чтобы узнать возможности текущего устройства, вызовите `getCoreInfo`:

```dart
final info = await box.getCoreInfo();
print('Xray: ${info.xray.available}, ${info.xray.version}');
print('sing-box: ${info.singbox.available}, ${info.singbox.version}');

if (!info.supports(PlatformCapability.vpn)) {
  await box.setServiceMode(VpnMode.proxy);
}
```

| Возможность | Значение |
|---|---|
| `PlatformCapability.vpn` | Режим VPN работает |
| `PlatformCapability.proxy` | Режим прокси работает |
| `PlatformCapability.perApp` | Прокси для отдельных приложений работает |
| `PlatformCapability.systemProxy` | Пакет может задать прокси операционной системы |
| `PlatformCapability.auxXray`, `PlatformCapability.auxSingbox` | Для проверки задержки можно запустить второй экземпляр этого ядра |

Если приложение поставляется только с одним ядром, выберите его с помощью
`setCoreEngine` и не показывайте пользователю настройку ядра.

<a id="profiles"></a>
## 8. Профили

`ProxyProfile` описывает один сервер. Он не зависит от ядра.

### Чтение share-ссылки

```dart
final profile = ProxyProfile.parse(link); // throws FormatException
print('${profile.name}: ${profile.protocol.displayName}');
print('${profile.address}:${profile.port}');

final maybe = ProxyProfile.tryParse(link); // null instead of an error
```

| Протокол | Схемы | Формат | Порт по умолчанию |
|---|---|---|---|
| VLESS | `vless` | `vless://uuid@host:port?...#name` | нет |
| VMess | `vmess` | `vmess://` с JSON в Base64 или `vmess://uuid@host:port?...#name` | нет |
| Trojan | `trojan` | `trojan://password@host:port?...#name` | 443 |
| Shadowsocks | `ss` | `ss://base64(method:password)@host:port?plugin=...#name`, а также старый формат, целиком в Base64 | нет |
| Hysteria2 | `hysteria2`, `hy2` | `hy2://password@host:port?...#name` | 443 |
| Hysteria 1 | `hysteria`, `hy` | `hysteria://host:port?auth=...#name` | 443 |
| TUIC v5 | `tuic` | `tuic://uuid:password@host:port?...#name` | 443 |
| WireGuard | `wireguard`, `wg` | `wireguard://privatekey@host:port?publickey=...&address=...#name` | 51820 |
| SSH | `ssh` | `ssh://user:password@host:port?pk=...&hk=...#name` | 22 |
| SOCKS | `socks`, `socks4`, `socks4a`, `socks5`, `socks5h` | `socks://user:password@host:port#name`; часть с данными пользователя может быть в Base64 | нет |
| HTTP-прокси | `http`, `https` | `https://user:password@host:port#name`, без пути | нет |
| AnyTLS | `anytls` | `anytls://password@host:port?...#name` | 443 |
| Naive | `naive`, `naive+https`, `naive+quic` | `naive+https://user:password@host:port#name` | 443 |
| Snell | `snell` | `snell://psk@host:port?version=...#name` | нет |
| MASQUE | `masque` | `masque://host:port?...#name` | 443 |

Ссылка `http` или `https` без порта либо с путем — это обычный веб-адрес, и она
отклоняется.

Общие параметры:

| Параметр | Значение |
|---|---|
| `type` | Транспорт: `tcp`, `ws`, `grpc`, `httpupgrade`, `xhttp`, `kcp`, `http`, `quic` |
| `security` | `none`, `tls` или `reality` |
| `sni`, `alpn`, `fp` | Имя сервера TLS, протоколы и отпечаток браузера |
| `pbk`, `sid`, `spx`, `pqv` | Открытый ключ REALITY, короткий идентификатор (short ID), путь spider и ключ ML-DSA-65 |
| `insecure` или `allowInsecure` | Пропускать проверку сертификата |
| `pcs`, `vcn` | Принимаемые хеши сертификатов и имена сертификатов (только Xray) |
| `ech` | Encrypted Client Hello |
| `host`, `path`, `serviceName`, `mode`, `extra` | Настройки транспорта |
| `fm` | Объект Xray `finalmask` в формате JSON |
| `mport`, `hop-interval` | Смена портов (port hopping) в Hysteria |
| `plugin` | Плагин Shadowsocks |

Регистр букв, а также `-` и `_` в именах параметров не имеют значения.

### Создание профиля в коде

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

Значения, относящиеся только к одному протоколу, находятся в `options`. Имена
ключей содержит класс `ProfileOption`, например `ProfileOption.flow` и
`ProfileOption.method`.

### Хранение профилей

Пакет не хранит список серверов. Это задача вашего приложения. Используйте
`toJson` и `ProxyProfile.fromJson`. Они сохраняют все, в том числе то, что нельзя
передать в share-ссылке, например цепочку серверов.

`toLink` выбрасывает `UnsupportedError` для `ProxyProtocol.custom` и
`ProxyProtocol.shadowtls`, у которых нет формата ссылки.

Профили содержат пароли и ключи, поэтому храните их в надежном месте.
`ProxyProfile.toString` не выводит учетные данные.

### Чтение нескольких профилей

```dart
final found = ProxyProfile.parseAll(text);
```

`parseAll` принимает share-ссылки, по одной в строке, тот же текст в Base64,
конфигурацию sing-box, конфигурацию Xray и список конфигураций Xray. Записи,
которые не удается прочитать, пропускаются.

Из конфигурации ядра берутся сервер, транспорт и настройки безопасности.
Локальные настройки, такие как `sockopt` или `multiplex`, отбрасываются.
Исходящее подключение (outbound), которое `ProxyProfile` не может описать,
становится профилем с протоколом `ProxyProtocol.custom`. Он работает только на
том ядре, для которого был написан.

Файлы Clash YAML, файлы WireGuard `.conf` и ссылки `ssr://` не поддерживаются.

### JSON ядра

О том, как запустить полную конфигурацию ядра без изменений, см.
[раздел 10](#raw-json). Чтобы посмотреть конфигурацию, которую создал бы пакет:

```dart
final json = box.buildConfig([profile], engine: CoreEngine.singbox);
```

`checkConfigJson` спрашивает у ядра, корректна ли конфигурация. Пустой текст
означает, что она корректна.

```dart
final problem = await box.checkConfigJson(json);
if (problem.isNotEmpty) print(problem);
```

На iOS для этого нужен [дополнительный шаг](#ios-aux-core) настройки, и работает
это только с sing-box.

<a id="protocol-support"></a>
## 9. Поддержка протоколов и транспортов

```dart
if (!profile.supports(CoreEngine.xray)) {
  print(profile.unsupportedReason(CoreEngine.xray));
}
```

Подключение к серверу, с которым выбранное ядро работать не может, сразу
завершается ошибкой с кодом `unsupported`. В сообщении указана причина и, как
правило, ядро, которое подходит.

### Протоколы

| Протокол | Xray | sing-box | Примечания |
|---|---|---|---|
| VLESS | Да | Да | |
| VLESS с flow Vision | Да | Да | |
| VLESS с шифрованием (ML-KEM-768) | Да | Нет | |
| VMess | Да | Да | |
| Trojan | Да | Да | |
| Shadowsocks, шифры AEAD и 2022 | Да | Да | |
| Shadowsocks с транспортом или TLS | Да | Нет | |
| Shadowsocks с simple-obfs в режиме HTTP | Да | Да | |
| Shadowsocks с v2ray-plugin или ShadowTLS | Нет | Да | |
| Hysteria2 | Да | Да | Включая Salamander, Gecko и смену портов |
| Hysteria 1 | Нет | Да | |
| TUIC v5 | Нет | Да | |
| WireGuard | Да | Да | sing-box: см. примечание ниже |
| SSH | Нет | Да | |
| SOCKS5 | Да | Да | |
| SOCKS4, SOCKS4a | Нет | Да | |
| Прокси HTTP и HTTPS | Да | Да | |
| AnyTLS | Нет | Да | |
| Snell v4, v6 | Нет | Да | |
| Naive | Нет | Да | Не проверялось. В сборке sing-box для Android его нет |
| MASQUE | Да | Нет | Вариант WARP проверялся только самим ядром, без трафика |
| AmneziaWG | Нет | Нет | |

Примечание о WireGuard с sing-box: в тестах на macOS рукопожатие с сервером на
том же Mac не завершалось, если трафик не шел через detour `direct`. Причина
неизвестна. Проверьте это сочетание с удаленным сервером на iOS и macOS, прежде
чем полагаться на него.

### Транспорты

| Транспорт | Значение в ссылке | Xray | sing-box |
|---|---|---|---|
| TCP (raw) | `tcp` | Да | Да |
| TCP с заголовком HTTP | `tcp` и `headerType=http` | Да | Да, но не вместе с TLS |
| WebSocket | `ws` | Да | Да |
| gRPC | `grpc` | Да | Да |
| HTTPUpgrade | `httpupgrade` | Да | Да |
| XHTTP | `xhttp` | Да | Нет |
| mKCP | `kcp` | Да | Нет |
| HTTP/2 | `http` или `h2` | Нет, удалено из Xray | Да |
| QUIC | `quic` | Нет, удалено из Xray | Да |

### Защита соединения

| Возможность | Xray | sing-box |
|---|---|---|
| TLS | Да | Да |
| REALITY | Да, поверх TCP, XHTTP и gRPC | Да |
| REALITY с ключом ML-DSA-65 (`pqv`) | Да | Нет |
| Отпечаток uTLS (`fp`) | Да | Да. Неизвестный sing-box отпечаток заменяется на `chrome` |
| Encrypted Client Hello (`ech`) | Да | Да |
| Пропуск проверки сертификата (`insecure=1`) | Нет, удалено из Xray | Да |
| Принимаемые хеши или имена сертификатов (`pcs`, `vcn`) | Да | Нет |
| VLESS без шифрования или Trojan без TLS при подключении к публичному адресу | Нет, Xray отклоняет | Да |

Пакет отказывается использовать sing-box в тех случаях, когда это ядро молча
пропустило бы проверку безопасности, которую требует ссылка.

<a id="connecting"></a>
## 10. Подключение

### Один сервер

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

На Android запрашивайте разрешение VPN до подключения в режиме VPN. Без него
`connect` завершается ошибкой `permission_denied`. Для режима прокси оно не
нужно. iOS показывает свой диалог по вашему запросу или при первом подключении.
Там разрешение требуется и в режиме прокси. На настольных платформах оба метода
всегда возвращают `true`. Права администратора система запрашивает при запуске
подключения в режиме VPN, а отказ приходит как оповещение `elevation_denied`.

`connect` возвращает управление, когда платформа приняла запрос, а не когда
подключение установлено. Результат отслеживайте по статусу, а более поздние
сбои — по оповещениям. См. [раздел 11](#observation).

`connectProfile` делает то же самое с `ProxyProfile`:

```dart
await box.connectProfile(profile, engine: CoreEngine.singbox);
```

Параметр `engine` необязателен во всех методах подключения. Без него
используется сохраненное ядро.

### Цепочка из двух серверов

```dart
await box.connectProfile(exitServer, detour: entryServer);
```

Устройство подключается к `entryServer`, а оттуда — к `exitServer`. Выбранное
ядро должно поддерживать оба.

### Несколько серверов

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.urlTest,
  name: 'Fastest server',
);
```

| Группа | Поведение | Xray | sing-box |
|---|---|---|---|
| `urlTest` (по умолчанию) | Использует самый быстрый сервер и регулярно проверяет все | Да | Да |
| `selector` | Использует сервер, который вы выбираете с помощью `selectOutbound` | Нет | Да |
| `loadBalance` | Распределяет соединения между всеми серверами | Да | Нет |

Выбранное ядро должно поддерживать каждый сервер в списке. Проверками управляют
`connectionTestUrl` и `connectionTestInterval` в `ConfigOptions`. См. также
[раздел 18](#server-groups).

<a id="raw-json"></a>
### Полная конфигурация ядра

```dart
await box.connectWithJson(configJson, name: 'Custom');
```

Ядро определяется по JSON. Чтобы задать его самостоятельно, передайте `engine`.
Пакет добавляет только недостающее:

- входящее подключение (inbound) туннеля в режиме VPN
- локальный порт прокси, если его нет
- части, необходимые для счетчиков трафика

Больше он ничего не меняет, за одним исключением: на Android из конфигурации
sing-box удаляется inbound `tun`, потому что дочерний процесс не может его
открыть. Части `ConfigOptions`, относящиеся к DNS и маршрутизации, к вашей
конфигурации не применяются.

Учетные данные из `proxyUsername` и `proxyPassword` действуют только для
локального порта, который добавляет пакет. Inbound в вашей конфигурации сохраняет
собственные настройки. Учетных данных такого inbound пакет не знает:

- `pingConnected` и загрузки через подключение не работают, если ваш inbound
  требует авторизации.
- На Android с sing-box в режиме VPN туннель отправляет трафик в ваш inbound
  типа SOCKS или mixed. Этот inbound не должен требовать авторизации.
- На настольных платформах установите `ConfigOptions.systemProxy` в `false`, если
  ваш inbound требует авторизации.

Для конфигурации sing-box на Android учтите еще два момента:

- Тип DNS-сервера `local` не работает в дочернем процессе. Используйте сервер с
  адресом, например `{"type": "udp", "server": "1.1.1.1"}`.
- В режиме VPN DNS-запросы устройства приходят на локальный порт, как и остальной
  трафик. Пакет не добавляет правило DNS в вашу конфигурацию. Если отвечать на
  них должен раздел `dns` вашей конфигурации, добавьте правило маршрутизации с
  действием `hijack-dns`.

### Замена, перезапуск, отключение

Вызов метода подключения при работающем подключении заменяет его. Отключаться
заранее не нужно. На Android старый туннель остается активным, пока его не
заменит новый.

```dart
await box.restart(); // the same servers, with the current options and mode
await box.disconnect();
```

`restart` работает и после завершения подключения. Если подключения еще не было,
он выбрасывает `start_failed`.

### После закрытия приложения

На Android и iOS подключение продолжает работать, когда приложение закрыто.
После следующего запуска `initialize` снова находит его. Затем `watchStatus`,
`watchStats`, `pingConnected` и методы групп работают как раньше.
`getActiveConnection` возвращает сведения о работающем подключении: ядро, режим,
серверы, локальные порты и время запуска. Приложению не нужно сохранять их.

```dart
await box.initialize();
final active = await box.getActiveConnection();
if (active != null) {
  print('Still connected: ${active.name}, since ${active.startedAt}');
}
```

На настольных платформах подключение завершается вместе с приложением. Последнее
подключение сохраняется, поэтому `restart` может запустить его снова после
следующего вызова `initialize`.

<a id="observation"></a>
## 11. Статус, трафик, оповещения и журналы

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

Отменяйте подписки на потоки, когда они больше не нужны.

**Статус.** `watchStatus` сначала отправляет текущий статус, затем каждое
изменение: `stopped`, `starting`, `started`, `stopping`. При неудачном запуске
статус переходит из `starting` в `stopped` и отправляется оповещение.

**Трафик.** Во время подключения `watchStats` отправляет одно значение в секунду.
Скорость указана в байтах в секунду. `uplinkTotal` и `downlinkTotal` считаются от
начала подключения. Если получить показания не удалось, значение не
отправляется. `connectionsIn` и `connectionsOut` остаются равны 0 на платформах
и ядрах, которые их не сообщают.

`getTotalTraffic` возвращает трафик всех подключений с последнего вызова
`resetTotalTraffic`. Если система завершит процесс, неучтенным останется трафик
за последние секунды: до 10 секунд на Android, до 60 секунд на iOS и до 30 секунд
на настольных платформах. С VLESS ядро Xray не учитывает заголовок запроса,
поэтому для небольших запросов может отображаться 0 отправленных байт.

**Журналы.** `getLogs` возвращает последние строки, не более 500. `clearLogs`
очищает журнал. После этого поток отправляет одну запись, у которой `cleared`
равно `true`. Объем записей ядра задает `ConfigOptions.logLevel`.

**Оповещения.** У оповещения есть постоянный `type` и сообщение `message` для
разработчиков. Обычно сообщение — это текст самого ядра. Имена перечислены в
`VpnAlertType`:

| Тип | Значение | Что делать |
|---|---|---|
| `permission_denied` | Пользователь не разрешил VPN или отозвал разрешение | Вызовите `requestVpnPermission` |
| `core_missing` | Выбранного ядра нет в приложении | Добавьте ядро или выберите другое |
| `invalid_config` | Ядро отклонило конфигурацию | Прочитайте сообщение и журнал |
| `start_failed` | Ядро или туннель не запустились | Прочитайте сообщение и журнал |
| `core_crashed` | Ядро завершилось во время подключения | Предложите подключиться снова |
| `revoked` | Управление перешло к другому VPN-приложению, или пользователь отключил VPN в системных настройках (Android) | Покажите, что подключения нет |
| `elevation_denied` | Пользователь отказал в правах администратора (настольные платформы, режим VPN) | Предложите режим прокси |
| `unknown` | Оповещение без известного имени. На Linux и в macOS App Sandbox также: не удается задать системный прокси, но подключение работает | Покажите сообщение |

<a id="errors"></a>
## 12. Ошибки

Методы, выполняющие действия, выбрасывают `V2rayBoxException`. `code` — это одна
из констант `V2rayBoxErrorCode`. `message` предназначено для разработчика или
журнала.

| Код | Значение |
|---|---|
| `unsupported` | На этой платформе или в этом ядре нет такой возможности, либо ядро не может работать с этим сервером |
| `core_missing` | Выбранного ядра нет в приложении |
| `permission_denied` | Нет разрешения VPN |
| `invalid_config` | Ссылка, параметр или конфигурация некорректны, либо отсутствуют геоданные |
| `start_failed` | Ядро или туннель не запустились, либо подключения нет |
| `elevation_denied` | Пользователь отказал в правах администратора (настольные платформы, режим VPN). Приходит как оповещение |
| `busy` | Единственное место для второго ядра занято |
| `network` | Не удалось скачать подписку или геоданные |

`ProxyProfile.parse` вместо этого выбрасывает `FormatException`.

Проблема может проявиться двумя способами. О том, что известно сразу,
например об отсутствии ядра, сообщает исключение из метода подключения. О том,
что происходит позже, например об остановке ядра, сообщает оповещение.
Обрабатывайте оба случая.

<a id="delay-tests"></a>
## 13. Проверка задержки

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

| Режим | Что измеряется |
|---|---|
| `PingMode.real` (по умолчанию) | Один HTTP-запрос через прокси-сервер |
| `PingMode.tcp` | Время установки TCP-соединения с сервером. Это быстро, но не показывает, работает ли прокси |

Если ни одно ядро внутри приложения не может запустить сервер (на iOS это
сервер, который поддерживает только Xray), `PingMode.real` измеряет вместо
этого время TCP-соединения.

| Параметр | По умолчанию | Значение |
|---|---|---|
| `timeout` | `7000` | Миллисекунды на один сервер |
| `concurrency` | `10` | Сколько серверов проверяется одновременно (`pingAll`, `pingProfiles`) |

Реальная проверка запускает второе ядро рядом с подключением. Она работает и при
активном подключении, и без него. Используется выбранное ядро, если оно может
работать с этим сервером, а если нет — другое. Если ни одно ядро использовать
нельзя, пакет вместо этого измеряет время TCP.

Проверка TCP всегда возвращает -1 для серверов, которые используют только UDP:
Hysteria, Hysteria2, TUIC, WireGuard, mKCP, QUIC, а также MASQUE или Naive поверх
QUIC.

| Платформа | Реальная проверка |
|---|---|
| Android | С каждым ядром, которое есть в приложении |
| iOS | С sing-box, после [дополнительного шага](#ios-aux-core). Иначе только TCP |
| Настольные платформы | С каждым ядром, которое есть в приложении |

На настольных платформах в режиме VPN тестовые запросы Xray, вероятно, проходят
через работающее подключение, и тогда задержка включает и его. Это не
проверялось. Проверки sing-box вместо этого привязываются к сетевому интерфейсу.

`pingConnected` измеряет один запрос через работающее подключение. Если его нет,
метод возвращает -1. `ConfigOptions.connectionTestUrl` — это адрес, который
запрашивают все реальные проверки.

<a id="subscriptions"></a>
## 14. Подписки

```dart
final sub = await box.fetchSubscription('https://example.com/sub/token');
print('${sub.title}: ${sub.profiles.length} servers');

final usage = sub.userInfo;
if (usage != null) {
  print('Remaining bytes: ${usage.remaining ?? 'no limit'}');
  print('Expires: ${usage.expire ?? 'never or unknown'}');
}
```

| Параметр | По умолчанию | Значение |
|---|---|---|
| `userAgent` | `v2ray_box/2.0` | Некоторые провайдеры выбирают формат по этому значению |
| `timeout` | 20 секунд | Ограничение времени на всю загрузку |
| `throughProxy` | `false` | Использовать работающее подключение, если оно есть |

| Поле | Источник |
|---|---|
| `profiles` | Серверы, которые удалось прочитать |
| `title` | `profile-title` или имя файла |
| `updateInterval` | `profile-update-interval` |
| `userInfo` | `subscription-userinfo`: `upload`, `download`, `total`, `expire`, `remaining` |
| `supportUrl`, `webPageUrl` | `support-url`, `profile-web-page-url` |

Принимаются те же форматы, что и в `ProxyProfile.parseAll`, см.
[раздел 8](#profiles). Если приложение само скачивает текст, используйте
`Subscription.parse(body, headers: headers)` с именами заголовков в нижнем
регистре.

Пакет не хранит подписки и не обновляет их сам. При неудачной загрузке
выбрасывается ошибка с кодом `network`. Сообщение никогда не содержит адрес,
потому что адреса подписок секретны.

<a id="configuration-options"></a>
## 15. Параметры конфигурации

`ConfigOptions` управляет конфигурациями, которые создает пакет. После создания
объект нельзя изменить; сделайте копию с помощью `copyWith`.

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

### Общие

| Параметр | По умолчанию | Ядра | Значение |
|---|---|---|---|
| `logLevel` | `LogLevel.warning` | оба | `debug`, `info`, `warning`, `error` или `none` |
| `ipv6Mode` | `Ipv6Mode.disable` | оба | `disable`, `preferIpv4`, `preferIpv6` или `only` |
| `sniffing` | `true` | оба | Считывать имя назначения из трафика HTTP, TLS и QUIC, чтобы правила для доменов действовали и для приложений, которые подключаются к IP-адресу |
| `sniffRouteOnly` | `false` | Xray | Использовать это имя только для маршрутизации и сохранять исходный адрес |
| `connectionTestUrl` | `https://www.gstatic.com/generate_204` | оба | Адрес для проверки задержки и групп `urlTest`. Группам sing-box нужен `https` |
| `connectionTestInterval` | 10 минут | оба | Как часто группа проверяет свои серверы |

**Трафик IPv6 в режиме VPN.** При значении по умолчанию, `Ipv6Mode.disable`,
через туннель идет только IPv4. Что происходит с трафиком IPv6, зависит от
платформы:

| Платформа | Xray | sing-box |
|---|---|---|
| Android | Блокирует Android | Блокирует Android |
| iOS | Попадает в туннель и отклоняется там | Зависит от sing-box |
| macOS | **Идет в обход туннеля** | **Идет в обход туннеля** |
| Windows | Блокируется фильтром Windows, который Xray добавляет по указанию конфигурации | Блокируется, пока включен `TunOptions.strictRoute` (по умолчанию) |
| Linux | **Идет в обход туннеля** | Блокируется, пока включен `TunOptions.strictRoute` (по умолчанию) |

Строки для iOS и настольных платформ основаны на исходном коде и документации
ядер. Они не проверялись. «Идет в обход туннеля» означает, что в сети с IPv6
веб-сайты могут видеть реальный IPv6-адрес пользователя. Для режима VPN на
настольных платформах выберите `Ipv6Mode.preferIpv4`, чтобы IPv6 тоже шел через
туннель:

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(ipv6Mode: Ipv6Mode.preferIpv4),
);
```

Эта настройка в сети с IPv6 также не проверялась.

### Локальные порты и общий доступ

| Параметр | По умолчанию | Ядра | Значение |
|---|---|---|---|
| `socksPort` | `2080` | оба | Порт SOCKS5. С sing-box этот порт принимает и запросы HTTP-прокси |
| `httpPort` | `2081` | Xray | Порт HTTP-прокси |
| `allowLan` | `false` | оба | Открыть порты для других устройств в сети |
| `proxyUsername`, `proxyPassword` | пусто | оба | Учетные данные для портов |
| `systemProxy` | `true` | оба | Настольные платформы, режим прокси: задавать прокси операционной системы на время подключения. Нельзя сочетать с `proxyUsername` |

Значение 0 выбирает свободный порт для каждого подключения. Выбранный номер
возвращает `getActiveConnection`.

Включая `allowLan`, задайте также имя пользователя и пароль. Иначе подключением
сможет пользоваться любой в этой сети.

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

На настольных платформах в режиме прокси учетные данные и `systemProxy`
исключают друг друга, потому что операционные системы не всегда надежно передают
такие данные. `systemProxy` включен по умолчанию. Если заданы оба, методы
подключения выбрасывают `unsupported`. Если установить этот параметр в `false`,
локальные порты придется указывать в программах вручную.

### Маршрутизация

`routing` принимает объект `RoutingOptions`. Оба ядра учитывают его полностью.

| Параметр | По умолчанию | Нужны геоданные | Значение |
|---|---|---|---|
| `bypassLan` | `true` | Нет | Отправлять напрямую трафик к частным и link-local адресам |
| `directRegion` | нет | Да | Отправлять напрямую трафик одной страны: `ir`, `cn`, `ru` или другой двухбуквенный код |
| `blockAds` | `false` | Да | Блокировать рекламные домены |
| `blockQuic` | `false` | Нет | Блокировать UDP-порт 443, чтобы браузеры использовали TCP |
| `rules` | пусто | Только с `geosite:` или `geoip:` | Ваши собственные правила |

Порядок такой: `blockQuic`, ваши правила, `bypassLan`, `blockAds`,
`directRegion`. Решает первое совпадение. Все остальное идет через прокси.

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

Поля `RoutingRule`:

| Поле | Значения |
|---|---|
| `target` | `RouteTarget.proxy`, `RouteTarget.direct` или `RouteTarget.block` |
| `domains` | `example.com` соответствует домену и его поддоменам. Префиксы: `full:`, `keyword:`, `regexp:`, `geosite:` |
| `ips` | Адреса, диапазоны вида `10.0.0.0/8`, `private` или `geoip:` с кодом страны |
| `ports` | `443` или `1000-2000` |
| `network` | `tcp` или `udp`; если не задано — оба |
| `protocols` | `http`, `tls`, `quic`, `bittorrent`. Требует `sniffing` |
| `name`, `enabled` | Метка для вашего приложения и переключатель |

Правило срабатывает, если совпал домен или адрес. Порты, сеть и протоколы
дополнительно сужают его.

В режиме VPN `bypassLan` на Android и iOS с обоими ядрами не пускает частные
адреса в туннель, поэтому ядро этот трафик вообще не видит. Установите `false`,
если ваши собственные правила должны действовать и для частных адресов.

Чтобы сбросить `directRegion` через `copyWith`, передайте пустой текст.

### DNS

`dns` принимает объект `DnsOptions`.

| Параметр | По умолчанию | Значение |
|---|---|---|
| `remote` | `https://8.8.8.8/dns-query` | DNS-сервер для имен, трафик которых идет через прокси. Обращение к нему идет через прокси |
| `direct` | `1.1.1.1` | DNS-сервер для имени прокси-сервера и для имен, трафик которых идет напрямую. Это должен быть IP-адрес |
| `fakeDns` | `false` | Отвечать фиктивными адресами, чтобы имена разрешал прокси. Только в режиме VPN |

| Формат адреса | Xray | sing-box |
|---|---|---|
| `8.8.8.8` | Да | Да |
| `tcp://8.8.8.8` | Да | Да |
| `https://8.8.8.8/dns-query` | Да | Да |
| `tls://8.8.8.8` | Нет | Да |

### Фрагментация TLS и шум

Эти параметры затрудняют распознавание подключения сетевым фильтром. `fragment`
принимает объект `FragmentOptions`.

| Параметр | По умолчанию | Ядра | Значение |
|---|---|---|---|
| `enabled` | `false` | оба | Разделять первое сообщение TLS |
| `packets` | `tlshello` | Xray | Что разделять: `tlshello` или диапазон пакетов, например `1-3` |
| `length` | `50-100` | Xray | Размер фрагментов в байтах |
| `delay` | `10-20` | Xray | Пауза между фрагментами в миллисекундах |
| `noise` | `false` | Xray | Отправлять случайные пакеты перед первым UDP-пакетом Hysteria2, WireGuard и mKCP |
| `noiseLength` | `10-20` | Xray | Размер этих пакетов в байтах |
| `noiseDelay` | `10-16` | Xray | Пауза после такого пакета в миллисекундах |

sing-box сам выбирает размеры и паузы и не может разделить первое сообщение
REALITY. `noise` работает и без `enabled`. Если в ссылке есть собственный параметр
`fm`, Xray использует его и игнорирует эти параметры.

### Mux

Mux передает несколько соединений через одно. `mux` принимает объект
`MuxOptions`.

| Параметр | По умолчанию | Ядра | Значение |
|---|---|---|---|
| `enabled` | `false` | оба | Включить mux |
| `maxStreams` | `8` | оба | Число соединений через одно реальное |
| `protocol` | `h2mux` | sing-box | `h2mux`, `smux` или `yamux` |
| `padding` | `false` | sing-box | Добавлять заполнение (padding) |

Два ядра используют разные методы. sing-box нужен сервер sing-box с включенным
multiplex. Xray нужен сервер Xray или V2Ray.

| Ядро | Используется для |
|---|---|
| Xray | VLESS и VMess, но не поверх XHTTP. С flow Vision — только UDP |
| sing-box | VLESS, VMess, Trojan и Shadowsocks, но не с flow Vision |

Для других серверов параметр не действует.

### Туннель

`tun` принимает объект `TunOptions`. Он действует в режиме VPN.

| Параметр | По умолчанию | Ядра | Значение |
|---|---|---|---|
| `mtu` | `1500` | оба | Размер пакета туннеля |
| `stack` | `TunStack.mixed` | sing-box | `mixed`, `system` или `gvisor`. На Android не действует |
| `strictRoute` | `true` | sing-box, на Windows и Linux | Не пропускать трафик в обход туннеля |

<a id="per-app-proxy"></a>
## 16. Прокси для отдельных приложений

Только Android, в режиме VPN. Остальные платформы игнорируют эту настройку.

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

| Режим | Поведение |
|---|---|
| `off` (по умолчанию) | Туннель используют все приложения |
| `include` | Туннель используют только приложения из списка |
| `exclude` | Туннель используют все приложения, кроме указанных в списке |

У `include` и `exclude` отдельные списки. `getAppIcon` возвращает значок
приложения в формате PNG в Base64.

Если выбран режим `include`, но ни одно из приложений списка не установлено,
туннель используют все приложения, и в журнале появляется запись об этом.

<a id="geo-data"></a>
## 17. Геоданные

Для `directRegion`, `blockAds` и правил с `geosite:` или `geoip:` нужны списки
доменов и адресов. Параметрам по умолчанию они не нужны.

**Xray** читает два файла: `geoip.dat` и `geosite.dat`. Скачайте их до
подключения с таким параметром. Иначе подключение завершится ошибкой
`invalid_config`. На настольных платформах официальный выпуск Xray содержит оба
файла, и `initialize` устанавливает их, если их еще нет. Там `update` нужен
только для получения более новых файлов.

```dart
if (!await box.geoAssets.isInstalled()) {
  await box.geoAssets.update();
}
for (final file in await box.geoAssets.status()) {
  print('${file.name}: ${file.size} bytes, ${file.updatedAt}');
}
```

`update` использует работающее подключение, если оно есть. Чтобы скачать файлы
напрямую, передайте `throughProxy: false`. Работающее ядро читает новые файлы
после перезапуска.

Файлы берутся из
[Loyalsoldier/v2ray-rules-dat](https://github.com/Loyalsoldier/v2ray-rules-dat).
`setSources` меняет адреса, а `setSources(null)` восстанавливает исходные:

```dart
await box.geoAssets.setSources({
  'geoip.dat': 'https://example.com/geoip.dat',
});
```

**sing-box** не использует эти файлы. При запуске он скачивает нужные ему списки
через прокси и сохраняет их. Если список ни разу не был скачан, а сервер
недоступен, sing-box не запускается.

<a id="server-groups"></a>
## 18. Группы серверов

С sing-box можно просматривать работающую группу и изменять ее.

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.selector,
  engine: CoreEngine.singbox,
);
```

Когда статус равен `started`:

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

`urlTestGroup` возвращает управление, когда новые значения задержки сохранены.
Группа, которую создает `connectProfiles`, имеет тег `proxy`. Задержка -1
означает, что результата нет.

С Xray метод `getOutboundGroups` возвращает пустой список, потому что Xray
выбирает сервер сам. `selectOutbound` и `urlTestGroup` выбрасывают ошибку с кодом
`unsupported`.

<a id="platform-behaviour"></a>
## 19. Поведение на разных платформах

### Android

- **Ваше собственное приложение находится вне туннеля.** В режиме VPN запросы
  вашего приложения идут в сеть напрямую, а не через прокси. Ядра работают как
  часть приложения, и их трафик не должен возвращаться в туннель. Если запрос
  вашего приложения должен идти через прокси, используйте локальный порт.
- **Уведомление.** Во время подключения показывается уведомление с кнопкой
  остановки. Чтобы перевести его тексты, объявите в своем приложении строки
  `v2ray_box_channel`, `v2ray_box_connecting`, `v2ray_box_connected` и
  `v2ray_box_stop`.
- **Запуск после загрузки.** С `AndroidOptions(startOnBoot: true)` последнее
  подключение запускается снова после включения устройства. В режиме VPN для
  этого нужно разрешение VPN, полученное при одном из прежних подключений.
- **Постоянная VPN.** Системные настройки «Always-on VPN» и «Block connections
  without VPN» работают без дополнительного кода. Они используют последнее
  подключение, которое должно быть в режиме VPN.
- **Плитка Quick Settings.** С `AndroidOptions(quickSettingsTile: true)`
  пользователь может добавить плитку, которая включает и выключает последнее
  подключение. Если последнего подключения или разрешения нет, плитка открывает
  приложение.
- **Завершение процесса.** Если Android завершает весь процесс, подключение
  восстанавливает только постоянная VPN.
- **Смена сети.** Когда устройство переключается между Wi-Fi и мобильной сетью,
  открытые соединения закрываются, и приложения подключаются заново.

### iOS

Помните, что ничего из перечисленного еще не запускалось на устройстве; см.
[раздел 2](#platform-status).

- **По требованию.** С `IosOptions(onDemand: true)` iOS снова запускает туннель
  при появлении трафика, в том числе после сбоя или перезагрузки устройства, пока
  ваше приложение не отключится.
- **Kill switch.** С `IosOptions(killSwitch: true)` весь трафик обязан идти через
  туннель и блокируется, когда туннель не работает. Локальная сеть остается
  доступной, пока включен `bypassLan`. iOS снимает блокировку, когда пользователь
  отключается. Чтобы подключение восстанавливалось после сбоя, используйте вместе
  с `onDemand`.
- **Оба параметра** действуют только в режиме VPN, начиная со следующего
  подключения.
- **Режим прокси** тоже показывает значок VPN. Расширение держит локальные порты
  открытыми, но трафик в туннель не направляется.
- **Приложение «Настройки».** Пользователь может включить VPN в приложении
  «Настройки». Тогда используется последнее подключение.
- **Память.** iOS ограничивает память расширения. Если ядро превышает лимит, iOS
  завершает его, и ваше приложение получает оповещение `core_crashed`. Расход
  памяти на устройстве еще не измерялся.
- **Версии ядер.** `getCoreInfo` узнает версию ядра только после того, как это
  ядро хотя бы раз запускалось. Исключение — sing-box, скомпонованный с
  приложением.

### Настольные платформы

Не все из этого списка проверялось. На Windows ничего не запускалось. На macOS
режим VPN с диалогом ввода пароля и сменой DNS не запускался ни разу. На Linux
запрос `pkexec` ни разу не показывался. См. [раздел 2](#platform-status).

- **Подключение завершается вместе с приложением.** Ядро никогда не остается
  работать после приложения, даже если приложение аварийно завершилось или было
  принудительно остановлено.
- **Системные настройки восстанавливаются.** Пакет восстанавливает системный
  прокси, а на macOS и DNS-серверы, когда подключение завершается и когда
  приложение принудительно остановлено. После отключения питания их
  восстанавливает следующий вызов `initialize`.
- **Режиму VPN нужны права администратора.** Система запрашивает их при каждом
  подключении, каждом `restart` и каждой смене сервера, потому что каждый раз
  запускается новое ядро. Запроса нет, если само приложение работает от имени
  root или администратора либо если на Linux у ядра
  [есть право](#linux-setup) создавать туннель.

  | Система | Запрос |
  |---|---|
  | macOS | Диалог ввода пароля. Текст задает `DesktopOptions.elevationPrompt` |
  | Windows | Контроль учетных записей (UAC) |
  | Linux | `pkexec` |

  Если пользователь отказывает, ваше приложение получает оповещение
  `elevation_denied`, а статус возвращается к `stopped`. Автоматические тесты не
  могут ответить на этот запрос.
- **Системный прокси.** В режиме прокси пакет задает прокси операционной системы
  на время подключения. Прокси используют только программы, которые учитывают эту
  настройку. Чтобы отключить это, установите `ConfigOptions.systemProxy` в
  `false`.

  | Система | Что изменяется |
  |---|---|
  | macOS | Настройки прокси всех сетевых служб, таких как Wi-Fi и Ethernet |
  | Windows | Настройки прокси текущего пользователя |
  | Linux | Настройки прокси GNOME (`gsettings`) и KDE 5 и 6 (`kwriteconfig`) |

- **Linux без настроек GNOME или KDE.** Возможность
  `PlatformCapability.systemProxy` отсутствует. Подключение запускается, а
  оповещение типа `unknown` сообщает, что системный прокси не задан. Локальные
  порты придется указывать в программах вручную.
- **macOS, DNS.** В режиме VPN пакет на время подключения задает DNS-серверы для
  всех сетевых служб. Иначе запросы к DNS-серверу в локальной сети не попадали бы
  в туннель.
- **macOS, ограничения системного прокси.** Пока подключена другая VPN, macOS
  использует настройки прокси этой VPN, и системный прокси не действует. Если у
  прежнего прокси был пароль, прокси восстанавливается без пароля.

<a id="security"></a>
## 20. Безопасность

### Где хранятся данные

| Платформа | Последнее подключение, с учетными данными | Настройки |
|---|---|---|
| Android | Закрытое хранилище приложения, которое никогда не попадает в резервную копию (`noBackupFilesDir/v2ray_box`) | Та же папка |
| iOS | Контейнер App Group, помеченный как исключенный из резервных копий, доступен для чтения после первой разблокировки устройства | Та же папка |
| macOS, Windows, Linux | `settings.json` в папке данных. На macOS и Linux этот файл может читать только пользователь | Тот же файл |

Папка данных на настольных платформах, где `<app>` — имя исполняемого файла
вашего приложения:

| Система | Папка |
|---|---|
| macOS | `~/Library/Application Support/<app>/v2ray_box` |
| Windows | `%LOCALAPPDATA%\<app>\v2ray_box` |
| Linux | `$XDG_DATA_HOME/<app>/v2ray_box` или `~/.local/share/<app>/v2ray_box` |

`DesktopOptions.dataDirectory` задает другую папку. На Windows выбирайте такую,
которую не могут читать другие пользователи, потому что там пакет полагается на
защиту самой папки.

- Последнее подключение сохраняется, чтобы работал запуск без вашего приложения:
  после загрузки устройства, с плитки, при постоянной VPN, по требованию или из
  приложения «Настройки». На настольных платформах оно нужно методу `restart`
  после нового запуска приложения.
- Настройки не содержат серверов. Но они содержат `ConfigOptions`, включая
  `proxyPassword`.
- На iOS sing-box хранит собственную копию конфигурации в той же папке App Group.
- На Android конфигурации передаются ядру через память и не записываются для него
  в файл.
- На настольных платформах действует то же самое, за одним исключением: когда ядро
  запускается через запрос прав администратора в режиме VPN, конфигурация
  записывается в закрытый файл в папке `run` внутри папки данных. Файл удаляется,
  как только ядро заработало.
- На настольных платформах папка данных не исключена из резервных копий.

### Issue #7 в версии 1.x

Версия 1.x на Android записывала конфигурации с учетными данными в папку
приложения во внешнем хранилище, где их могли прочитать другие программы. Версия
2.0 эту папку не использует. Первый вызов `initialize` удаляет файлы, которые
оставила там 1.x: `active_config.json`, `singbox_config.json` и `ping_*.json`.
Если ваше приложение использовалось на устройствах, которым вы не доверяете,
подумайте о смене учетных данных для серверов.

### Рекомендации

- Не записывайте в журнал ссылки, профили в формате JSON и конфигурации. Они
  содержат учетные данные. На уровнях `info` и `debug` в журнале ядра могут быть
  видны и посещенные адреса.
- Для режима VPN на настольных платформах установите `ipv6Mode` в
  `Ipv6Mode.preferIpv4`. При значении по умолчанию трафик IPv6 может идти в обход
  туннеля и раскрывать реальный адрес пользователя. См. таблицу в
  [разделе 15](#configuration-options).
- Задавайте имя пользователя и пароль, когда используете `allowLan`. На настольных
  платформах в режиме прокси для этого нужен также `systemProxy: false`.
- Осторожно относитесь к ссылкам с `insecure=1`. Они отключают проверку, которая
  защищает от поддельного сервера.
- Локальные порты может использовать любое приложение на устройстве. Если это
  проблема, задайте имя пользователя и пароль, с тем же ограничением на
  настольных платформах.

<a id="troubleshooting"></a>
## 21. Устранение неполадок

**Ссылка работает с sing-box, но Xray сообщает, что больше не может пропускать
проверку сертификата.**
В ссылке есть `insecure=1`. В Xray эту возможность удалили. Используйте sing-box,
добавьте в ссылку хеш сертификата (`pcs`) или уберите `insecure`, если сертификат
действителен.

**`unsupported` для сервера, который работал с 1.x.**
В текущих ядрах нет некоторых прежних возможностей. В Xray больше нет транспортов
HTTP/2 и QUIC, и он отклоняет VLESS без шифрования при подключении к публичным
адресам. Выведите `unsupportedReason` для обоих ядер; см.
[раздел 9](#protocol-support).

**`core_missing` на Android, хотя файлы есть в проекте.**
- `libsingbox.so` должен находиться в `jniLibs/<abi>`, а `useLegacyPackaging`
  должен быть равен `true`.
- Тип процессора устройства должен быть одним из тех, для которых собрано ядро.
- У `libxray.aar` от 1.x другой интерфейс, и он считается отсутствующим. Соберите
  его заново.
- sing-box в режиме VPN требует и `libxray.aar`.

**`core_missing` на iOS.**
В приложении нет расширения для выбранного ядра. Проверьте, что расширение
встроено в Runner и что для его цели задан `V2RAY_BOX_ENGINE`.

**`initialize` завершается на iOS ошибкой с сообщением об App Group.**
У Runner или его профиля подготовки (provisioning profile) нет этой группы, либо
приложение не знает ее имени. См. шаги 5 и 6 в [разделе 5](#ios-setup).

**Подключение на iOS запускается и завершается ошибкой с сообщением об App
Group.**
У расширения нет этой группы. Проверьте entitlements цели расширения.

**Приложение iOS или его расширение аварийно завершается с сообщением
`cgo callback before cgo call`.**
Оба ядра скомпонованы в одну программу. Используйте отдельное расширение для
каждого ядра. Если вы подключаете к Runner `Libbox`, не подключайте туда
`LibXray`.

**Подключение завершается ошибкой с сообщением, что параметрам маршрутизации
нужны геоданные.**
Сначала вызовите `geoAssets.update()`; см. [раздел 17](#geo-data).

**sing-box не запускается в первый раз с `directRegion` или `blockAds`.**
sing-box должен скачать свои списки через первый сервер. Если этот сервер
недоступен, sing-box останавливается. Один раз подключитесь через другой сервер.
После этого списки будут сохранены.

**Статус `started`, но страницы не открываются.**
Проверьте сервер с помощью `pingConnected`. `started` означает, что ядро
работает. Это не означает, что сервер отвечает. Затем установите `logLevel` в
`LogLevel.info` и прочитайте журнал.

**DNS не работает с моим собственным JSON для sing-box на Android.**
См. два примечания в [разделе 10](#raw-json).

**`ping` на iOS возвращает -1 для каждого сервера Hysteria2, TUIC или WireGuard.**
Без [дополнительного шага](#ios-aux-core) доступна только проверка TCP, а она не
подходит для таких серверов.

**Naive не работает на Android.**
Стандартная сборка sing-box для Android не содержит Naive.

**Приложение слишком большое.**
Поставляйте только одно ядро и собирайте только нужные типы процессоров. Размеры
указаны в [разделе 4](#android-setup) и [разделе 5](#ios-setup).

**`checkConfigJson` выбрасывает ошибку с кодом `busy` на Android.**
Выполняется проверка задержки с Xray. Повторите попытку, когда она закончится.

**`core_missing` на настольной платформе.**
Запустите `dart run v2ray_box:setup` для этой платформы и соберите приложение
заново. Если ядер нет, при сборке выводится предупреждение.

**`getCoreInfo` сообщает, что ядро недоступно, хотя оно есть в приложении.**
Ядро не может работать на этом компьютере. Проверьте тип процессора (`--arch`). В
системах Linux без glibc, таких как Alpine, официальный sing-box не работает.

**Режим VPN выбрасывает `unsupported` на macOS.**
Включен режим App Sandbox. Используйте режим прокси или отключите песочницу; см.
[раздел 6](#macos-setup).

**`connect` выбрасывает `unsupported` в режиме прокси на настольной платформе.**
В параметрах заданы учетные данные для локальных портов, и при этом включен
`systemProxy`. Установите `systemProxy` в `false` или уберите учетные данные.

**Подключение на настольной платформе завершается ошибкой с сообщением, что порт
занят.**
Порт использует другая программа. Выберите другой номер или установите `socksPort`
и `httpPort` в 0.

**В режиме VPN на настольной платформе веб-сайт показывает реальный IPv6-адрес
пользователя.**
С параметрами по умолчанию IPv6 может идти в обход туннеля. Установите `ipv6Mode`
в `Ipv6Mode.preferIpv4`; см. [раздел 15](#configuration-options).

**Xray не запускается в режиме VPN на Linux.**
Если в сообщении упомянут systemd-resolved, программа `resolvectl` отсутствует или
не работает. Установите systemd-resolved или используйте sing-box.

**Режим VPN на Linux завершается ошибкой, а запрос пароля не появляется.**
Установите пакет, содержащий `pkexec` (`polkit` или `policykit-1`). Сеансу
рабочего стола нужен также агент polkit, который показывает запрос. Другой
вариант — использовать `setcap`; см. [раздел 6](#linux-setup).

**На Linux программы не используют прокси.**
Пакет может задать системный прокси только для GNOME и KDE, а некоторые программы
эту настройку не учитывают. Укажите адрес `127.0.0.1` и локальный порт в
настройках программы или используйте режим VPN.

**Не удается подключиться к серверу с интернационализированным доменным именем.**
Такие имена передаются в том виде, в каком записаны. Используйте форму, которая
начинается с `xn--`.

<a id="migration"></a>
## 22. Переход с версии 1.x

### Изменения в поведении

- При ошибке методы больше не возвращают `false`. Они возвращают `Future<void>` и
  выбрасывают `V2rayBoxException`.
- Настройки из 1.x не читаются. Первый запуск приложения происходит с параметрами
  по умолчанию.
- Изменились порты: `mixedPort` стал `socksPort`, а для Xray добавился `httpPort`.
- Параметры ссылки `mux` и `mux-max-streams` игнорируются. Используйте вместо них
  `ConfigOptions.mux`.
- `ConfigOptions` действует начиная со следующего подключения, а `restart` не
  принимает ссылку.

### Методы

| 1.x | 2.0 |
|---|---|
| `initialize(notificationStopButtonText:, notificationIconName:)` | `initialize(notification: NotificationOptions(...))` |
| `connect(link, notificationTitle:)` | `connect(link)` и `NotificationOptions.title` |
| `restart(link)` | `restart()` или `connect(link)` для другого сервера |
| `setCoreEngine('singbox')`, `getCoreEngine()` в виде текста | `setCoreEngine(CoreEngine.singbox)`, `getCoreEngine()` в виде `CoreEngine` |
| `getCoreInfo()` в виде map | `CoreInfo` |
| `watchAlerts()`, `watchLogs()`, `watchPingResults()` с map | `VpnAlert`, `LogEntry`, `PingResult` |
| `parseSubscription(link)` | `fetchSubscription(url)` или `Subscription.parse(body)` |
| `parseConfig(link)` | `ProxyProfile.parse(link)`; для проверки ядром — `buildConfig` и `checkConfigJson` |
| `formatConfig(json)` | `JsonEncoder.withIndent` из `dart:convert` |
| `availablePort()` | Порт 0 в `ConfigOptions` |
| `getPlatformVersion`, `proxyDisplayType`, `setLocale`, `generateSubscriptionLink`, `setClashMode` | Удалены |

Эти методы еще работают, но устарели:

| Устарело | Используйте |
|---|---|
| `generateConfig(link)` | `buildConfig([ProxyProfile.parse(link)])` |
| `parseConfigLink(link)` | `ProxyProfile.parse(link)` |
| `isValidConfigLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `formatBytes(bytes)` | `VpnStats.formatBytes(bytes)` |
| `setPingTestUrl`, `getPingTestUrl` | `ConfigOptions.connectionTestUrl` |
| `setDebugMode`, `getDebugMode` | `ConfigOptions.logLevel` |
| `setNotificationTitle`, `setNotificationStopButtonText`, `setNotificationIcon` | `setNotificationOptions` |

`parseConfigLink` теперь возвращает `ProxyProfile` и выбрасывает
`FormatException`.

### Модели

| 1.x | 2.0 |
|---|---|
| `VpnConfig`, `VpnConfig.fromLink(link)` | `ProxyProfile`, `ProxyProfile.parse(link)` |
| `VpnConfig.isValidLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `VpnConfig.server` | `ProxyProfile.address` |
| `VpnConfig.protocolDisplayName` | `ProxyProfile.protocol.displayName` |
| `VpnConfig.link` | `ProxyProfile.toLink()` |
| `VpnConfig.id`, `ping`, `isSelected` | Храните эти значения в своем приложении |

| `ConfigOptions` в 1.x | 2.0 |
|---|---|
| `blockAds`, `bypassLan` | `routing.blockAds`, `routing.bypassLan` |
| `logLevel`, `ipv6Mode` в виде текста | `LogLevel`, `Ipv6Mode` |
| `remoteDnsAddress`, `directDnsAddress` | `dns.remote`, `dns.direct`. Второй должен быть IP-адресом; `local` больше не принимается |
| `enableFakeDns` | `dns.fakeDns` |
| `mixedPort` | `socksPort`, а для Xray и `httpPort` |
| `mtu`, `strictRoute` | `tun.mtu` (по умолчанию 1500, раньше 9000), `tun.strictRoute` |
| `urlTestInterval` в секундах | `connectionTestInterval` в виде `Duration` |
| `allowConnectionFromLan` | `allowLan` |
| `setSystemProxy` | `systemProxy` |
| `enableTun` | `setServiceMode` |
| `resolveDestination`, `localDnsPort`, `enableClashApi`, `clashApiPort`, `enableDnsRouting` | Удалены; решает пакет |

### Проект Android

1. Удалите из манифеста службы `com.example.v2ray_box.bg.VPNService` и
   `com.example.v2ray_box.bg.ProxyService`.
2. Удалите разрешения, скопированные для 1.x, `usesCleartextTraffic`, а также
   `QUERY_ALL_PACKAGES`, если вашему приложению оно не нужно.
3. Соберите `libxray.aar` и `libsingbox.so` заново командой
   `dart run v2ray_box:setup android`. Она заменяет скрипты, которые вы копировали
   из `example/scripts/`, и по умолчанию собирает фиксированные версии.

### Проект iOS

1. Установите минимальную версию iOS 15.0.
2. Удалите старую цель расширения и `PacketTunnelProvider.swift`. С 2.0 они не
   работают. Создайте по одному расширению на каждое ядро, как описано в
   [разделе 5](#ios-setup).
3. Удалите `Libbox` из настройки CocoaPods, включая хук в Podfile, который
   создавал символические ссылки.
4. Замените ключ `AppGroupIdentifier` в расширении ключом `V2rayBoxAppGroup` в
   `Info.plist` приложения. Группа keychain больше не нужна.
5. Соберите фреймворки заново командой `dart run v2ray_box:setup ios`. Опций
   скриптов `--apple-tool` и `--singbox-apple-dir` больше нет.

### Проект macOS

1. Удалите исполняемые файлы, которые вы поместили в `macos/Frameworks/`.
2. Выполните `dart run v2ray_box:setup macos` и закоммитьте измененный проект
   Xcode; см. [раздел 6](#macos-setup).
3. Удалите entitlement Network Extensions и цель Packet Tunnel, если вы добавляли
   их для 1.x.
4. Выберите режим. В версии 1.x на macOS был только режим прокси, и на настольных
   платформах он по-прежнему используется по умолчанию. Режим VPN новый и
   запрашивает пароль администратора: чтобы использовать его, вызовите
   `setServiceMode(VpnMode.vpn)`.

Поддержка Windows и Linux появилась в 2.0.
