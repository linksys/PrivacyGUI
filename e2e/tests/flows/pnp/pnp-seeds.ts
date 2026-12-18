import { recordedData } from '../../../harness/app-test';
import { actionBaseName, type JnapData, type JnapMock, type JnapResponse } from '../../../harness/jnap-mock';

// Each answer names its source (E2E-D12). "Reference" is wiki/lswf/jnap-full.md in the docs vault.

const JNAP = 'http://linksys.com/jnap/';
const GET_AUTO_MASTER_STATUS = `${JNAP}nodes/setup/GetAutoMasterStatus`;

// lib/constants/jnap_const.dart, defaultAdminPassword.
const FACTORY_DEFAULT_ADMIN_PASSWORD = 'admin';

interface Radio {
  radioID: string;
  band: string;
  settings: { ssid: string; security: string; wpaPersonalSettings?: { passphrase: string } };
}

function recordedEntry(baseName: string): [string, JnapResponse] {
  const entry = Object.entries(recordedData).find(([action]) => actionBaseName(action) === baseName);
  if (!entry?.[1].output) throw new Error(`the recorded data has no ${baseName}`);
  return entry;
}

export function recordedOutput(baseName: string): Record<string, unknown> {
  return structuredClone(recordedEntry(baseName)[1].output!);
}

function recordedAction(baseName: string): string {
  return recordedEntry(baseName)[0];
}

function recordedRadios(): Radio[] {
  return recordedOutput('wirelessap/GetRadioInfo').radios as Radio[];
}

// The radio whose password PnP sets as the admin password (lib/page/instant_setup/data/pnp_wifi_settings.dart, primaryRadio).
export function primaryWifiPassword(): string {
  const radios = recordedRadios();
  const primary = radios.find((radio) => radio.band.includes('2.4')) ?? radios[0];
  return primary.settings.wpaPersonalSettings!.passphrase;
}

function ok(output: Record<string, unknown>): JnapResponse {
  return { result: 'OK', output };
}

function recordedWith(baseName: string, change: Record<string, unknown>): JnapData {
  return { [recordedAction(baseName)]: ok({ ...recordedOutput(baseName), ...change }) };
}

function autoMasterStatus(status: 'Failed' | 'Complete'): JnapData {
  return { [GET_AUTO_MASTER_STATUS]: ok({ autoMasterStatus: status }) };
}

// The three values that send boot to PnP (lib/route/router_provider.dart, _autoConfigurationLogic): the recorded answers, one field each.
export function bootToPnpValues(): JnapData {
  return {
    ...recordedWith('nodes/setup/GetAutoConfigurationSettings', { userAcknowledgedAutoConfiguration: false }),
    ...recordedWith('core/IsAdminPasswordDefault', { isAdminPasswordDefault: true }),
    ...recordedWith('nodes/setup/IsAdminPasswordSetByUser', { isAdminPasswordSetByUser: false }),
  };
}

// The reads PnP sends that the recording does not hold (lib/page/instant_setup/data/pnp_provider.dart, fetchData and checkAutoMasterStatus).
export function pnpReads(): JnapData {
  const wanConnection = recordedOutput('router/GetWANStatus').wanConnection as Record<string, unknown>;
  return {
    // Not in the reference (Setup12). Shape from lib/core/jnap/models/auto_master_status.dart, GetAutoMasterStatusResponse;
    // Failed is what the bench M63 answered after a factory reset and after PnP (docs vault, raw/bench-1923-2026-11-25/RESULT.md).
    ...autoMasterStatus('Failed'),
    // Reference sample, one entry per recorded radio.
    [`${JNAP}nodes/setup/GetSimpleWiFiSettings`]: ok({
      simpleWiFiSettings: recordedRadios().map((radio) => ({
        band: radio.band,
        ssid: radio.settings.ssid,
        security: radio.settings.security,
        passphrase: radio.settings.wpaPersonalSettings?.passphrase ?? '',
      })),
    }),
    // Reference sample.
    [`${JNAP}nodes/autoonboarding/GetBluetoothAutoOnboardingSettings`]: ok({ isAutoOnboardingEnabled: true }),
    // Reference shape, with the recorded connection's WAN type and MTU. The sample's VLAN range of 123 to 123 is a placeholder,
    // replaced by the 5 to 4094 the app allows (lib/page/advanced_settings/internet_settings/providers/internet_settings_provider.dart).
    [`${JNAP}router/GetWANSettings5`]: ok({
      wanType: wanConnection.wanType,
      mtu: wanConnection.mtu,
      wanTaggingSettings: { isEnabled: false, vlanLowerLimit: 5, vlanUpperLimit: 4094 },
    }),
  };
}

// The ISP settings pages' reads the recording does not hold (lib/core/jnap/extensions/batch_extension.dart, fetchInternetSettings).
export function ispSettingsReads(): JnapData {
  return {
    // Reference sample.
    [`${JNAP}router/GetIPv6Settings2`]: ok({
      wanType: 'Automatic',
      ipv6AutomaticSettings: { isIPv6AutomaticEnabled: false, ipv6rdTunnelMode: 'Automatic' },
      duid: '00:02:03:09:05:05:00:25:9C:12:7B:00',
    }),
    // Reference sample with cloning off; the reference holds macAddress only when cloning is on.
    [`${JNAP}router/GetMACAddressCloneSettings`]: ok({ isMACAddressCloneEnabled: false }),
  };
}

// A configured router that checks for firmware updates but does not install them (reference enum FirmwareUpdatePolicy),
// so PnP's switch to installing them shows in its save.
export function firmwareUpdatesCheckOnly(): JnapData {
  return recordedWith('firmwareupdate/GetFirmwareUpdateSettings', { updatePolicy: 'AutomaticallyCheck' });
}

// A factory reset router: the PnP values, an unconfigured device mode (reference enum) and the factory default
// admin password (docs vault, bench-recipe-1x-pnp, s2).
export function seedFactoryReset(mock: JnapMock): void {
  mock.seed({
    ...bootToPnpValues(),
    ...pnpReads(),
    ...recordedWith('nodes/smartmode/GetDeviceMode', { mode: 'Unconfigured' }),
  });
  mock.setAdminPassword(FACTORY_DEFAULT_ADMIN_PASSWORD);
}

// Auto Master has made the router Master, and its admin password is now the Wi-Fi password
// (lib/core/jnap/models/auto_master_status.dart, AutoMasterStatus.complete).
export function seedAutoMasterFinished(mock: JnapMock): void {
  mock.seed({
    ...autoMasterStatus('Complete'),
    ...recordedWith('nodes/smartmode/GetDeviceMode', { mode: 'Master' }),
    ...recordedWith('core/IsAdminPasswordDefault', { isAdminPasswordDefault: false }),
  });
  mock.setAdminPassword(primaryWifiPassword());
}

// The ISP wants PPPoE and the router is on DHCP: a WAN port with no WAN connection (reference enum InternetConnectionStatus).
// GetWANStatus is the recorded answer still negotiating, without wanConnection, which the reference leaves out unless Connected.
export function noWanConnection(): JnapData {
  const { wanConnection: _, ...status } = recordedOutput('router/GetWANStatus');
  return {
    ...recordedWith('nodes/setup/GetInternetConnectionStatus', { connectionStatus: 'NoWANConnection' }),
    [recordedAction('router/GetWANStatus')]: ok({ ...status, wanStatus: 'Connecting' }),
  };
}

// The ISP has answered PPPoE: the recorded connection as PPPoE, without the DHCP-only lease (reference, WANConnectionInfo),
// state Connected (reference, present only for PPPoE), and the recorded internet status.
export function pppoeConnected(): JnapData {
  const status = recordedOutput('router/GetWANStatus');
  const { dhcpLeaseMinutes: _, ...connection } = status.wanConnection as Record<string, unknown>;
  return {
    [recordedAction('router/GetWANStatus')]: ok({
      ...status,
      detectedWANType: 'PPPoE',
      state: 'Connected',
      wanConnection: { ...connection, wanType: 'PPPoE' },
    }),
    [recordedAction('nodes/setup/GetInternetConnectionStatus')]: ok(recordedOutput('nodes/setup/GetInternetConnectionStatus')),
  };
}
