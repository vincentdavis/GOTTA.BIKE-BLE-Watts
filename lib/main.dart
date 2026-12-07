import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'cps_peripheral.dart';
import 'device_identity.dart';
import 'dual_record_page.dart';
import 'layout.dart';
import 'power_profile.dart';
import 'presets.dart';
import 'profile_picker.dart';
import 'profile_player.dart';
import 'profile_store.dart';
import 'screen_off_mode.dart';
import 'sensor_config.dart';
import 'settings_page.dart';

const Duration kNotifyInterval = Duration(milliseconds: 500);

/// Whether the main screen drives the broadcast from the manual steppers or a
/// scripted test profile.
enum _Mode { manual, profile }

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CpsEmulatorApp());
}

class CpsEmulatorApp extends StatelessWidget {
  const CpsEmulatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GOTTA.BIKE: BLE Watts',
      theme: ThemeData.dark(useMaterial3: true),
      home: const EmulatorPage(),
    );
  }
}

class EmulatorPage extends StatefulWidget {
  const EmulatorPage({super.key});

  @override
  State<EmulatorPage> createState() => _EmulatorPageState();
}

class _EmulatorPageState extends State<EmulatorPage> {
  final CyclingPowerPeripheral _peripheral = CyclingPowerPeripheral();
  final PresetStore _presetStore = PresetStore();
  final DeviceIdentityStore _identityStore = DeviceIdentityStore();
  final ProfileStore _profileStore = ProfileStore();
  final SensorConfigStore _sensorStore = SensorConfigStore();
  final ScreenOffStore _screenOffStore = ScreenOffStore();
  final ScreenOffService _screenOffService = ScreenOffService();

  /// Keeps the app running while advertising: a screen wakelock, plus the
  /// screen-off service when [_screenOffEnabled].
  late final KeepAwake _keepAwake = KeepAwake(
    service: _screenOffService,
    screenWakelock: (on) => on ? WakelockPlus.enable() : WakelockPlus.disable(),
  );

  /// "Keep broadcasting with screen off" (Settings; Android only).
  bool _screenOffEnabled = false;

  /// The profile being played. Snapshotted from the library selection when a
  /// run starts (the picker is locked while a profile runs).
  PowerProfile _profile = kBuiltInProfiles.first;

  double _power = 200; // watts
  double _cadence = 90; // rpm
  bool _supported = false;
  bool _advertising = false;
  int _subscribers = 0;
  String _status = 'Initializing…';
  List<Preset> _presets = List.of(PresetStore.defaults);
  DeviceIdentity _identity = DeviceIdentity.defaults;

  /// Enabled sensor services plus the manual heart rate / speed and wheel
  /// size. Service changes are only allowed while not advertising.
  SensorConfig _sensors = SensorConfig.defaults;

  /// Debounces saving the manual heart rate / speed (the steppers repeat fast).
  Timer? _sensorSaveTimer;

  _Mode _mode = _Mode.manual;
  bool _profileRunning = false;
  double _profileElapsed = 0; // seconds into the active profile

  /// The profile library: the user's custom profiles and the selected id.
  List<PowerProfile> _customProfiles = const [];
  String _selectedProfileId = kBuiltInProfiles.first.id;

  PowerProfile get _selectedProfile =>
      resolveProfile(_selectedProfileId, _customProfiles);

  Timer? _notifyTimer;
  StreamSubscription? _subSub;
  StreamSubscription? _advSub;
  StreamSubscription? _availabilitySub;

  @override
  void initState() {
    super.initState();
    _screenOffService.onStopRequested = () {
      if (_advertising) {
        unawaited(_stopBroadcast('Stopped from the notification.'));
      }
    };
    _init();
    _loadPresets();
    _loadIdentity();
    _loadProfiles();
    _loadScreenOff();
  }

  /// Set while [_init] runs, so "Try again" can't start a second run.
  bool _initializing = false;

  /// Whether [_init] can succeed later (Bluetooth off, permission missing,
  /// a failed setup), so the main button offers "Try again". False on a
  /// device without peripheral support.
  bool _canRetry = false;

  bool _sensorsLoaded = false;

  /// Gets Bluetooth ready to broadcast. Safe to call again: it runs once at
  /// launch, from "Try again", and when Bluetooth is turned back on.
  Future<void> _init() async {
    if (_initializing) return;
    _initializing = true;
    try {
      await _initBluetooth();
    } finally {
      _initializing = false;
    }
  }

  static const String _bluetoothOff =
      'Bluetooth is off. Turn it on to broadcast.';

  /// Android calls the permission "Nearby devices"; the other platforms
  /// just say Bluetooth. Apple rejects apps that name other platforms.
  static String get _permissionNeeded =>
      'Bluetooth permission is needed to broadcast. Allow it in the system '
      'Settings for this app${defaultTargetPlatform == TargetPlatform.android ? ' (Nearby devices)' : ''}, '
      'then tap Try again.';

  void _notReady(String status) {
    if (!mounted) return;
    setState(() {
      _supported = false;
      _canRetry = true;
      _status = status;
    });
  }

  Future<void> _initBluetooth() async {
    try {
      if (!_sensorsLoaded) {
        // The service selection must be known before the GATT server is set
        // up.
        final sensors = await _sensorStore.load();
        if (!mounted) return;
        _sensorsLoaded = true;
        setState(() => _sensors = sensors);
      }
      _listenToBluetooth();
      try {
        await UniversalBle.requestPermissions(withAndroidFineLocation: false);
      } catch (_) {
        _notReady(_permissionNeeded);
        return;
      }
      if (!mounted) return;
      AvailabilityState? central;
      try {
        central = await UniversalBle.getBluetoothAvailabilityState();
      } catch (_) {}
      if (!mounted) return;
      if (central == AvailabilityState.poweredOff) {
        _notReady(_bluetoothOff);
        return;
      }
      final readiness = await _peripheral.readiness();
      if (!mounted) return;
      switch (readiness) {
        case PeripheralReadinessState.ready:
          break;
        case PeripheralReadinessState.unsupported:
          setState(() {
            _supported = false;
            _canRetry = false;
            _status = 'Peripheral mode not supported on this device.';
          });
          return;
        case PeripheralReadinessState.bluetoothOff:
          _notReady(_bluetoothOff);
          return;
        case PeripheralReadinessState.unauthorized:
          _notReady(_permissionNeeded);
          return;
        case PeripheralReadinessState.unknown:
          _notReady('Bluetooth isn’t ready yet. Tap Try again.');
          return;
      }
      await _peripheral.setup(_sensors);
      if (!mounted) return;

      setState(() {
        _supported = true;
        _canRetry = false;
        _status = 'Ready. Tap Start to advertise.';
      });
      // Settings may have changed while the services were being registered.
      if (_peripheral.sensors != _sensors) await _applySensors(_sensors);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _supported = false;
        _canRetry = true;
        _status = 'Init failed: $e';
      });
    }
  }

  /// Subscribes (once) to subscriptions, advertising errors and Bluetooth
  /// on/off.
  void _listenToBluetooth() {
    _subSub ??= UniversalBlePeripheral.characteristicSubscriptionStream.listen((
      event,
    ) async {
      final count = await _peripheral.subscriberCount();
      if (mounted) setState(() => _subscribers = count);
    });

    // Start/stop set _advertising themselves. Only a failure to start,
    // which Android reports asynchronously, needs handling here.
    _advSub ??= UniversalBlePeripheral.advertisingStateStream.listen((event) {
      if (!mounted || event.state != PeripheralAdvertisingState.error) {
        return;
      }
      final message = 'Advertising failed: ${event.error ?? 'unknown error'}';
      if (_advertising) {
        unawaited(_stopBroadcast(message));
      } else {
        setState(() => _status = message);
      }
    });

    // Bluetooth off drops the GATT services: stop, and set them up again
    // once it is back on. Don't keep the timer and keep-awake running
    // without Bluetooth.
    _availabilitySub ??= UniversalBle.availabilityStream.listen((state) {
      if (!mounted) return;
      if (state == AvailabilityState.poweredOff) {
        _peripheral.invalidateServices();
        final wasAdvertising = _advertising;
        setState(() {
          _supported = false;
          _canRetry = true;
          if (!wasAdvertising) _status = _bluetoothOff;
        });
        if (wasAdvertising) {
          unawaited(
            _stopBroadcast(
              'Bluetooth was turned off, so broadcasting stopped.',
            ),
          );
        }
      } else if (state == AvailabilityState.poweredOn &&
          !_supported &&
          _canRetry) {
        unawaited(_init());
      }
    });
  }

  Future<void> _toggleAdvertising() async {
    if (_advertising) {
      await _stopBroadcast('Stopped.');
      return;
    }
    try {
      _peripheral.resetSimulators();
      await _peripheral.startAdvertising();
    } catch (e) {
      if (mounted) setState(() => _status = 'Error: $e');
      return;
    }
    if (!mounted) return;
    _notifyTimer?.cancel();
    _notifyTimer = Timer.periodic(kNotifyInterval, _onTick);
    setState(() {
      _advertising = true;
      _status = _advertisingStatus();
    });
    // A backgrounded / screen-off app is frozen by Android, which stops the
    // notify timer, and the central then drops the link. Keep it running.
    final mode = await _syncKeepAwake();
    if (mode == null || !mounted || !_advertising) return;
    final note = await _keepAwakeNote(mode);
    if (mounted && _advertising) {
      setState(() => _status = '${_advertisingStatus()} $note'.trim());
    }
  }

  /// Stops the notify timer and advertising, and releases the keep-awake.
  /// A running profile ends too: resuming it later would hide the gap from
  /// whoever analyses the ride.
  Future<void> _stopBroadcast(String status) async {
    _notifyTimer?.cancel();
    _notifyTimer = null;
    final endedProfile = _profileRunning;
    if (mounted) {
      setState(() {
        _advertising = false;
        _subscribers = 0;
        _profileRunning = false;
        _status = endedProfile
            ? '$status The test profile was stopped too.'
            : status;
      });
    } else {
      _profileRunning = false;
    }
    try {
      await _peripheral.stopAdvertising();
    } catch (e) {
      if (mounted) setState(() => _status = 'Error while stopping: $e');
    }
    await _syncKeepAwake();
  }

  String _advertisingStatus() {
    if (!_peripheral.canAdvertiseName) {
      return 'Advertising. Windows can’t advertise a custom name, so apps '
          'list this PC by its own Bluetooth name.';
    }
    final name = _peripheral.advertisedName;
    return name == _peripheral.deviceName
        ? 'Advertising as "$name".'
        : 'Advertising as "$name" (name shortened to fit the Bluetooth '
              'advertisement).';
  }

  /// Brings the keep-awake in line with [_advertising] and
  /// [_screenOffEnabled]. Returns the mode held, or null after an error.
  Future<KeepAwakeMode?> _syncKeepAwake() async {
    try {
      return await _keepAwake.update(
        advertising: _advertising,
        screenOff: _screenOffEnabled,
        title: 'Broadcasting as “${_peripheral.advertisedName}”',
        text: 'Keeps going with the screen off. Tap to open the app.',
      );
    } catch (e) {
      if (mounted) setState(() => _status = 'Keep-awake error: $e');
      return null;
    }
  }

  /// What the status line says about the keep-awake [mode].
  Future<String> _keepAwakeNote(KeepAwakeMode mode) async {
    if (mode == KeepAwakeMode.screenOnAndService) {
      return await _screenOffService.notificationsAllowed()
          ? 'Broadcasting keeps going if the screen turns off.'
          : 'Broadcasting keeps going if the screen turns off. '
                'Notifications are off, so the broadcast notification is '
                'hidden.';
    }
    final error = _keepAwake.lastError;
    return error == null
        ? ''
        : 'Screen-off mode didn’t start ($error), so broadcasting stops if '
              'the screen turns off.';
  }

  Future<void> _loadScreenOff() async {
    final enabled = await _screenOffStore.load();
    if (mounted) setState(() => _screenOffEnabled = enabled);
  }

  /// Applies the screen-off setting from Settings, right away if advertising.
  Future<void> _setScreenOff(bool enabled) async {
    setState(() => _screenOffEnabled = enabled);
    unawaited(_screenOffStore.save(enabled));
    // The ongoing notification needs permission on Android 13+.
    if (enabled) await _screenOffService.requestNotifications();
    if (!mounted || !_advertising) return;
    final mode = await _syncKeepAwake();
    if (mode == null || !mounted || !_advertising) return;
    final note = await _keepAwakeNote(mode);
    if (mounted && _advertising) {
      setState(() {
        _status = note.isNotEmpty
            ? note
            : 'Screen-off mode is off, so keep the app open and the screen '
                  'on.';
      });
    }
  }

  /// The power and cadence being broadcast right now: the running profile;
  /// otherwise 0 W / 0 rpm in Test profile mode (so nothing unseen is sent
  /// before a run or after it ends, e.g. after a coast-down); otherwise the
  /// manual values.
  ({int power, double cadence}) get _broadcastValues {
    if (_profileRunning) {
      final s = _profile.sampleAt(_profileElapsed);
      return (power: s.power, cadence: s.cadence.toDouble());
    }
    if (_mode == _Mode.profile) return (power: 0, cadence: 0);
    return (power: _power.round(), cadence: _cadence);
  }

  /// One measurement push per tick (see [_broadcastValues]).
  void _onTick(Timer _) {
    final dt = kNotifyInterval.inMilliseconds / 1000.0;
    final v = _broadcastValues;
    final power = v.power;
    final cadence = v.cadence;
    if (_profileRunning) {
      _profileElapsed += dt;
      if (_profileElapsed >= _profile.totalSec) {
        _profileElapsed = _profile.totalSec.toDouble();
        _profileRunning = false;
        _status =
            'Profile complete. Sending 0 W until you run a profile or '
            'switch to Manual.';
      }
      if (mounted) setState(() {});
    }
    // Heart rate and speed always come from their manual values, also while a
    // profile (which only scripts power and cadence) is running.
    _peripheral.pushMeasurement(
      powerWatts: power,
      cadenceRpm: cadence,
      dtSeconds: dt,
      heartRateBpm: _sensors.heartRateBpm,
      speedKmh: _sensors.speedKmh.toDouble(),
    );
  }

  void _startProfile() {
    setState(() {
      _profile = _selectedProfile;
      _profileElapsed = 0;
      _profileRunning = true;
      _status = 'Running "${_profile.name}"…';
    });
  }

  void _stopProfile() {
    setState(() {
      _profileRunning = false;
      _status = 'Profile stopped.';
    });
  }

  Future<void> _loadPresets() async {
    final presets = await _presetStore.load();
    if (mounted) setState(() => _presets = presets);
  }

  Future<void> _loadIdentity() async {
    final identity = await _identityStore.load();
    _peripheral.applyIdentity(identity);
    if (mounted) setState(() => _identity = identity);
  }

  Future<void> _loadProfiles() async {
    final library = await _profileStore.load();
    if (!mounted) return;
    setState(() {
      _customProfiles = library.custom;
      _selectedProfileId = library.selectedId;
    });
  }

  void _selectProfile(String id) {
    // Unknown ids (e.g. a just-deleted profile) fall back to the first built-in.
    final resolved = resolveProfile(id, _customProfiles).id;
    setState(() => _selectedProfileId = resolved);
    _profileStore.saveSelectedId(resolved);
  }

  void _setCustomProfiles(List<PowerProfile> profiles) {
    setState(() => _customProfiles = List.unmodifiable(profiles));
    _profileStore.saveCustomProfiles(profiles);
    if (findProfile(_selectedProfileId, profiles) == null) {
      _selectProfile(kBuiltInProfiles.first.id);
    }
  }

  Future<void> _openProfilePicker() async {
    if (_profileRunning) return; // the library is locked while a profile runs
    await showProfilePicker(
      context: context,
      customProfiles: _customProfiles,
      selectedId: _selectedProfileId,
      onSelected: _selectProfile,
      onCustomProfilesChanged: _setCustomProfiles,
    );
  }

  void _applyPreset(Preset preset) {
    setState(() {
      _power = preset.power.toDouble();
      _cadence = preset.cadence.toDouble();
    });
  }

  /// Applies a new sensor selection / wheel size from Settings: persists it and
  /// re-registers the GATT services if the set of services changed.
  Future<void> _applySensors(SensorConfig config) async {
    final next = config.normalized();
    _sensorSaveTimer?.cancel();
    setState(() => _sensors = next);
    unawaited(_sensorStore.save(next));
    if (!_supported) return; // _init() sets the services up once BLE is ready
    try {
      await _peripheral.setup(next);
    } catch (e) {
      if (mounted) setState(() => _status = 'Sensor setup failed: $e');
    }
  }

  /// Updates the manual heart rate / speed (applied on the next tick) and
  /// saves it shortly after the stepper stops moving.
  void _setManualSensors(SensorConfig next) {
    setState(() => _sensors = next.normalized());
    _sensorSaveTimer?.cancel();
    _sensorSaveTimer = Timer(
      const Duration(milliseconds: 600),
      () => _sensorStore.save(_sensors),
    );
  }

  Future<void> _openSettings() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          sensors: _sensors,
          advertising: _advertising,
          onSensorsChanged: _applySensors,
          screenOff: _screenOffEnabled,
          nameAdvertised: _peripheral.canAdvertiseName,
          onScreenOffChanged: _screenOffService.isSupported
              ? _setScreenOff
              : null,
          identity: _identity,
          onIdentityChanged: (identity) {
            _peripheral.applyIdentity(identity);
            _identityStore.save(identity);
            setState(() => _identity = identity);
          },
          presets: _presets,
          onChanged: (presets) {
            setState(() => _presets = presets);
            _presetStore.save(presets);
          },
        ),
      ),
    );
  }

  /// Opens Dual record (only while not advertising).
  Future<void> _openDualRecord() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            DualRecordPage(wheelCircumferenceM: _sensors.wheelCircumferenceM),
      ),
    );
  }

  @override
  void dispose() {
    _notifyTimer?.cancel();
    _subSub?.cancel();
    _advSub?.cancel();
    _availabilitySub?.cancel();
    _screenOffService.onStopRequested = null;
    if (_sensorSaveTimer?.isActive ?? false) {
      _sensorSaveTimer!.cancel();
      unawaited(_sensorStore.save(_sensors));
    }
    if (_advertising) {
      unawaited(_peripheral.stopAdvertising().catchError((_) {}));
    }
    unawaited(
      _keepAwake
          .update(advertising: false, screenOff: _screenOffEnabled)
          .catchError((_) => KeepAwakeMode.none),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shownProfile = _profileRunning ? _profile : _selectedProfile;
    final shown = _broadcastValues;
    final shownPower = shown.power;
    final shownCadence = shown.cadence.round();
    final s = _sensors;
    return Scaffold(
      appBar: AppBar(
        title: const Text('GOTTA.BIKE: BLE Watts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.compare_arrows),
            // The phone is either a sensor (advertising) or a central.
            tooltip: _advertising
                ? 'Dual record (stop advertising first)'
                : 'Dual record',
            onPressed: _advertising ? null : _openDualRecord,
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: _openSettings,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: readablePadding(
            context,
            constraints.maxWidth,
            base: const EdgeInsets.all(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ReadoutCard(
                power: s.cyclingPower ? shownPower : null,
                cadence: (s.cyclingPower || s.speedCadence)
                    ? shownCadence
                    : null,
                heartRate: s.heartRate ? s.heartRateBpm : null,
                speed: s.speedCadence ? s.speedKmh : null,
                subscribers: _subscribers,
                advertising: _advertising,
              ),
              const SizedBox(height: 20),
              SegmentedButton<_Mode>(
                segments: const [
                  ButtonSegment(
                    value: _Mode.manual,
                    label: Text('Manual'),
                    icon: Icon(Icons.tune),
                  ),
                  ButtonSegment(
                    value: _Mode.profile,
                    label: Text('Test profile'),
                    icon: Icon(Icons.timeline),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: _profileRunning
                    ? null
                    : (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 20),
              if (_mode == _Mode.manual) ...[
                if (s.cyclingPower && _presets.isNotEmpty) ...[
                  _PresetBar(
                    presets: _presets,
                    currentPower: _power.round(),
                    currentCadence: _cadence.round(),
                    onSelected: _applyPreset,
                  ),
                  const SizedBox(height: 20),
                ],
                // Keys keep each stepper's press-and-hold state with its own
                // value when sensors are switched on or off.
                if (s.cyclingPower) ...[
                  _AdjustControl(
                    key: const ValueKey('adjust-power'),
                    label: 'Power',
                    unit: 'W',
                    value: _power,
                    min: 0,
                    max: kPowerMax.toDouble(),
                    step: 5,
                    onChanged: (v) => setState(() => _power = v),
                  ),
                  const SizedBox(height: 10),
                ],
                if (s.cyclingPower || s.speedCadence) ...[
                  _AdjustControl(
                    key: const ValueKey('adjust-cadence'),
                    label: 'Cadence',
                    unit: 'rpm',
                    value: _cadence,
                    min: 0,
                    max: kCadenceMax.toDouble(),
                    step: 1,
                    onChanged: (v) => setState(() => _cadence = v),
                  ),
                  const SizedBox(height: 10),
                ],
                if (s.speedCadence) ...[
                  _AdjustControl(
                    key: const ValueKey('adjust-speed'),
                    label: 'Speed',
                    unit: 'km/h',
                    value: s.speedKmh.toDouble(),
                    min: 0,
                    max: kSpeedMaxKmh.toDouble(),
                    step: 1,
                    onChanged: (v) =>
                        _setManualSensors(s.copyWith(speedKmh: v.round())),
                  ),
                  const SizedBox(height: 10),
                ],
                if (s.heartRate)
                  _AdjustControl(
                    key: const ValueKey('adjust-heart-rate'),
                    label: 'Heart rate',
                    unit: 'bpm',
                    value: s.heartRateBpm.toDouble(),
                    min: kHeartRateMin.toDouble(),
                    max: kHeartRateMax.toDouble(),
                    step: 1,
                    onChanged: (v) =>
                        _setManualSensors(s.copyWith(heartRateBpm: v.round())),
                  ),
              ] else ...[
                if (!s.cyclingPower)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Cycling Power is off (Settings › Sensors), so the '
                      'profile’s power is not broadcast; its cadence still '
                      'drives Speed & Cadence.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                if (!_profileRunning)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'While no profile is running, Test profile mode sends '
                      '0 W and 0 rpm.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                if (s.heartRate || s.speedCadence)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Profiles script power and cadence. Heart rate and speed '
                      'keep their manual values.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ProfilePlayerView(
                  profile: shownProfile,
                  running: _profileRunning,
                  elapsedSec: _profileElapsed,
                  canRun: _advertising,
                  onRun: _startProfile,
                  onStop: _stopProfile,
                  onChangeProfile: _openProfilePicker,
                ),
              ],
            ],
          ),
        ),
      ),
      // Always visible: the main action and what just happened.
      bottomNavigationBar: _BroadcastBar(
        supported: _supported,
        advertising: _advertising,
        status: _status,
        onToggle: _toggleAdvertising,
        onRetry: _canRetry ? _init : null,
      ),
    );
  }
}

/// The bar pinned to the bottom of the main screen: the status line (errors
/// highlighted) above the Start / Stop button.
class _BroadcastBar extends StatelessWidget {
  const _BroadcastBar({
    required this.supported,
    required this.advertising,
    required this.status,
    required this.onToggle,
    this.onRetry,
  });

  final bool supported;
  final bool advertising;
  final String status;
  final VoidCallback onToggle;

  /// Shown as "Try again" while not [supported], when retrying can help.
  final VoidCallback? onRetry;

  static final RegExp _problem = RegExp(
    r'error|fail|not supported|turned off|is off|denied|permission',
    caseSensitive: false,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isProblem = _problem.hasMatch(status);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: ReadableWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (status.isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isProblem) ...[
                        Icon(
                          Icons.error_outline,
                          size: 16,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          status,
                          key: const ValueKey('status'),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isProblem ? theme.colorScheme.error : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton.icon(
                  onPressed: supported ? onToggle : onRetry,
                  icon: Icon(
                    advertising
                        ? Icons.stop
                        : (!supported && onRetry != null
                              ? Icons.refresh
                              : Icons.bluetooth),
                  ),
                  label: Text(
                    advertising
                        ? 'Stop'
                        : (!supported && onRetry != null
                              ? 'Try again'
                              : 'Start advertising'),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: advertising ? Colors.red.shade700 : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The live values being broadcast. A null metric belongs to a disabled
/// sensor and is not shown.
class _ReadoutCard extends StatelessWidget {
  const _ReadoutCard({
    required this.power,
    required this.cadence,
    required this.heartRate,
    required this.speed,
    required this.subscribers,
    required this.advertising,
  });

  final int? power;
  final int? cadence;
  final int? heartRate;
  final int? speed;
  final int subscribers;
  final bool advertising;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = [
      if (power != null) _Metric(value: '$power', unit: 'watts'),
      if (cadence != null) _Metric(value: '$cadence', unit: 'rpm'),
      if (speed != null) _Metric(value: '$speed', unit: 'km/h'),
      if (heartRate != null) _Metric(value: '$heartRate', unit: 'bpm'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Wraps onto a second line when four metrics don't fit.
            Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 24,
              runSpacing: 12,
              children: metrics,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  advertising ? Icons.podcasts : Icons.bluetooth_disabled,
                  size: 16,
                  color: advertising ? Colors.greenAccent : theme.disabledColor,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    !advertising
                        ? 'Not advertising'
                        : subscribers == 0
                        ? 'Advertising · no apps connected'
                        : 'Advertising · $subscribers '
                              'app${subscribers == 1 ? '' : 's'} connected',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.unit});
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(unit, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// A value readout flanked by minus/plus buttons. Tap for one [step];
/// press-and-hold to auto-repeat with acceleration.
class _AdjustControl extends StatefulWidget {
  const _AdjustControl({
    super.key,
    required this.label,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
  });

  final String label;
  final String unit;
  final double value;
  final double min;
  final double max;
  final double step;
  final ValueChanged<double> onChanged;

  @override
  State<_AdjustControl> createState() => _AdjustControlState();
}

class _AdjustControlState extends State<_AdjustControl> {
  Timer? _repeat;

  void _bump(double delta) {
    final next = (widget.value + delta).clamp(widget.min, widget.max);
    if (next != widget.value) widget.onChanged(next.toDouble());
  }

  void _startRepeat(double delta) {
    _bump(delta); // immediate step on press
    _repeat?.cancel();
    // Wait before repeating, then fire quickly while held.
    _repeat = Timer(const Duration(milliseconds: 350), () {
      _repeat = Timer.periodic(
        const Duration(milliseconds: 60),
        (_) => _bump(delta),
      );
    });
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            _StepButton(
              icon: Icons.remove,
              semanticLabel: 'Decrease ${widget.label}',
              onPressStart: () => _startRepeat(-widget.step),
              onPressEnd: _stopRepeat,
            ),
            Expanded(
              child: Column(
                children: [
                  Text(widget.label, style: theme.textTheme.bodySmall),
                  Text(
                    '${widget.value.round()} ${widget.unit}',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            _StepButton(
              icon: Icons.add,
              semanticLabel: 'Increase ${widget.label}',
              onPressStart: () => _startRepeat(widget.step),
              onPressEnd: _stopRepeat,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.semanticLabel,
    required this.onPressStart,
    required this.onPressEnd,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onPressStart;
  final VoidCallback onPressEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => onPressStart(),
        onTapUp: (_) => onPressEnd(),
        onTapCancel: onPressEnd,
        child: Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 30, color: scheme.onPrimaryContainer),
        ),
      ),
    );
  }
}

/// Horizontal, wrapping row of preset chips on the main screen. Tapping a chip
/// applies its (power, cadence); the chip matching the current values is shown
/// as selected.
class _PresetBar extends StatelessWidget {
  const _PresetBar({
    required this.presets,
    required this.currentPower,
    required this.currentCadence,
    required this.onSelected,
  });

  final List<Preset> presets;
  final int currentPower;
  final int currentCadence;
  final ValueChanged<Preset> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Presets', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in presets)
              _PresetChip(
                preset: preset,
                selected:
                    preset.power == currentPower &&
                    preset.cadence == currentCadence,
                onTap: () => onSelected(preset),
              ),
          ],
        ),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final Preset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      label: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            preset.displayLabel,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            '${preset.power} W · ${preset.cadence} rpm',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
