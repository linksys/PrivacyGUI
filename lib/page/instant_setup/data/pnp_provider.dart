import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart';
import 'package:privacy_gui/constants/_constants.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_transaction.dart';
import 'package:privacy_gui/core/jnap/command/base_command.dart';
import 'package:privacy_gui/core/jnap/models/auto_configuration_settings.dart';
import 'package:privacy_gui/core/jnap/models/auto_master_status.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/core/jnap/models/firmware_update_settings.dart';
import 'package:privacy_gui/core/jnap/models/guest_radio_settings.dart';
import 'package:privacy_gui/core/jnap/models/node_light_settings.dart';
import 'package:privacy_gui/core/jnap/models/radio_info.dart';
import 'package:privacy_gui/core/jnap/models/set_radio_settings.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/core/jnap/providers/side_effect_provider.dart';
import 'package:privacy_gui/core/jnap/result/jnap_result.dart';
import 'package:privacy_gui/core/jnap/router_repository.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_exception.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_state.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_step_state.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/model/impl/guest_wifi_step.dart';
import 'package:privacy_gui/page/instant_setup/model/impl/night_mode_step.dart';
import 'package:privacy_gui/page/instant_setup/model/impl/personal_wifi_step.dart';
import 'package:privacy_gui/page/instant_setup/model/pnp_step.dart';
import 'package:privacy_gui/providers/auth/_auth.dart';
import 'package:privacy_gui/providers/connectivity/mixin.dart';
import 'package:shared_preferences/shared_preferences.dart';

final pnpProvider =
    NotifierProvider<BasePnpNotifier, PnpState>(() => PnpNotifier());

const pnpReconnectInitialDelay = Duration(seconds: 8);
const pnpReconnectRetryDelay = Duration(seconds: 3);
const pnpReconnectMaxAttempts = 14;
const pnpReconnectDeadline = Duration(seconds: 90);

// Retry only readiness checks after a save has interrupted local networking.
// The caller keeps the accepted transaction latched; this never saves again.
Future<bool> waitForPnpPostSaveReconnect({
  required Future<void> Function() probe,
  Duration initialDelay = pnpReconnectInitialDelay,
  Duration retryDelay = pnpReconnectRetryDelay,
  int maxAttempts = pnpReconnectMaxAttempts,
  Future<void> Function(Duration)? delay,
  bool Function()? shouldContinue,
  bool Function(Object)? shouldRetry,
}) async {
  assert(maxAttempts > 0);
  final wait = delay ?? Future<void>.delayed;
  if (initialDelay > Duration.zero) await wait(initialDelay);
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    if (shouldContinue?.call() == false) return false;
    try {
      await probe();
      return shouldContinue?.call() != false;
    } catch (error) {
      if (shouldRetry?.call(error) == false) rethrow;
      if (attempt + 1 == maxAttempts) return false;
    }
    await wait(retryDelay);
  }
  return false;
}

bool isExpectedPnpRouter(String? expectedSerial, String? actualSerial) {
  final expected = expectedSerial?.trim();
  final actual = actualSerial?.trim();
  return expected?.isNotEmpty == true && expected == actual;
}

/// Whether the save transaction may leave the router's existing admin password
/// alone instead of setting it to the WiFi password.
///
/// [routerPasswordSet] is the tri-state answer from the router: null means it
/// could not be asked. Unknown must not preserve. Finishing PnP with a
/// factory-default router still on its default credentials is the one outcome a
/// dropped packet may not cause, and setting a password on a router that
/// already had one is the safer error of the two.
bool shouldPreserveExistingAdminPassword({
  required bool isRouterUnconfigured,
  required bool? routerPasswordSet,
}) =>
    isRouterUnconfigured && (routerPasswordSet ?? false);

/// The passwords the post-save check tries, in order.
///
/// When the save set the admin password to the WiFi password, that one goes
/// first, and the password PnP logged in with is kept for a save that did not
/// land. The order matters on core7: after a wrong password, CheckAdminPassword3
/// refuses every check with ErrorPasswordCheckDelayed until its delay runs out,
/// the right password included. The check waits that delay out before the next
/// candidate, so a wrong first guess costs a failed attempt and the wait, and
/// the likelier password goes first.
List<String> pnpPostSaveAdminPasswordCandidates({
  required String? currentPassword,
  required String? wifiPassword,
  required bool didSetAdminPassword,
}) {
  final candidates = <String>[];
  if (didSetAdminPassword && wifiPassword?.isNotEmpty == true) {
    candidates.add(wifiPassword!);
  }
  if (currentPassword?.isNotEmpty == true &&
      !candidates.contains(currentPassword)) {
    candidates.add(currentPassword!);
  }
  return candidates;
}

abstract class BasePnpNotifier extends Notifier<PnpState> {
  @override
  PnpState build() => const PnpState(
        deviceInfo: null,
        attachedPassword: '',
      );

  ///
  PnpStepState getStepState(int index) {
    return state.stepStateList[index] ??
        const PnpStepState(status: StepViewStatus.data, data: {});
  }

  void setStepState(int index, PnpStepState stepState) {
    final stepStateData = Map<int, PnpStepState>.from(state.stepStateList);
    stepStateData[index] = stepState;
    state = state.copyWith(stepStateList: stepStateData);
  }

  void setStepStatus(int index, {required StepViewStatus status}) {
    final stepStateData = Map<int, PnpStepState>.from(state.stepStateList);
    final target = stepStateData[index] ??
        const PnpStepState(status: StepViewStatus.loading, data: {});
    stepStateData[index] = target.copyWith(status: status);
    state = state.copyWith(stepStateList: stepStateData);
  }

  void setStepData(int index, {required Map<String, dynamic> data}) {
    final stepStateData = Map<int, PnpStepState>.from(state.stepStateList);
    final target = stepStateData[index] ??
        const PnpStepState(status: StepViewStatus.loading, data: {});
    stepStateData[index] = target.copyWith(
        data: Map.fromEntries(target.data.entries)..addAll(data));
    state = state.copyWith(stepStateList: stepStateData);
    logger.d('[PnP]: Set step <$index> data - ${state.stepStateList[index]}');
  }

  void setStepError(int index, {Object? error}) {
    final stepStateData = Map<int, PnpStepState>.from(state.stepStateList);
    final target = stepStateData[index] ??
        const PnpStepState(status: StepViewStatus.loading, data: {});
    stepStateData[index] = target.copyWith(error: error);
    state = state.copyWith(stepStateList: stepStateData);
  }

  Map<String, dynamic>? getData(JNAPAction action) {
    return (state.data[action] as JNAPSuccess?)?.output;
  }
  // abstract functions

  Future fetchDeviceInfo([bool clearCurrentSN = true]);
  Future checkAdminPassword(String? password);
  Future checkInternetConnection([int retries = 1]);
  Future checkRouterConfigured();
  Future<AutoConfigurationSettings?> autoConfigurationCheck();
  Future<bool> isRouterPasswordSet();
  Future fetchData();
  Future save();
  Future<void> acknowledgeAutoConfigurationIfNeeded() => Future<void>.value();
  bool get didSetAdminPasswordDuringSave => false;
  Future testConnectionReconnected();

  /// Whether the app holds a login to the router, so that PnP can skip
  /// logging in before it goes on.
  bool isLoggedIn();

  /// Whether the router is now serving the WiFi settings the user entered.
  ///
  /// Returns true when there is nothing to compare or the comparison could not
  /// be made: this gates a *corrective re-save*, so an inconclusive answer must
  /// never trigger one.
  Future<bool> verifyWifiSettingsApplied();
  Future fetchDevices();
  void setForceLogin(bool force);
  void setAttachedPassword(String? password);

  // Personal WiFi
  PnpWiFiSettings getDefaultWiFiSettings();
  // Guest WiFi
  ({String name, String password}) getDefaultGuestWiFiNameAndPassPhrase();
  // Auto Master
  Future<AutoMasterStatus?> checkAutoMasterStatus();
  Stream<AutoMasterStatus?> pollAutoMasterStatus();
  Stream<AutoMasterStatus?> pollAutoMasterUntilRunning();
  void setAutoMasterStatusOnEntry(AutoMasterStatus? status);
}

class PnpNotifier extends BasePnpNotifier with AvailabilityChecker {
  bool _acknowledgementNeededAfterMaster = false;
  bool _acknowledgementCompleted = false;
  bool _didSetAdminPasswordDuringSave = false;
  Future<void>? _acknowledgementOperation;

  @override
  bool get didSetAdminPasswordDuringSave => _didSetAdminPasswordDuringSave;

  @override
  Future fetchDeviceInfo([bool clearCurrentSN = true]) async {
    final deviceInfo = await ref
        .read(routerRepositoryProvider)
        .send(
          JNAPAction.getDeviceInfo,
          type: CommandType.local,
          fetchRemote: true,
          retries: 10,
          timeoutMs: 3000,
        )
        .then((result) => NodeDeviceInfo.fromJson(result.output))
        .catchError((e) {
      logger.i('[PnP]: Failed to fetch device info');
      throw ExceptionFetchDeviceInfo();
    });
    // check current sn and clear it
    final prefs = await SharedPreferences.getInstance();
    if (clearCurrentSN) {
      await prefs.remove(pCurrentSN);
    }
    await prefs.setString(pPnpConfiguredSN, deviceInfo.serialNumber);
    // Pause polling
    ref.read(pollingProvider.notifier).paused = true;
    // Build/Update better actions
    buildBetterActions(deviceInfo.services);
    ref.read(routerRepositoryProvider).send(JNAPAction.getDeviceMode,
        fetchRemote: true, cacheLevel: CacheLevel.noCache);
    state = state.copyWith(deviceInfo: deviceInfo);
  }

  @override
  Future checkAdminPassword(String? password) async {
    if (password == null) {
      throw ExceptionInvalidAdminPassword();
    }
    await ref
        .read(authProvider.notifier)
        .localLogin(password, pnp: true, guardError: false)
        .then((value) {
      // Clear the password in pnp state once logging in successfully
      setAttachedPassword(null);
      // The router has just vouched for this credential, so whatever rotation
      // we had recorded is now behind us. Without this clear, the sticky
      // `complete` status keeps reading as "your password is stale" for ever:
      // the gate would throw again on the very next check, drop the session
      // this login just created, and ask for the password again — the #1180
      // login loop, where CheckAdminPassword returns 200 and the user is
      // logged out anyway.
      state = state.copyWith(autoMasterRotatedSinceLogin: false);
    }).catchError(
            (error) => throw ExceptionInvalidAdminPassword(
                delayTimeRemaining: _passwordCheckDelay(error as JNAPError)),
            // A wrong password, in each action pnpCheckAdminPassword resolves
            // to: CheckAdminPassword2 answers _ErrorUnauthorized, and
            // CheckAdminPassword3 (core7) answers ErrorInvalidAdminPassword.
            test: (error) =>
                error is JNAPError &&
                (error.result == errorJNAPUnauthorized ||
                    error.result == errorInvalidAdminPassword));
  }

  /// The delay CheckAdminPassword3 reports with a wrong password. JNAPError
  /// carries the output JSON-encoded in `error`, or the result code when there
  /// is no output.
  Duration? _passwordCheckDelay(JNAPError error) {
    try {
      final output = jsonDecode(error.error ?? '');
      final seconds = output is Map ? output['delayTimeRemaining'] : null;
      return seconds is int && seconds > 0 ? Duration(seconds: seconds) : null;
    } on FormatException {
      return null;
    }
  }

  /// check internet connection within 30 seconds
  ///
  /// Throws [ExceptionInvalidAdminPassword] if the router rejects the
  /// credential, and [ExceptionNoInternetConnection] if it answers but the WAN
  /// is down. Conflating the two is what sent #1180 to the troubleshooter: after
  /// Auto Master rotated the admin password, this call went out with the stale
  /// credential, got a 401, and reported "no internet" — so the user was told
  /// their brand-new ISP settings had failed.
  @override
  Future checkInternetConnection([int retries = 1]) async {
    Future<bool> isInternetConnected() async {
      bool isConnected = false;
      for (int i = 0; i < retries; i++) {
        logger.i(
            '[PnP]: Check internet connections MAX retries <$retries>, i=$i');
        try {
          final result = await ref.read(routerRepositoryProvider).send(
                JNAPAction.getInternetConnectionStatus,
                fetchRemote: true,
                auth: true,
                retries: 0,
                cacheLevel: CacheLevel.noCache,
              );
          isConnected =
              result.output['connectionStatus'] == 'InternetConnected';
        } on JNAPError catch (error) {
          // A rejected credential says nothing about the WAN. Retrying cannot
          // help either — the password will not become correct — and each round
          // spends one of the router's 5 CGI auth attempts before it locks the
          // account, so bail out immediately instead of looping.
          if (error.result == errorJNAPUnauthorized) {
            logger.e(
                '[PnP]: Internet check was unauthorized - the credential is stale, not the WAN');
            throw ExceptionInvalidAdminPassword();
          }
          isConnected = false;
        } catch (_) {
          // Anything else (timeout, unreachable, unparseable) is genuinely
          // inconclusive about the WAN, so let the retry loop have another go.
          isConnected = false;
        }
        if (isConnected) {
          break;
        }
        await Future.delayed(const Duration(seconds: 3));
      }
      return isConnected;
    }

    final isOnline = await isInternetConnected();
    // final isOnline = await testPing();
    if (!isOnline) {
      throw ExceptionNoInternetConnection();
    }
    return true;
  }

  @override
  Future<AutoConfigurationSettings?> autoConfigurationCheck() async {
    if (!serviceHelper.isSupportPnP(state.deviceInfo?.services)) {
      logger.i('[PnP]: The router does NOT support PNP!');
      return null;
    }
    final repo = ref.read(routerRepositoryProvider);
    final result = await repo
        .send(
          JNAPAction.getAutoConfigurationSettings,
          fetchRemote: true,
          cacheLevel: CacheLevel.noCache,
        )
        .then<AutoConfigurationSettings?>(
            (data) => AutoConfigurationSettings.fromMap(data.output))
        .onError((error, stackTrace) => null);
    logger.d('[PnP]: Auto Configuration Check result: $result');
    return result;
  }

  @override
  Future<bool> isRouterPasswordSet() =>
      // Unknown counts as configured for this caller. The answer drives
      // routing, and guessing "not set" would bounce a configured router back
      // into PnP.
      _queryRouterPasswordSet().then((isSet) => isSet ?? true);

  /// The admin-password query with "could not ask the router" kept distinct
  /// from yes and no, because the two callers need it to fall opposite ways.
  /// Routing wants an unknown answer to read as configured; the save path must
  /// read it as not set, or a dropped packet decides to leave a factory-default
  /// router on its default credentials.
  Future<bool?> _queryRouterPasswordSet() {
    final transaction = JNAPTransactionBuilder(
      commands: [
        const MapEntry(JNAPAction.isAdminPasswordDefault, {}),
        const MapEntry(JNAPAction.isAdminPasswordSetByUser, {}),
      ],
      auth: true,
    );
    final repo = ref.read(routerRepositoryProvider);
    return repo
        .transaction(
      transaction,
      fetchRemote: true,
      cacheLevel: CacheLevel.noCache,
    )
        .then<bool?>((response) {
      bool isAdminPasswordDefault = (response.data
                  .firstWhereOrNull((element) =>
                      element.key == JNAPAction.isAdminPasswordDefault)
                  ?.value as JNAPSuccess?)
              ?.output['isAdminPasswordDefault'] ??
          false;
      bool isAdminPasswordSetByUser = (response.data
                  .firstWhereOrNull((element) =>
                      element.key == JNAPAction.isAdminPasswordSetByUser)
                  ?.value as JNAPSuccess?)
              ?.output['isAdminPasswordSetByUser'] ??
          true;
      logger.d(
          '[PnP]: Admin changed? isAdminPasswordDefault=$isAdminPasswordDefault, isAdminPasswordSetByUser=$isAdminPasswordSetByUser');
      return !isAdminPasswordDefault || isAdminPasswordSetByUser;
    }).onError<Object>((error, stackTrace) {
      logger.w('[PnP]: Could not read the admin password state', error: error);
      return null;
    });
  }

  @override
  Future fetchData() async {
    // if (state.deviceInfo == null) {
    //   await fetchDeviceInfo();
    // }
    bool isSupportNodeLight =
        serviceHelper.isSupportLedMode(state.deviceInfo?.services);
    final transaction = JNAPTransactionBuilder(
      commands: [
        const MapEntry(JNAPAction.getSimpleWiFiSettings, {}),
        const MapEntry(JNAPAction.getGuestRadioSettings, {}),
        if (isSupportNodeLight)
          const MapEntry(JNAPAction.getLedNightModeSetting, {}),
        const MapEntry(JNAPAction.getAutoConfigurationSettings, {}),
        const MapEntry(JNAPAction.getBluetoothAutoOnboardingSettings, {}),
        const MapEntry(JNAPAction.getRadioInfo, {}),
        const MapEntry(JNAPAction.getWANSettings, {}),
        const MapEntry(JNAPAction.getFirmwareUpdateSettings, {}),
      ],
      auth: true,
    );
    return ref
        .read(routerRepositoryProvider)
        .transaction(transaction, fetchRemote: true, retries: 10)
        .then((response) {
      final dataMap = Map.fromEntries(response.data);
      state = state.copyWith(data: dataMap);
      // Check if the device is pre-paired
      final autoConfigResult =
          (dataMap[JNAPAction.getAutoConfigurationSettings] as JNAPSuccess?)
              ?.output;
      if (autoConfigResult != null) {
        final autoConfig = AutoConfigurationSettings.fromMap(autoConfigResult);
        final isPrePaired = autoConfig.autoConfigurationMethod ==
            AutoConfigurationMethod.preConfigured;
        state = state.copyWith(isPrePaired: isPrePaired);
        logger.d('[PnP]: isPrePaired=$isPrePaired');
      }
    });
  }

  @override
  PnpWiFiSettings getDefaultWiFiSettings() {
    final getRadioInfoJson = getData(JNAPAction.getRadioInfo);
    if (getRadioInfoJson == null) {
      return const PnpWiFiSettings(isSplitMode: false, radios: []);
    }

    final getRadioInfo = GetRadioInfo.fromMap(getRadioInfoJson);
    // Note: RouterRadio.band is already in the same format as
    // getSimpleWiFiSettings (e.g. '2.4GHz', no 'RADIO_' prefix), so it can be
    // used directly as the per-band key in save().
    final pnpRadios = getRadioInfo.radios
        .map((r) => PnpWiFiRadio(
              radioId: r.radioID,
              band: r.band,
              ssid: r.settings.ssid,
              password: r.settings.wpaPersonalSettings?.passphrase ?? '',
              security: r.settings.security,
              isEnabled: r.settings.isEnabled,
            ))
        .toList();

    // Determine split mode: check if any radio has different SSID or password
    final firstRadio = pnpRadios.firstOrNull;
    final isSplitMode = firstRadio != null &&
        pnpRadios.any((r) =>
            r.ssid != firstRadio.ssid || r.password != firstRadio.password);

    return PnpWiFiSettings(isSplitMode: isSplitMode, radios: pnpRadios);
  }

  @override
  ({String name, String password}) getDefaultGuestWiFiNameAndPassPhrase() {
    String? name, passphrase;
    final guestRadioSettingsJson = getData(JNAPAction.getGuestRadioSettings);
    if (guestRadioSettingsJson != null) {
      final guestRadioSettings =
          GuestRadioSettings.fromMap(guestRadioSettingsJson);
      final radios = guestRadioSettings.radios;
      name = radios.firstOrNull?.guestSSID;
      passphrase = radios.firstOrNull?.guestWPAPassphrase;
    }
    return (name: name ?? '', password: passphrase ?? '');
  }

  @override
  Future save() async {
    try {
      await _saveOnce();
    } on ExceptionSavingChanges catch (error) {
      final innerError = error.error;
      if (!state.isRouterUnConfigured ||
          innerError is! JNAPError ||
          innerError.result != errorAlreadyMaster) {
        rethrow;
      }
      // #1748: firmware rejected `SetDeviceMode Master` because the router is
      // already Master — Auto Master made it so after PnP read the mode.
      // Nothing was written: firmware aborts the actions after a failing one
      // and commits the transaction only when every action succeeded
      // (linksys/JNAP openwrt-jnap/src/cgi/jnap_cgi.c,
      // `ServerContext_Free(ctx, fHandled && !fError)`). Every mode-dependent
      // part of the save (SetDeviceMode, the closing command, the admin
      // password, the acknowledgement) was built from the stale value, so
      // re-read the mode and rebuild the save once from it. Only when the
      // router itself no longer answers Unconfigured: a failed or
      // still-Unconfigured re-read keeps the original error instead of
      // guessing.
      logger.w('[PnP]: Router is already Master, re-reading the device mode');
      final isConfigured = await checkRouterConfigured()
          .then((_) => !state.isRouterUnConfigured)
          .onError((e, _) {
        logger.w('[PnP]: Re-reading device mode failed: $e');
        return false;
      });
      if (!isConfigured) rethrow;
      logger.i(
          '[PnP]: Device mode is no longer Unconfigured, saving again without SetDeviceMode');
      await _saveOnce();
    }
  }

  Future _saveOnce() async {
    // store current configured SN
    final deviceInfo = state.deviceInfo;
    final prefs = await SharedPreferences.getInstance();
    if (deviceInfo != null) {
      prefs.setString(pPnpConfiguredSN, deviceInfo.serialNumber);
    }
    final isGuestWiFiSupport =
        serviceHelper.isSupportGuestNetwork(deviceInfo?.services);
    final isNightModeSupport =
        serviceHelper.isSupportLedMode(deviceInfo?.services);

    // processing data
    final defaultWiFiSettings = getDefaultWiFiSettings();
    final defaultGuestWiFi = getDefaultGuestWiFiNameAndPassPhrase();
    // A first-boot hook may already have imported the device passphrase. Do
    // not replace that user-set password with the WiFi password during PnP.
    final preserveExistingAdminPassword = shouldPreserveExistingAdminPassword(
      isRouterUnconfigured: state.isRouterUnConfigured,
      routerPasswordSet: await _queryRouterPasswordSet(),
    );
    final didSetAdminPassword =
        state.isRouterUnConfigured && !preserveExistingAdminPassword;
    _didSetAdminPasswordDuringSave = didSetAdminPassword;
    // if configured call setUserAcknowledgedAutoConfiguration else call setAdminPassword
    final closeCommand = state.isRouterUnConfigured
        ? JNAPAction.pnpSetAdminPassword
        : JNAPAction.setUserAcknowledgedAutoConfiguration;
    final closeData = state.isRouterUnConfigured
        ? {'adminPassword': defaultWiFiSettings.primaryRadio?.password ?? ''}
        : <String, dynamic>{};
    final autoConfigurationData =
        getData(JNAPAction.getAutoConfigurationSettings);
    final autoConfiguration = autoConfigurationData == null
        ? null
        : AutoConfigurationSettings.fromMap(autoConfigurationData);
    final acknowledgeAfterMaster = state.isRouterUnConfigured &&
        autoConfiguration?.isAutoConfigurationSupported == true &&
        autoConfiguration?.userAcknowledgedAutoConfiguration != true;
    _acknowledgementNeededAfterMaster = acknowledgeAfterMaster;
    _acknowledgementCompleted = !acknowledgeAfterMaster;
    // personal wifi
    final wifiStateData = getStepState(PersonalWiFiStep.id).data;
    final isSplitMode = wifiStateData['isSplitMode'] as bool? ?? false;
    final getRadioInfoJson = getData(JNAPAction.getRadioInfo) ?? {};
    final getRadioInfo = GetRadioInfo.fromMap(getRadioInfoJson);

    // Resolve the new (ssid, password) for a given band.
    //  - split mode: from wifiStateData['perBandSettings'][band]
    //  - unified mode: the same ssid/password for every band
    // Returns null when there is no override for this band (leave it as-is).
    ({String ssid, String password})? resolveBandCredential(String band) {
      if (isSplitMode) {
        final perBandSettings =
            wifiStateData['perBandSettings'] as Map<String, dynamic>? ?? {};
        final bandSettings = perBandSettings[band] as Map<String, dynamic>?;
        if (bandSettings == null) {
          return null;
        }
        return (
          ssid: bandSettings['ssid'] as String? ?? '',
          password: bandSettings['password'] as String? ?? '',
        );
      }
      final primaryRadio = defaultWiFiSettings.primaryRadio;
      return (
        ssid: wifiStateData['ssid'] as String? ?? primaryRadio?.ssid ?? '',
        password: wifiStateData['password'] as String? ??
            primaryRadio?.password ??
            '',
      );
    }

    // Build SetRadioSettings from the current radio info, overriding only the
    // ssid and passphrase per band. Every other field (mode/channel/
    // channelWidth/broadcastSSID/security) is preserved straight from the
    // device, which avoids the security-downgrade problem that
    // SetSimpleWiFiSettings had (getSimpleWiFiSettings could report 'None').
    final newRadios = getRadioInfo.radios.map((r) {
      final credential = resolveBandCredential(r.band);
      if (credential == null) {
        return NewRadioSettings(radioID: r.radioID, settings: r.settings);
      }
      return NewRadioSettings(
        radioID: r.radioID,
        settings: r.settings.copyWith(
          ssid: credential.ssid,
          // copyWith uses `x ?? this.x`, so passing null keeps the existing
          // value. Only update the passphrase when the band actually uses a
          // WPA personal key (open networks have no wpaPersonalSettings).
          wpaPersonalSettings: r.settings.wpaPersonalSettings
              ?.copyWith(passphrase: credential.password),
        ),
      );
    }).toList();
    final setRadioSettings = SetRadioSettings(radios: newRadios);

    // Only write if a band's ssid/password actually differs from the current
    // router values (applies to both unified and split modes).
    final isWiFiChanged = getRadioInfo.radios.any((r) {
      final credential = resolveBandCredential(r.band);
      if (credential == null) {
        return false;
      }
      return credential.ssid != r.settings.ssid ||
          credential.password !=
              (r.settings.wpaPersonalSettings?.passphrase ?? '');
    });
    // guest wifi
    final guestWifiStateData = getStepState(GuestWiFiStep.id).data;
    final isGuestEnabled = guestWifiStateData['isEnabled'] as bool? ?? false;
    final guestWiFiName =
        guestWifiStateData['ssid'] as String? ?? defaultGuestWiFi.name;
    final guestWiFiPassphase =
        guestWifiStateData['password'] as String? ?? defaultGuestWiFi.password;
    final guestWifiRadioSettingsJson =
        getData(JNAPAction.getGuestRadioSettings) ?? {};
    var guestRadioSettings =
        GuestRadioSettings.fromMap(guestWifiRadioSettingsJson);
    var setGuestRadioSettings =
        SetGuestRadioSettings.fromGuestRadioSettings(guestRadioSettings);
    setGuestRadioSettings =
        setGuestRadioSettings.copyWith(isGuestNetworkEnabled: isGuestEnabled);
    if (isGuestEnabled) {
      setGuestRadioSettings =
          setGuestRadioSettings.copyWith(isGuestNetworkEnabled: isGuestEnabled);
      var radios = setGuestRadioSettings.radios
          .map((e) => e.copyWith(
              guestSSID: guestWiFiName, guestWPAPassphrase: guestWiFiPassphase))
          .toList();
      setGuestRadioSettings = setGuestRadioSettings.copyWith(radios: radios);
    }
    // Night mode
    final nightModeStateData = getStepState(NightModeStep.id).data;
    final isNightModeEnabled =
        nightModeStateData['isEnabled'] as bool? ?? false;
    var nightModeSettings =
        NodeLightSettings(isNightModeEnable: isNightModeEnabled);
    if (isNightModeEnabled) {
      nightModeSettings = nightModeSettings.copyWith(startHour: 20, endHour: 8);
    }
    // enable auto firmware update
    final firmwareUpdateSettingsJson =
        getData(JNAPAction.getFirmwareUpdateSettings);
    final firmwareUpdateSettings = firmwareUpdateSettingsJson != null
        ? FirmwareUpdateSettings.fromMap(firmwareUpdateSettingsJson)
            .copyWith(
                updatePolicy: FirmwareUpdateSettings.firmwareUpdatePolicyAuto)
            .toMap()
        : <String, dynamic>{};
    // set device mode to master if router is unconfigured

    // Build transaction commands
    final transaction = JNAPTransactionBuilder(commands: [
      if (isWiFiChanged)
        MapEntry(JNAPAction.setRadioSettings, setRadioSettings.toMap()),
      if (isGuestWiFiSupport)
        MapEntry(
            JNAPAction.setGuestRadioSettings, setGuestRadioSettings.toMap()),
      if (isNightModeSupport && isNightModeEnabled)
        MapEntry(JNAPAction.setLedNightModeSetting, nightModeSettings.toMap()),
      MapEntry(JNAPAction.setFirmwareUpdateSettings, firmwareUpdateSettings),
      if (state.isRouterUnConfigured)
        const MapEntry(JNAPAction.setDeviceMode, {'mode': 'Master'}),
      if (!preserveExistingAdminPassword) MapEntry(closeCommand, closeData),
    ], auth: true);
    final repo = ref.read(routerRepositoryProvider);

    return repo
        .transaction(
          transaction,
          fetchRemote: true,
          cacheLevel: CacheLevel.noCache,
          sideEffectOverrides:
              const JNAPSideEffectOverrides(maxRetry: 18, retryDelayInSec: 10),
        )
        .catchError((error) {
          // Connection error,
          logger.d('[PnP]: Local connection changed while saving');
          throw ExceptionNeedToReconnect();
        },
            test: (error) =>
                error is ClientException || error is JNAPSideEffectError)
        .onError((error, stackTrace) {
          if (error is ExceptionNeedToReconnect) {
            throw error;
          }
          // Saving error
          throw ExceptionSavingChanges(error);
        })
        .then((_) async => await Future.delayed(const Duration(seconds: 3)))
        .then((_) => testConnectionReconnected())
        .then((_) {
          if (!didSetAdminPassword) {
            if (preserveExistingAdminPassword) {
              logger.i(
                '[PnP]: Preserving the existing user-set admin password',
              );
            }
            return Future<void>.value();
          }
          return checkAdminPassword(defaultWiFiSettings.primaryRadio?.password)
              .onError((error, stackTrace) {
            if (error is ExceptionInvalidAdminPassword) {
              throw error;
            }
            // GetDeviceInfo can return before authenticated JNAP services are
            // ready after the LAN restart. Let the reconnect flow retry the
            // existing save rather than offering to submit it again.
            throw ExceptionNeedToReconnect();
          });
        })
        .whenComplete(() => prefs.remove(pPnpConfiguredSN));
    // return Future.delayed(Duration(seconds: 5));
  }

  @override
  Future<void> acknowledgeAutoConfigurationIfNeeded() {
    if (!_acknowledgementNeededAfterMaster || _acknowledgementCompleted) {
      return Future<void>.value();
    }

    return _acknowledgementOperation ??=
        _performAutoConfigurationAcknowledgement()
            .whenComplete(() => _acknowledgementOperation = null);
  }

  Future<void> _performAutoConfigurationAcknowledgement() async {
    try {
      // The original SetDeviceMode transaction and its side effects have
      // completed before this is called. The acknowledgement action is valid
      // only after the device is Master, so it must remain a separate call.
      await ref.read(routerRepositoryProvider).send(
            JNAPAction.setUserAcknowledgedAutoConfiguration,
            auth: true,
            fetchRemote: true,
            cacheLevel: CacheLevel.noCache,
            retries: 3,
          );
      _acknowledgementCompleted = true;
      _acknowledgementNeededAfterMaster = false;
    } catch (error) {
      throw ExceptionSavingChanges(error);
    }
  }

  @override
  Future testConnectionReconnected() async {
    // Test connect to the propor router
    //
    // This is the sole arbiter of "router not found" once the Auto Master poll
    // exhausts its budget, so it must not hinge on a single packet: retry a
    // couple of times before condemning the connection. A router that is still
    // finishing its restart answers on the second or third try.
    //
    // It is also deliberately a LAN reachability check, not a WAN connectivity
    // check. The PnP flow already confirmed the Internet connection before the
    // final save restarted local networking.
    final expectedSerial = state.deviceInfo?.serialNumber;
    final result = await ref
        .read(routerRepositoryProvider)
        .send(JNAPAction.getDeviceInfo,
            fetchRemote: true,
            cacheLevel: CacheLevel.noCache,
            retries: 2,
            timeoutMs: 5000)
        .onError((error, stackTrace) {
      // Can't get device info
      throw ExceptionNeedToReconnect();
    });
    final deviceInfo = NodeDeviceInfo.fromJson(result.output);
    if (!isExpectedPnpRouter(expectedSerial, deviceInfo.serialNumber)) {
      throw ExceptionNeedToReconnect();
    }
    return;
  }

  @override
  bool isLoggedIn() =>
      (ref.read(authProvider).value?.loginType ?? LoginType.none) !=
      LoginType.none;

  @override
  Future<bool> verifyWifiSettingsApplied() async {
    final wifiData = state.stepStateList[PersonalWiFiStep.id]?.data ?? {};
    final isSplitMode = wifiData['isSplitMode'] as bool? ?? false;

    // Collect expected SSIDs (support split mode)
    Set<String> expectedSSIDs = {};
    if (isSplitMode) {
      final perBandSettings =
          wifiData['perBandSettings'] as Map<String, dynamic>? ?? {};
      for (final entry in perBandSettings.entries) {
        final value = entry.value as Map<String, dynamic>? ?? {};
        final ssid = value['ssid'] as String?;
        if (ssid != null && ssid.isNotEmpty) {
          expectedSSIDs.add(ssid);
        }
      }
    } else {
      final ssid = wifiData['ssid'] as String?;
      if (ssid != null && ssid.isNotEmpty) {
        expectedSSIDs.add(ssid);
      }
    }

    // Only verify if user has set SSID
    if (expectedSSIDs.isEmpty) return true;

    try {
      // Fetch current WiFi settings from router
      final radioInfoResult = await ref.read(routerRepositoryProvider).send(
            JNAPAction.getRadioInfo,
            auth: true,
            fetchRemote: true,
            cacheLevel: CacheLevel.noCache,
          );
      final radioInfo = GetRadioInfo.fromMap(radioInfoResult.output);
      final currentSSIDs = radioInfo.radios.map((r) => r.settings.ssid).toSet();

      // Check if any expected SSID matches current settings
      if (expectedSSIDs.any((ssid) => currentSSIDs.contains(ssid))) {
        logger.d('[PnP]: WiFi settings verified - SSID matches');
        return true;
      }
      logger.w(
          '[PnP]: WiFi settings mismatch - expected: $expectedSSIDs, current: $currentSSIDs. Re-saving...');
      return false;
    } catch (e) {
      // API call failed, log warning but continue flow
      logger.w('[PnP]: Failed to verify WiFi settings: $e. Continuing...');
      return true;
    }
  }

  @override
  Future<void> checkRouterConfigured() async {
    final isFirstFetch = state.isUnconfigured == null;
    final repo = ref.read(routerRepositoryProvider);
    final isUnconfigured = await repo
        .send(JNAPAction.getDeviceMode, fetchRemote: true)
        .then((value) =>
            (value.output['mode'] ?? 'Unconfigured') == 'Unconfigured');
    state = state.copyWith(isUnconfigured: isUnconfigured);
    if (isUnconfigured && isFirstFetch) {
      throw ExceptionRouterUnconfigured();
    }
  }

  @override
  Future fetchDevices() {
    final repo = ref.read(routerRepositoryProvider);
    return repo
        .send(
      JNAPAction.getDevices,
      auth: true,
      fetchRemote: true,
      cacheLevel: CacheLevel.noCache,
    )
        .then((result) {
      final deviceList = List.from(
        result.output['devices'],
      )
          .map((e) => LinksysDevice.fromMap(e))
          .where((device) => device.nodeType != null || device.isAuthority)
          .toList();
      state = state.copyWith(childNodes: deviceList);
    });
  }

  @override
  void setAttachedPassword(String? password) {
    state = state.copyWith(attachedPassword: () => password);
  }

  @override
  void setForceLogin(bool force) {
    state = state.copyWith(forceLogin: force);
  }

  /// Notes a freshly-read status and returns it unchanged.
  ///
  /// `running` is the only reading that *dates* the rotation — firmware reports
  /// it just while make-Master is working, whereas `complete` latches on for
  /// good. Every status read in this class funnels through here so no call site
  /// has to remember to record it, and so the record cannot depend on which of
  /// the three reads (single-shot or either poll) happened to catch the window.
  AutoMasterStatus? _observeAutoMasterStatus(AutoMasterStatus? status) {
    if (status == AutoMasterStatus.running &&
        !state.autoMasterRotatedSinceLogin) {
      logger.i('[PnP]: Auto Master is running - our credential is now stale');
      state = state.copyWith(autoMasterRotatedSinceLogin: true);
    }
    return status;
  }

  /// Whether this router serves GetAutoMasterStatus, which only Setup12
  /// defines (#1923). Without it, none of the reads below goes out, and each
  /// answers as on firmware that does not support it.
  bool get _isAutoMasterSupported =>
      serviceHelper.isSupportAutoMaster(state.deviceInfo?.services);

  @override
  Future<AutoMasterStatus?> checkAutoMasterStatus() async {
    if (!_isAutoMasterSupported) return null;
    try {
      final result = await ref.read(routerRepositoryProvider).send(
            JNAPAction.getAutoMasterStatus,
            auth: false,
            fetchRemote: true,
            cacheLevel: CacheLevel.noCache,
            retries: 0,
            timeoutMs: 5000,
          );
      final response = GetAutoMasterStatusResponse.fromMap(result.output);
      logger.d('[PnP]: Auto Master status: ${response.autoMasterStatus}');
      return _observeAutoMasterStatus(response.autoMasterStatus);
    } catch (e) {
      // 401 is deliberately in here with the rest. The request carries no
      // credential (auth: false), so an unauthorized result cannot mean
      // make-Master rotated the admin password — it means this firmware still
      // serves GetAutoMasterStatus as auth-required. That is indistinguishable
      // from the action being unsupported, and both degrade the same way: no
      // Auto Master detection, PnP runs twice. Returning null keeps that
      // degradation; throwing would send the user to login on the very first
      // check.
      logger.d('[PnP]: GetAutoMasterStatus not supported or failed: $e');
      return null;
    }
  }

  @override
  Stream<AutoMasterStatus?> pollAutoMasterStatus() {
    if (!_isAutoMasterSupported) return const Stream.empty();
    return ref
        .read(routerRepositoryProvider)
        .scheduledCommand(
          action: JNAPAction.getAutoMasterStatus,
          auth: false,
          // The stream's own length IS the give-up rule, so its duration has to
          // be predictable: make-Master takes the router's HTTP service away for
          // the better part of a minute, and while it is gone the router may
          // answer anything or nothing at all. Counting failures would be
          // reading noise; instead every attempt is capped so the total is
          // bounded — 24 x (3s request + 5s delay) = 192s, against ~65s of
          // observed downtime and ~115s for Auto Master end to end.
          maxRetry: 24,
          requestTimeoutOverride: 3000,
          retryDelayInMilliSec: 5000,
          firstDelayInMilliSec: 1000,
          condition: (result) {
            if (result is JNAPSuccess) {
              final status =
                  AutoMasterStatus.fromValue(result.output['autoMasterStatus']);
              return status == AutoMasterStatus.complete ||
                  status == AutoMasterStatus.idle ||
                  status == AutoMasterStatus.failed;
            }
            return false;
          },
          onCompleted: (exceedMaxRetry) {
            logger.d(
                '[PnP]: Auto Master polling done, exceeded max: $exceedMaxRetry');
          },
        )
        .map((result) {
      // Unauthorized is not special-cased here. The poll sends no credential
      // (auth: false), so a 401 means the firmware still requires auth for this
      // action rather than that make-Master rotated the password. It falls
      // through to null below, same as an unsupported action: no detection, and
      // PnP runs its second pass. Since no credential is sent, re-polling
      // cannot burn the CGI auth-attempt budget, so no early terminator is
      // needed to protect it.
      if (result is JNAPSuccess) {
        final status =
            AutoMasterStatus.fromValue(result.output['autoMasterStatus']);
        logger.d('[PnP]: Auto Master polling status: $status');
        return _observeAutoMasterStatus(status);
      }
      return null;
    });
  }

  /// Poll Auto Master status waiting for it to *start* (Idle -> Running).
  ///
  /// Unlike [pollAutoMasterStatus] (which waits for Auto Master to *finish*),
  /// this is used right after WAN comes up (the ISP-save WAN-up point) where
  /// the status is very likely still `Idle` during the make-Master delay
  /// window. It stops as soon as the status becomes `running` (the case we
  /// want to catch), or `complete`/`failed` (in case make-Master finished so
  /// fast we miss the running edge). It keeps polling on `idle`/error/`null`.
  @override
  Stream<AutoMasterStatus?> pollAutoMasterUntilRunning() {
    if (!_isAutoMasterSupported) return const Stream.empty();
    return ref
        .read(routerRepositoryProvider)
        .scheduledCommand(
          action: JNAPAction.getAutoMasterStatus,
          auth: false,
          maxRetry: 18,
          // Same reasoning as pollAutoMasterStatus: cap each attempt so the
          // stream's duration is bounded and a slow answer costs one 8s round
          // rather than stalling the wait.
          requestTimeoutOverride: 3000,
          retryDelayInMilliSec: 5000,
          firstDelayInMilliSec: 1000,
          condition: (result) {
            if (result is JNAPSuccess) {
              final status =
                  AutoMasterStatus.fromValue(result.output['autoMasterStatus']);
              return status == AutoMasterStatus.running ||
                  status == AutoMasterStatus.complete ||
                  status == AutoMasterStatus.failed;
            }
            return false;
          },
          onCompleted: (exceedMaxRetry) {
            logger.d(
                '[PnP]: Auto Master wait-for-running done, exceeded max: $exceedMaxRetry');
          },
        )
        .map((result) {
      // See pollAutoMasterStatus: unauthorized falls through to null because
      // this poll sends no credential.
      if (result is JNAPSuccess) {
        final status =
            AutoMasterStatus.fromValue(result.output['autoMasterStatus']);
        logger.d('[PnP]: Auto Master wait-for-running status: $status');
        return _observeAutoMasterStatus(status);
      }
      return null;
    });
  }

  @override
  void setAutoMasterStatusOnEntry(AutoMasterStatus? status) {
    state = state.copyWith(autoMasterStatusOnEntry: () => status);
  }
}
