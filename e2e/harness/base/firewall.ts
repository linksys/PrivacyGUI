import type { SourcedAnswers } from './compose';

const JNAP = 'http://linksys.com/jnap/';

export const firewallAnswers: SourcedAnswers = {
  [`${JNAP}firewall/GetSinglePortForwardingRules`]: {
    source:
      'JNAP reference sample of firewall/GetSinglePortForwardingRules, with the description shortened to fit its own maxDescriptionLength of 12. The server address is inside the recorded LAN.',
    answer: {
      result: 'OK',
      output: {
        rules: [{ isEnabled: true, externalPort: 3074, protocol: 'TCP', internalServerIPAddress: '192.168.1.150', internalPort: 3074, description: 'Xbox Live' }],
        maxDescriptionLength: 12,
        maxRules: 20,
      },
    },
  },
  [`${JNAP}firewall/GetPortRangeForwardingRules`]: {
    source: 'JNAP reference sample of firewall/GetPortRangeForwardingRules. The server address is inside the recorded LAN.',
    answer: {
      result: 'OK',
      output: {
        rules: [
          { isEnabled: true, firstExternalPort: 6888, lastExternalPort: 6900, protocol: 'Both', internalServerIPAddress: '192.168.1.150', description: 'BitTorrent' },
        ],
        maxDescriptionLength: 12,
        maxRules: 15,
      },
    },
  },
  [`${JNAP}firewall/GetPortRangeTriggeringRules`]: {
    source: "JNAP reference sample of firewall/GetPortRangeTriggeringRules, with a description in place of the sample's placeholder custom.",
    answer: {
      result: 'OK',
      output: {
        rules: [{ isEnabled: true, firstTriggerPort: 12000, lastTriggerPort: 12050, firstForwardedPort: 12000, lastForwardedPort: 12050, description: 'Voice chat' }],
        maxDescriptionLength: 12,
        maxRules: 15,
      },
    },
  },
};
