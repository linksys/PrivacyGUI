import { actionBaseName, type JnapData } from './jnap-mock';

type Output = Record<string, unknown>;

export interface Scenario {
  source: string;
  change: (data: JnapData, name: string) => JnapData;
  adminPassword?: (data: JnapData) => string;
}

export interface ScenarioStart {
  data: JnapData;
  adminPassword?: string;
}

const FACTORY_DEFAULT_ADMIN_PASSWORD = 'admin';

function replaceOutput(data: JnapData, name: string, baseName: string, replace: (output: Output) => Output): JnapData {
  const entry = Object.entries(data).find(([action, answer]) => actionBaseName(action) === baseName && answer.output);
  if (!entry) throw new Error(`the scenario ${name} changes ${baseName}, which the data does not hold`);
  const [action, answer] = entry;
  return { [action]: { ...structuredClone(answer), output: replace(structuredClone(answer.output!)) } };
}

function changeOutput(data: JnapData, name: string, baseName: string, change: Output): JnapData {
  return replaceOutput(data, name, baseName, (output) => ({ ...output, ...change }));
}

function pnpValues(data: JnapData, name: string): JnapData {
  return {
    ...changeOutput(data, name, 'nodes/setup/GetAutoConfigurationSettings', { userAcknowledgedAutoConfiguration: false }),
    ...changeOutput(data, name, 'core/IsAdminPasswordDefault', { isAdminPasswordDefault: true }),
    ...changeOutput(data, name, 'nodes/setup/IsAdminPasswordSetByUser', { isAdminPasswordSetByUser: false }),
  };
}

function primaryWifiPassword(data: JnapData): string {
  const radios = (Object.entries(data).find(([action]) => actionBaseName(action) === 'wirelessap/GetRadioInfo')?.[1].output?.radios ?? []) as {
    band: string;
    settings: { wpaPersonalSettings?: { passphrase: string } };
  }[];
  const primary = radios.find((radio) => radio.band.includes('2.4')) ?? radios[0];
  const passphrase = primary?.settings.wpaPersonalSettings?.passphrase;
  if (!passphrase) throw new Error('the scenario autoMasterDone needs a radio with a passphrase');
  return passphrase;
}

export const scenarios = {
  pnp: {
    source:
      'The three values that send boot to PnP, from _autoConfigurationLogic in lib/route/router_provider.dart: auto configuration not acknowledged, and an admin password that is the default and was not set by the user.',
    change: pnpValues,
  },
  factoryReset: {
    source:
      "PnP on a router back from a factory reset: device mode Unconfigured (JNAP reference, SmartMode) and the factory default admin password (defaultAdminPassword in lib/constants/jnap_const.dart), as the bench reads it after a reset (docs vault, wiki/privacygui/testing/bench-recipes/1x-pnp/bench-recipe-1x-pnp.md, s2).",
    change: (data, name) => ({ ...pnpValues(data, name), ...changeOutput(data, name, 'nodes/smartmode/GetDeviceMode', { mode: 'Unconfigured' }) }),
    adminPassword: () => FACTORY_DEFAULT_ADMIN_PASSWORD,
  },
  autoMasterDone: {
    source:
      'Auto Master has made the router Master, and its admin password is now the Wi-Fi password (AutoMasterStatus.complete in lib/core/jnap/models/auto_master_status.dart; the primary radio of primaryRadio in lib/page/instant_setup/data/pnp_wifi_settings.dart).',
    change: (data, name) => ({
      ...changeOutput(data, name, 'nodes/setup/GetAutoMasterStatus', { autoMasterStatus: 'Complete' }),
      ...changeOutput(data, name, 'nodes/smartmode/GetDeviceMode', { mode: 'Master' }),
      ...changeOutput(data, name, 'core/IsAdminPasswordDefault', { isAdminPasswordDefault: false }),
    }),
    adminPassword: primaryWifiPassword,
  },
  noWanConnection: {
    source:
      'A WAN port with no WAN connection (JNAP reference, InternetConnectionStatus NoWANConnection): GetWANStatus is still connecting and holds no wanConnection, which the reference gives only once connected.',
    change: (data, name) => ({
      ...changeOutput(data, name, 'nodes/setup/GetInternetConnectionStatus', { connectionStatus: 'NoWANConnection' }),
      ...replaceOutput(data, name, 'router/GetWANStatus', ({ wanConnection: _, ...status }) => ({ ...status, wanStatus: 'Connecting' })),
    }),
  },
  guestWifiOn: {
    source: 'The recorded guest network, turned on.',
    change: (data, name) => changeOutput(data, name, 'guestnetwork/GetGuestRadioSettings', { isGuestNetworkEnabled: true }),
  },
  customDnsAndWins: {
    source:
      'Three DNS servers and a WINS server on the LAN, the values this M63TS-EU held on the bench (docs vault, raw/bench-1x-instant-safety-dns-1982-2026-12-03/RESULT.md, w1).',
    change: (data, name) =>
      replaceOutput(data, name, 'router/GetLANSettings', (lan) => ({
        ...lan,
        dhcpSettings: { ...(lan.dhcpSettings as Output), dnsServer1: '8.8.8.8', dnsServer2: '8.8.4.4', dnsServer3: '1.1.1.1', winsServer: '192.168.1.5' },
      })),
  },
} satisfies Record<string, Scenario>;

export type ScenarioName = keyof typeof scenarios;

export function applyScenarios(base: JnapData, names: readonly ScenarioName[]): ScenarioStart {
  let data = structuredClone(base);
  let adminPassword: string | undefined;
  for (const name of names) {
    const scenario: Scenario = scenarios[name];
    data = { ...data, ...scenario.change(data, name) };
    adminPassword = scenario.adminPassword?.(data) ?? adminPassword;
  }
  return { data, adminPassword };
}
