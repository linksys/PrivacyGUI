import { recordedOutput } from '../../harness/app-test';
import type { JnapData } from '../../harness/jnap-mock';

const JNAP = 'http://linksys.com/jnap/';

const wanStatus = recordedOutput('router/GetWANStatus');
const wanConnection = wanStatus.wanConnection as { wanType: string; mtu: number };

export const BRIDGE_REDIRECTION = { hostName: 'linksys00082', domain: 'local' };

export const internetSettingsReads: JnapData = {
  // The JNAP reference's GetWANSettings5 output for the WAN type and MTU of the recorded GetWANStatus3, without the optional
  // wanTaggingSettings and domainName: a router without WAN tagging, given no domain name by its upstream.
  [`${JNAP}router/GetWANSettings5`]: {
    result: 'OK',
    output: { wanType: wanConnection.wanType, mtu: wanConnection.mtu },
  },
  // The JNAP reference's GetIPv6Settings2 sample, with a DUID-LL of the recorded WAN MAC address in place of the example DUID.
  [`${JNAP}router/GetIPv6Settings2`]: {
    result: 'OK',
    output: {
      wanType: 'Automatic',
      ipv6AutomaticSettings: { isIPv6AutomaticEnabled: false, ipv6rdTunnelMode: 'Automatic' },
      duid: `00:03:00:01:${wanStatus.macAddress as string}`,
    },
  },
  // The JNAP reference's GetMACAddressCloneSettings sample, with the clone turned off, which drops its MAC address.
  [`${JNAP}router/GetMACAddressCloneSettings`]: {
    result: 'OK',
    output: { isMACAddressCloneEnabled: false },
  },
};

export const bridgeSaveAnswer: JnapData = {
  // The JNAP reference's SetWANSettings4 sample as it is, the latest version it holds. Its host name is not the recorded
  // LAN host name, so the address the app goes to can only come from this answer.
  [`${JNAP}router/SetWANSettings5`]: {
    result: 'OK',
    output: { redirection: BRIDGE_REDIRECTION },
  },
};
