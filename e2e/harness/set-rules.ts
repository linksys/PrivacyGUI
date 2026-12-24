import type { SetRule, SideEffectRule } from './jnap-mock';
import { isOnlyCheckRequest } from './requests';

interface RadioSettingsRequest {
  radios: { radioID: string; settings: Record<string, unknown> }[];
}

interface GuestRadio {
  radioID: string;
  [field: string]: unknown;
}

interface GuestRadioSettingsRequest {
  isGuestNetworkEnabled: boolean;
  radios: GuestRadio[];
}

interface LanSettingsRequest {
  ipAddress?: string;
  networkPrefixLength?: number;
  hostName?: string;
  isDHCPEnabled?: boolean;
  dhcpSettings?: Record<string, unknown>;
}

const SET_DEVICE_MODE = 'http://linksys.com/jnap/nodes/smartmode/SetDeviceMode';
const SET_FIRMWARE_UPDATE_SETTINGS = 'http://linksys.com/jnap/firmwareupdate/SetFirmwareUpdateSettings';
const WAN_TYPE_SETTINGS = [
  'pppoeSettings',
  'tpSettings',
  'telstraSettings',
  'staticSettings',
  'bridgeSettings',
  'dsliteSettings',
  'wirelessModeSettings',
];
const LAN_SETTINGS_INPUTS = ['ipAddress', 'networkPrefixLength', 'hostName', 'isDHCPEnabled', 'dhcpSettings'] as const;
const DDNS_PROVIDER_SETTINGS: Record<string, string | undefined> = {
  None: undefined,
  DynDNS: 'dynDNSSettings',
  TZO: 'tzoSettings',
  'No-IP': 'noipSettings',
};

const setRadioSettings: SetRule = (store, request) => {
  const { radios } = request as RadioSettingsRequest;
  store.updateOutputs('wirelessap/GetRadioInfo', (output) => {
    const stored = output.radios as { radioID: string; settings: unknown }[];
    for (const radio of radios) {
      const target = stored.find((r) => r.radioID === radio.radioID);
      if (target) target.settings = structuredClone(radio.settings);
    }
  });
};

const setGuestRadioSettings: SetRule = (store, request) => {
  const { isGuestNetworkEnabled, radios } = request as GuestRadioSettingsRequest;
  store.updateOutputs('guestnetwork/GetGuestRadioSettings', (output) => {
    output.isGuestNetworkEnabled = isGuestNetworkEnabled;
    const stored = output.radios as GuestRadio[];
    for (const radio of radios) {
      const index = stored.findIndex((r) => r.radioID === radio.radioID);
      if (index >= 0) stored[index] = { ...stored[index], ...structuredClone(radio) };
    }
  });
};

const setAdminPassword: SetRule = (store, request) => {
  const { adminPassword } = request as { adminPassword?: unknown };
  if (typeof adminPassword !== 'string' || adminPassword === '') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/core/SetAdminPassword without an adminPassword');
    return;
  }
  store.setAdminPassword(adminPassword);
  store.updateOutputs('core/IsAdminPasswordDefault', (output) => {
    output.isAdminPasswordDefault = false;
  });
};

const setDeviceMode: SetRule = (store, request) => {
  const { mode } = request as { mode?: unknown };
  if (typeof mode !== 'string') {
    store.violation(`JNAP mock has no rule for ${SET_DEVICE_MODE} without a mode`);
    return;
  }
  store.updateOutputs('nodes/smartmode/GetDeviceMode', (output) => {
    if (output.mode === mode) {
      store.violation(`JNAP mock has no rule for ${SET_DEVICE_MODE} to the mode the router is already in (${mode}); the firmware refuses it`);
      return;
    }
    output.mode = mode;
  });
};

const setUserAcknowledgedAutoConfiguration: SetRule = (store) => {
  store.updateOutputs('nodes/setup/GetAutoConfigurationSettings', (output) => {
    output.userAcknowledgedAutoConfiguration = true;
  });
};

const setFirmwareUpdateSettings: SetRule = (store, request) => {
  const { updatePolicy, autoUpdateWindow } = request as { updatePolicy?: unknown; autoUpdateWindow?: unknown };
  if (typeof updatePolicy !== 'string' || typeof autoUpdateWindow !== 'object' || autoUpdateWindow === null) {
    store.violation(`JNAP mock has no rule for ${SET_FIRMWARE_UPDATE_SETTINGS} without an updatePolicy and an autoUpdateWindow`);
    return;
  }
  store.updateOutputs('firmwareupdate/GetFirmwareUpdateSettings', (output) => {
    Object.assign(output, structuredClone(request as Record<string, unknown>));
  });
};

const setWanSettings: SetRule = (store, request) => {
  const { wanTaggingSettings, ...settings } = request as Record<string, unknown>;
  if (typeof settings.wanType !== 'string') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/router/SetWANSettings without wanType');
    return;
  }
  store.updateOutputs('router/GetWANSettings', (output) => {
    for (const key of WAN_TYPE_SETTINGS) delete output[key];
    Object.assign(output, structuredClone(settings));
    const stored = output.wanTaggingSettings as Record<string, unknown> | undefined;
    if (stored && wanTaggingSettings) {
      const { vlanLowerLimit, vlanUpperLimit } = stored;
      output.wanTaggingSettings = { ...structuredClone(wanTaggingSettings as object), vlanLowerLimit, vlanUpperLimit };
    }
  });
  if (settings.wanType !== 'Bridge') return;
  const lan = store.readOutput('router/GetLANSettings');
  if (typeof lan?.hostName !== 'string') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/router/SetWANSettings to Bridge without a GetLANSettings host name');
    return;
  }
  return { redirection: { hostName: lan.hostName, domain: 'local' } };
};

const setIpv6Settings: SetRule = (store, request) => {
  const { wanType, ipv6AutomaticSettings } = request as Record<string, unknown>;
  if (typeof wanType !== 'string') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/router/SetIPv6Settings without wanType');
    return;
  }
  store.updateOutputs('router/GetIPv6Settings', (output) => {
    output.wanType = wanType;
    delete output.ipv6AutomaticSettings;
    if (ipv6AutomaticSettings) output.ipv6AutomaticSettings = structuredClone(ipv6AutomaticSettings);
  });
};

const setMacAddressCloneSettings: SetRule = (store, request) => {
  const { isMACAddressCloneEnabled, macAddress } = request as Record<string, unknown>;
  if (typeof isMACAddressCloneEnabled !== 'boolean') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/router/SetMACAddressCloneSettings without isMACAddressCloneEnabled');
    return;
  }
  if (isMACAddressCloneEnabled && typeof macAddress !== 'string') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/router/SetMACAddressCloneSettings with the clone on and no macAddress');
    return;
  }
  store.updateOutputs('router/GetMACAddressCloneSettings', (output) => {
    output.isMACAddressCloneEnabled = isMACAddressCloneEnabled;
    delete output.macAddress;
    if (isMACAddressCloneEnabled) output.macAddress = macAddress;
  });
};

const setRemoteSetting: SetRule = (store, request) => {
  const { isEnabled } = request as Record<string, unknown>;
  if (typeof isEnabled !== 'boolean') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/ui/SetRemoteSetting without isEnabled');
    return;
  }
};

const setLanSettings: SetRule = (store, request) => {
  const lan = request as LanSettingsRequest;
  const missing = LAN_SETTINGS_INPUTS.filter((input) => lan[input] === undefined);
  if (missing.length > 0) {
    store.violation(`JNAP mock has no rule for http://linksys.com/jnap/router/SetLANSettings without ${missing.join(', ')}`);
    return;
  }
  const before = store.readOutput('router/GetLANSettings');
  store.updateOutputs('router/GetLANSettings', (output) => {
    for (const input of LAN_SETTINGS_INPUTS) output[input] = structuredClone(lan[input]);
  });
  if (before && before.ipAddress !== lan.ipAddress) store.moveAway();
};

const setDdnsSettings: SetRule = (store, request) => {
  const settings = request as Record<string, unknown>;
  const provider = settings.ddnsProvider;
  if (typeof provider !== 'string') {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/ddns/SetDDNSSettings without ddnsProvider');
    return;
  }
  if (!(provider in DDNS_PROVIDER_SETTINGS)) {
    store.violation(`JNAP mock has no rule for http://linksys.com/jnap/ddns/SetDDNSSettings with the provider ${provider}`);
    return;
  }
  const settingsKey = DDNS_PROVIDER_SETTINGS[provider];
  if (settingsKey && typeof settings[settingsKey] !== 'object') {
    store.violation(`JNAP mock has no rule for http://linksys.com/jnap/ddns/SetDDNSSettings with ${provider} and no ${settingsKey}`);
    return;
  }
  store.updateOutputs('ddns/GetDDNSSettings', (output) => {
    for (const key of Object.values(DDNS_PROVIDER_SETTINGS)) if (key) delete output[key];
    output.ddnsProvider = provider;
    if (settingsKey) output[settingsKey] = structuredClone(settings[settingsKey]);
  });
};

function setRuleList(read: string, write: string): SetRule {
  return (store, request) => {
    const { rules } = request as { rules?: unknown };
    if (!Array.isArray(rules)) {
      store.violation(`JNAP mock has no rule for http://linksys.com/jnap/${write} without rules`);
      return;
    }
    store.updateOutputs(read, (output) => {
      output.rules = structuredClone(rules);
    });
  };
}

const refreshNodesWirelessNetworkConnections: SetRule = () => {};

const updateFirmwareNow: SetRule = (store, request) => {
  if (!isOnlyCheckRequest(request)) {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/nodes/firmwareupdate/UpdateFirmwareNow without onlyCheck');
  }
};

export const defaultSetRules: Record<string, SetRule> = {
  'wirelessap/SetRadioSettings': setRadioSettings,
  'guestnetwork/SetGuestRadioSettings': setGuestRadioSettings,
  'nodes/firmwareupdate/UpdateFirmwareNow': updateFirmwareNow,
  'core/SetAdminPassword': setAdminPassword,
  'nodes/smartmode/SetDeviceMode': setDeviceMode,
  'nodes/setup/SetUserAcknowledgedAutoConfiguration': setUserAcknowledgedAutoConfiguration,
  'firmwareupdate/SetFirmwareUpdateSettings': setFirmwareUpdateSettings,
  'router/SetWANSettings': setWanSettings,
  'router/SetIPv6Settings': setIpv6Settings,
  'router/SetMACAddressCloneSettings': setMacAddressCloneSettings,
  'ui/SetRemoteSetting': setRemoteSetting,
  'router/SetLANSettings': setLanSettings,
  'ddns/SetDDNSSettings': setDdnsSettings,
  'firewall/SetSinglePortForwardingRules': setRuleList('firewall/GetSinglePortForwardingRules', 'firewall/SetSinglePortForwardingRules'),
  'firewall/SetPortRangeForwardingRules': setRuleList('firewall/GetPortRangeForwardingRules', 'firewall/SetPortRangeForwardingRules'),
  'firewall/SetPortRangeTriggeringRules': setRuleList('firewall/GetPortRangeTriggeringRules', 'firewall/SetPortRangeTriggeringRules'),
  'nodes/networkconnections/RefreshNodesWirelessNetworkConnections': refreshNodesWirelessNetworkConnections,
};

const WIFI_SAVE: SideEffectRule = {
  source:
    'Bench records of this M63TS-EU on FW 1.2.5.26111117 in the docs vault: raw/bench-1x-new-rows-t0-pnp-save-2026-11-30/README.md and raw/bench-1x-save-pipeline-t1mjs-2026-12-01/RESULT.md, where core/Transaction {SetRadioSettings3, SetGuestRadioSettings2} answered WirelessInterruption.',
  sideEffects: () => ['WirelessInterruption'],
};

const LAN_SAVE: SideEffectRule = {
  source:
    'Bench records of this M63TS-EU on FW 1.2.5.26111117 in the docs vault: every SetLANSettings answered WiredInterruption and WirelessInterruption (raw/bench-1x-instant-safety-dns-1982-2026-12-03/RESULT.md), and one that added a DHCP reservation answered DHCPRestart before them (raw/bench-1x-new-rows-t0-pnp-save-2026-11-30/RESULT.md, w8; raw/bench-1x-pnp-lan-renames-1835-2026-12-04/RESULT.md, SP-w8).',
  sideEffects: (store, request) => {
    const before = store.readOutput('router/GetLANSettings')?.dhcpSettings as { reservations?: unknown } | undefined;
    const after = (request as LanSettingsRequest).dhcpSettings as { reservations?: unknown } | undefined;
    const reservationsChanged = JSON.stringify(before?.reservations ?? []) !== JSON.stringify(after?.reservations ?? []);
    return reservationsChanged ? ['DHCPRestart', 'WiredInterruption', 'WirelessInterruption'] : ['WiredInterruption', 'WirelessInterruption'];
  },
};

export const defaultSideEffects: Record<string, SideEffectRule> = {
  'wirelessap/SetRadioSettings': WIFI_SAVE,
  'guestnetwork/SetGuestRadioSettings': WIFI_SAVE,
  'router/SetLANSettings': LAN_SAVE,
};
