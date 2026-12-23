import type { SourcedAnswers } from './compose';

const JNAP = 'http://linksys.com/jnap/';

export const routerAnswers: SourcedAnswers = {
  [`${JNAP}router/GetWANSettings5`]: {
    source:
      'JNAP reference, router/GetWANSettings5. wanType and mtu as the recorded GetWANStatus3 reports them. wanTaggingSettings is present because the recorded services include vlantagging; its limits are the VLAN range the 1.x app allows (internet_settings_provider.dart and internet_settings_view.dart), since the router reads its own from its configuration (get_wan_vlan_lower_limit in linksys/JNAP router.lua, copied in the docs vault under raw/1982-wins-2026-12-03) and no record shows them.',
    answer: {
      result: 'OK',
      output: { wanType: 'DHCP', mtu: 0, wanTaggingSettings: { isEnabled: false, vlanLowerLimit: 5, vlanUpperLimit: 4094 } },
    },
  },
  [`${JNAP}router/GetIPv6Settings2`]: {
    source:
      'JNAP reference, router/GetIPv6Settings2. Automatic is the IPv6 type the recorded GetWANStatus3 pairs with DHCP in supportedWANCombinations. Automatic IPv6 is on: the recording shows a link-local IPv6 address on the WAN while wanIPv6Status is Disconnected, so the router tries IPv6 and the ISP gives none. The DUID is the DUID-LL (type 3, hardware type 1) of the recorded WAN MAC address.',
    answer: {
      result: 'OK',
      output: { wanType: 'Automatic', ipv6AutomaticSettings: { isIPv6AutomaticEnabled: true }, duid: '00:03:00:01:02:E2:E0:00:00:07' },
    },
  },
  [`${JNAP}router/GetMACAddressCloneSettings`]: {
    source: 'JNAP reference, router/GetMACAddressCloneSettings, with cloning off, so without the macAddress the reference gives only when it is on.',
    answer: { result: 'OK', output: { isMACAddressCloneEnabled: false } },
  },
};
