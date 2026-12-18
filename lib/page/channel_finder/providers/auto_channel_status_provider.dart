import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/channel_finder/models/auto_channel_status.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';

/// What the router's automatic channel selection last did on each band, for
/// the Channel Finder page and card (#2010).
///
/// Built from the Wi-Fi radios the session already holds ([wifiDataProvider],
/// which reads the four leaves of linksys/FWDEV#324 with the rest of
/// `Device.WiFi.Radio.{i}`), so it needs no read of its own and needs no scan.
/// Empty until the radios load, and when their read failed: the line is
/// extra information, and the page has its own error for a failed scan.
final autoChannelStatusProvider = Provider<List<AutoChannelStatus>>((ref) {
  final radios =
      ref.watch(wifiDataProvider).valueOrNull?.radioModels ?? const [];
  return AutoChannelStatus.ofRadios(radios);
});
