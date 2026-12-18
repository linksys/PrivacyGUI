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

const SET_DEVICE_MODE = 'http://linksys.com/jnap/nodes/smartmode/SetDeviceMode';
const SET_FIRMWARE_UPDATE_SETTINGS = 'http://linksys.com/jnap/firmwareupdate/SetFirmwareUpdateSettings';
const SET_WAN_SETTINGS = 'http://linksys.com/jnap/router/SetWANSettings';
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
  const { wanTaggingSettings, ...settings } = structuredClone(request as Record<string, unknown>);
  if (typeof settings.wanType !== 'string') {
    store.violation(`JNAP mock has no rule for ${SET_WAN_SETTINGS} without a wanType`);
    return;
  }
  store.updateOutputs('router/GetWANSettings', (output) => {
    for (const key of WAN_TYPE_SETTINGS) delete output[key];
    Object.assign(output, settings);
    if (wanTaggingSettings !== undefined) {
      output.wanTaggingSettings = { ...(output.wanTaggingSettings as Record<string, unknown>), ...(wanTaggingSettings as Record<string, unknown>) };
    }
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
  'nodes/firmwareupdate/UpdateFirmwareNow': updateFirmwareNow,
  'core/SetAdminPassword': setAdminPassword,
  'nodes/smartmode/SetDeviceMode': setDeviceMode,
  'nodes/setup/SetUserAcknowledgedAutoConfiguration': setUserAcknowledgedAutoConfiguration,
  'firmwareupdate/SetFirmwareUpdateSettings': setFirmwareUpdateSettings,
  'router/SetWANSettings': setWanSettings,
};
