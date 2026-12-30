import 'package:privacy_gui/core/utils/wifi_channel.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';

/// The band a router's `OperatingFrequencyBand` names. Spelling is forgiven as
/// [normalizeWifiBand] forgives it (`2.4 ghz`, `5 GHz`, `6g`); any value outside
/// the contract is [WifiBand.unknown] (decided on #2189).
WifiBand wifiBandOf(String operatingFrequencyBand) =>
    switch (normalizeWifiBand(operatingFrequencyBand)) {
      '2.4GHz' => WifiBand.ghz2_4,
      '5GHz' => WifiBand.ghz5,
      '6GHz' => WifiBand.ghz6,
      _ => WifiBand.unknown,
    };
