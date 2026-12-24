import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/errors/refusal_reason.dart';
import 'package:privacy_gui/core/usp/errors/usp_refusal_reason.dart';

void main() {
  group('refusalReasonOf', () {
    test('each name in the FWDEV#204 contract reads as its own reason', () {
      // The contract's tables (FWDEV#204 GUI API, 2026-10-09; IPv6 port
      // services, 2026-10-14), spelled out rather than read off the enum.
      const contract = {
        'ErrorRulesOverlap': RefusalReason.rulesOverlap,
        'ErrorTooManyRules': RefusalReason.tooManyRules,
        'ErrorInvalidInternalServerIPAddress':
            RefusalReason.invalidInternalServerIpAddress,
        'ErrorDescriptionTooLong': RefusalReason.descriptionTooLong,
        'ErrorInvalidDestinationIPAddress':
            RefusalReason.invalidDestinationIpAddress,
        'ErrorInvalidDestinationMACAddress':
            RefusalReason.invalidDestinationMacAddress,
        'ErrorMultipleDestinations': RefusalReason.multipleDestinations,
        'ErrorInvalidSourceRestriction': RefusalReason.invalidSourceRestriction,
        'ErrorNoPortRanges': RefusalReason.noPortRanges,
        'ErrorInvalidPortRange': RefusalReason.invalidPortRange,
        'ErrorInvalidPort': RefusalReason.invalidPort,
        'ErrorDescriptionInUse': RefusalReason.descriptionInUse,
      };
      contract.forEach((name, reason) {
        expect(refusalReasonOf('$name: some detail.'), reason, reason: name);
      });
      expect(RefusalReason.values.toSet()..remove(RefusalReason.unknown),
          contract.values.toSet(),
          reason: 'every reason is one the contract names');
    });

    test('the measured messages (bench 2.0.3, 2026-10-12)', () {
      expect(
          refusalReasonOf(
              'ErrorRulesOverlap: external port 18080 is already forwarded.'),
          RefusalReason.rulesOverlap);
      expect(refusalReasonOf('ErrorDescriptionTooLong: at most 32 bytes.'),
          RefusalReason.descriptionTooLong);
      expect(
          refusalReasonOf("ErrorInvalidInternalServerIPAddress"
              ": '192.168.1.1' is not a LAN host address."),
          RefusalReason.invalidInternalServerIpAddress);
    });

    // Bench 2.0.4.26103108, 2026-11-09: every other name, verbatim.
    test('the measured messages (bench 2.0.4, 2026-11-09)', () {
      const measured = {
        'ErrorRulesOverlap: trigger ports 19000-19000 overlap another rule.':
            RefusalReason.rulesOverlap,
        'ErrorRulesOverlap: ports 18085:18095 already open to fd00::1775:1.':
            RefusalReason.rulesOverlap,
        'ErrorDescriptionTooLong: at most 64 bytes.':
            RefusalReason.descriptionTooLong,
        "ErrorDescriptionInUse: another firewall rule is named 'zz1775-v6a'.":
            RefusalReason.descriptionInUse,
        'ErrorInvalidPortRange: DestPort 18400 is above DestPortRangeMax 18390.':
            RefusalReason.invalidPortRange,
        'ErrorInvalidPort: 70000 is above 65535.': RefusalReason.invalidPort,
        'ErrorNoPortRanges: the rule has no DestPort.':
            RefusalReason.noPortRanges,
        "ErrorInvalidDestinationIPAddress: '192.168.1.1' is not a LAN host "
            'address.': RefusalReason.invalidDestinationIpAddress,
        "ErrorInvalidDestinationMACAddress: 'ff:ff:ff:ff:ff:ff'.":
            RefusalReason.invalidDestinationMacAddress,
        'ErrorMultipleDestinations: clear DestIP first.':
            RefusalReason.multipleDestinations,
        'ErrorMultipleDestinations: clear X_LINKSYS_DestMACAddress first.':
            RefusalReason.multipleDestinations,
        "ErrorInvalidSourceRestriction: '127.0.0.0/8'.":
            RefusalReason.invalidSourceRestriction,
        // A malformed MAC fails the leaf's schema pattern before FW's own
        // check, so it names no reason; the page's MACAddressRule stops it.
        "List patterns did not match 'zz:zz:zz:zz:zz:zz' value":
            RefusalReason.unknown,
      };
      measured.forEach((message, reason) {
        expect(refusalReasonOf(message), reason, reason: message);
      });
    });

    test(
        'a name is matched whole: ErrorInvalidPortRange is not ErrorInvalidPort',
        () {
      expect(refusalReasonOf('ErrorInvalidPortRange: 18400 is above 18390.'),
          RefusalReason.invalidPortRange);
      expect(refusalReasonOf('ErrorInvalidPort'), RefusalReason.invalidPort);
      expect(refusalReasonOf('ErrorInvalidPorts: x'), RefusalReason.unknown);
      expect(refusalReasonOf('ErrorRulesOverlap2: x'), RefusalReason.unknown);
    });

    test('no reason when the message does not start with a name it knows', () {
      // What every other leaf of a refused Set carries (bench 2026-10-12).
      expect(
          refusalReasonOf("SetParameterGroup: group set "
              "failed at 'Device.NAT.PortMapping.2.ExternalPort' (Invalid "
              'value)'),
          RefusalReason.unknown);
      // Measured too: a value outside the leaf's enumeration.
      expect(refusalReasonOf("List enumerations did not include 'ICMP' value"),
          RefusalReason.unknown);
      expect(refusalReasonOf('Rejected: ErrorRulesOverlap later in the text'),
          RefusalReason.unknown);
      // Static routes' names (FWDEV#213) are read by their own service.
      expect(
          refusalReasonOf(
              'ErrorInvalidIPAddress: 127.20.0.0 is a reserved address.'),
          RefusalReason.unknown);
      expect(refusalReasonOf(''), RefusalReason.unknown);
    });

    // The wrapper is measured (FW 2.0.2, 2026-10-05, a 7005 refusal); an
    // FWDEV#204 name inside it is not. It is the only shape a router message
    // takes in a thrown error, so this pins where the name is read there.
    group('inside the WASM client transport wrapper', () {
      const wrapper = 'Transport error: Protocol error: Decoding error: '
          'Received error response: ';

      test('the router message follows the wrapper', () {
        expect(
            refusalReasonOf(
                '${wrapper}ErrorMultipleDestinations: clear DestIP first. '
                '(code: 7012)'),
            RefusalReason.multipleDestinations);
      });

      test('a bare name followed only by the code suffix', () {
        expect(refusalReasonOf('${wrapper}ErrorTooManyRules (code: 7012)'),
            RefusalReason.tooManyRules);
      });

      test('the measured 7005 names no reason', () {
        expect(
            refusalReasonOf(
                '${wrapper}ProcessSet_AllowPartialFalse: Allow partial=false '
                'not supported across more than one USP Service (code: 7005)'),
            RefusalReason.unknown);
      });
    });
  });

  group('refusalErrorName', () {
    test('names each reason as the firmware does, so the name reads back',
        () {
      for (final reason in RefusalReason.values) {
        if (reason == RefusalReason.unknown) {
          expect(refusalErrorName(reason), isNull);
          continue;
        }
        final name = refusalErrorName(reason);
        expect(name, isNotNull, reason: reason.name);
        expect(refusalReasonOf('$name: detail.'), reason, reason: reason.name);
      }
    });
  });
}
