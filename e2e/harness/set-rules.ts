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

interface LanSettingsRequest {
  ipAddress?: string;
  networkPrefixLength?: number;
  hostName?: string;
  isDHCPEnabled?: boolean;
  dhcpSettings?: Record<string, unknown>;
}

const LAN_SETTINGS_INPUTS = ['ipAddress', 'networkPrefixLength', 'hostName', 'isDHCPEnabled', 'dhcpSettings'] as const;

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

const setLanSettings: SetRule = (store, request) => {
  const lan = request as LanSettingsRequest;
  const missing = LAN_SETTINGS_INPUTS.filter((input) => lan[input] === undefined);
  if (missing.length > 0) {
    store.violation(`JNAP mock has no rule for http://linksys.com/jnap/router/SetLANSettings without ${missing.join(', ')}`);
    return;
  }
  store.updateOutputs('router/GetLANSettings', (output) => {
    for (const input of LAN_SETTINGS_INPUTS) output[input] = structuredClone(lan[input]);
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
  'router/SetLANSettings': setLanSettings,
  'nodes/firmwareupdate/UpdateFirmwareNow': updateFirmwareNow,
};
