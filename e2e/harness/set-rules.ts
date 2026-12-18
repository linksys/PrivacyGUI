import type { SetRule } from './jnap-mock';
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

const WAN_TYPE_SETTINGS = [
  'pppoeSettings',
  'tpSettings',
  'telstraSettings',
  'staticSettings',
  'bridgeSettings',
  'dsliteSettings',
  'wirelessModeSettings',
];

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
  store.updateOutputs('ui/GetRemoteSetting', (output) => {
    output.isEnabled = isEnabled;
  });
};

const updateFirmwareNow: SetRule = (store, request) => {
  if (!isOnlyCheckRequest(request)) {
    store.violation('JNAP mock has no rule for http://linksys.com/jnap/nodes/firmwareupdate/UpdateFirmwareNow without onlyCheck');
  }
};

export const defaultSetRules: Record<string, SetRule> = {
  'wirelessap/SetRadioSettings': setRadioSettings,
  'guestnetwork/SetGuestRadioSettings': setGuestRadioSettings,
  'router/SetWANSettings': setWanSettings,
  'router/SetIPv6Settings': setIpv6Settings,
  'router/SetMACAddressCloneSettings': setMacAddressCloneSettings,
  'ui/SetRemoteSetting': setRemoteSetting,
  'nodes/firmwareupdate/UpdateFirmwareNow': updateFirmwareNow,
};
