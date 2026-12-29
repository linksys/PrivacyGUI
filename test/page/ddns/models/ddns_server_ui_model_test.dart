import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/ddns/models/ddns_server_ui_model.dart';

void main() {
  group('DdnsServerUIModel - identifierKey', () {
    test('is a slug of the name', () {
      expect(
        DdnsServerUIModel(
                rowId: uspRowId('Device.DynamicDNS.Server.2'), name: 'No-IP')
            .identifierKey,
        'no-ip',
      );
      expect(
        DdnsServerUIModel(
                rowId: uspRowId('Device.DynamicDNS.Server.1'), name: 'DynDNS')
            .identifierKey,
        'dyndns',
      );
    });

    test('falls back to the instance number when the name has no slug', () {
      expect(
        DdnsServerUIModel(
                rowId: uspRowId('Device.DynamicDNS.Server.3'), name: '')
            .identifierKey,
        '3',
      );
    });
  });

  group('DdnsServerUIModel - equality', () {
    test('compares by path and name', () {
      expect(
        DdnsServerUIModel(
            rowId: uspRowId('Device.DynamicDNS.Server.1'), name: 'A'),
        DdnsServerUIModel(
            rowId: uspRowId('Device.DynamicDNS.Server.1'), name: 'A'),
      );
      expect(
        DdnsServerUIModel(
            rowId: uspRowId('Device.DynamicDNS.Server.1'), name: 'A'),
        isNot(DdnsServerUIModel(
            rowId: uspRowId('Device.DynamicDNS.Server.2'), name: 'A')),
      );
    });
  });
}
