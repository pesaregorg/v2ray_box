import 'android_options.dart';
import 'desktop_options.dart';
import 'ios_options.dart';

/// The persistent notification shown while connected (Android).
class NotificationOptions {
  /// Creates the notification texts and behaviour.
  const NotificationOptions({
    this.title,
    this.stopButtonText,
    this.iconName,
    this.showSpeed = true,
  });

  /// Notification title; defaults to the profile name.
  final String? title;

  /// Label of the stop action; defaults to "Stop".
  final String? stopButtonText;

  /// Drawable resource name without extension; defaults to the app icon.
  final String? iconName;

  /// Show live upload and download speed in the notification text.
  final bool showSpeed;

  /// A copy with the given fields replaced.
  NotificationOptions copyWith({
    String? title,
    String? stopButtonText,
    String? iconName,
    bool? showSpeed,
  }) => NotificationOptions(
    title: title ?? this.title,
    stopButtonText: stopButtonText ?? this.stopButtonText,
    iconName: iconName ?? this.iconName,
    showSpeed: showSpeed ?? this.showSpeed,
  );

  /// The method-channel form of these options.
  Map<String, Object?> toMap() => {
    'title': title,
    'stopButtonText': stopButtonText,
    'iconName': iconName,
    'showSpeed': showSpeed,
  };
}

/// Arguments of the platform `setup` call.
class PlatformSetup {
  /// Creates the options that are sent to the platform before the first connection.
  const PlatformSetup({
    this.notification = const NotificationOptions(),
    this.android = const AndroidOptions(),
    this.ios = const IosOptions(),
    this.desktop = const DesktopOptions(),
  });

  /// The notification of a running connection, on platforms that show one.
  final NotificationOptions notification;

  /// Android-specific behaviour.
  final AndroidOptions android;

  /// iOS-specific behaviour.
  final IosOptions ios;

  /// macOS, Windows and Linux behaviour.
  final DesktopOptions desktop;

  /// The method-channel form of this setup.
  Map<String, Object?> toMap() => {
    'notification': notification.toMap(),
    'android': android.toMap(),
    'ios': ios.toMap(),
    'desktop': desktop.toMap(),
  };
}
