// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connection_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(vpnStatus)
final vpnStatusProvider = VpnStatusProvider._();

final class VpnStatusProvider
    extends
        $FunctionalProvider<AsyncValue<VpnStatus>, VpnStatus, Stream<VpnStatus>>
    with $FutureModifier<VpnStatus>, $StreamProvider<VpnStatus> {
  VpnStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vpnStatusProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vpnStatusHash();

  @$internal
  @override
  $StreamProviderElement<VpnStatus> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<VpnStatus> create(Ref ref) {
    return vpnStatus(ref);
  }
}

String _$vpnStatusHash() => r'e653f439e9966753bae5e55cb20d69d51284529e';

@ProviderFor(vpnAlerts)
final vpnAlertsProvider = VpnAlertsProvider._();

final class VpnAlertsProvider
    extends
        $FunctionalProvider<AsyncValue<VpnAlert>, VpnAlert, Stream<VpnAlert>>
    with $FutureModifier<VpnAlert>, $StreamProvider<VpnAlert> {
  VpnAlertsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vpnAlertsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vpnAlertsHash();

  @$internal
  @override
  $StreamProviderElement<VpnAlert> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<VpnAlert> create(Ref ref) {
    return vpnAlerts(ref);
  }
}

String _$vpnAlertsHash() => r'80fe3926d816ec8b3e9ef904d7ac5b83cb92a50c';

@ProviderFor(ConnectionController)
final connectionControllerProvider = ConnectionControllerProvider._();

final class ConnectionControllerProvider
    extends $NotifierProvider<ConnectionController, ConnectionInfo> {
  ConnectionControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectionControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectionControllerHash();

  @$internal
  @override
  ConnectionController create() => ConnectionController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConnectionInfo value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConnectionInfo>(value),
    );
  }
}

String _$connectionControllerHash() =>
    r'fd759f533e8c1497bc8e7a50789ed8480d015a91';

abstract class _$ConnectionController extends $Notifier<ConnectionInfo> {
  ConnectionInfo build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ConnectionInfo, ConnectionInfo>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ConnectionInfo, ConnectionInfo>,
              ConnectionInfo,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Speed of the running connection; starts over with every connection.

@ProviderFor(SpeedController)
final speedControllerProvider = SpeedControllerProvider._();

/// Speed of the running connection; starts over with every connection.
final class SpeedControllerProvider
    extends $NotifierProvider<SpeedController, SpeedHistory> {
  /// Speed of the running connection; starts over with every connection.
  SpeedControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speedControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$speedControllerHash();

  @$internal
  @override
  SpeedController create() => SpeedController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SpeedHistory value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SpeedHistory>(value),
    );
  }
}

String _$speedControllerHash() => r'e241c846f8767d1a23c3d4f0e68791e854c043b3';

/// Speed of the running connection; starts over with every connection.

abstract class _$SpeedController extends $Notifier<SpeedHistory> {
  SpeedHistory build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SpeedHistory, SpeedHistory>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SpeedHistory, SpeedHistory>,
              SpeedHistory,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Delay through the running connection: measured when it comes up, and on
/// request. Null while nothing is connected.

@ProviderFor(ActiveDelayController)
final activeDelayControllerProvider = ActiveDelayControllerProvider._();

/// Delay through the running connection: measured when it comes up, and on
/// request. Null while nothing is connected.
final class ActiveDelayControllerProvider
    extends $AsyncNotifierProvider<ActiveDelayController, int?> {
  /// Delay through the running connection: measured when it comes up, and on
  /// request. Null while nothing is connected.
  ActiveDelayControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeDelayControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeDelayControllerHash();

  @$internal
  @override
  ActiveDelayController create() => ActiveDelayController();
}

String _$activeDelayControllerHash() =>
    r'c41da570e50925708f24f524f90648ea6495f9a9';

/// Delay through the running connection: measured when it comes up, and on
/// request. Null while nothing is connected.

abstract class _$ActiveDelayController extends $AsyncNotifier<int?> {
  FutureOr<int?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<int?>, int?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<int?>, int?>,
              AsyncValue<int?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Traffic of all connections, read again every few seconds while connected.

@ProviderFor(TotalTrafficController)
final totalTrafficControllerProvider = TotalTrafficControllerProvider._();

/// Traffic of all connections, read again every few seconds while connected.
final class TotalTrafficControllerProvider
    extends $AsyncNotifierProvider<TotalTrafficController, TotalTraffic> {
  /// Traffic of all connections, read again every few seconds while connected.
  TotalTrafficControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'totalTrafficControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$totalTrafficControllerHash();

  @$internal
  @override
  TotalTrafficController create() => TotalTrafficController();
}

String _$totalTrafficControllerHash() =>
    r'd86dfcb9c7f519322b674e45cab59c01e93a5593';

/// Traffic of all connections, read again every few seconds while connected.

abstract class _$TotalTrafficController extends $AsyncNotifier<TotalTraffic> {
  FutureOr<TotalTraffic> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<TotalTraffic>, TotalTraffic>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<TotalTraffic>, TotalTraffic>,
              AsyncValue<TotalTraffic>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The groups of the running connection. sing-box tests and switches members
/// by itself, so they are read again every few seconds.

@ProviderFor(GroupsController)
final groupsControllerProvider = GroupsControllerProvider._();

/// The groups of the running connection. sing-box tests and switches members
/// by itself, so they are read again every few seconds.
final class GroupsControllerProvider
    extends $AsyncNotifierProvider<GroupsController, List<OutboundGroup>> {
  /// The groups of the running connection. sing-box tests and switches members
  /// by itself, so they are read again every few seconds.
  GroupsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'groupsControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$groupsControllerHash();

  @$internal
  @override
  GroupsController create() => GroupsController();
}

String _$groupsControllerHash() => r'6c4a490356ef0366e480061f3c4f0d4eb931128d';

/// The groups of the running connection. sing-box tests and switches members
/// by itself, so they are read again every few seconds.

abstract class _$GroupsController extends $AsyncNotifier<List<OutboundGroup>> {
  FutureOr<List<OutboundGroup>> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<List<OutboundGroup>>, List<OutboundGroup>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<List<OutboundGroup>>, List<OutboundGroup>>,
              AsyncValue<List<OutboundGroup>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
