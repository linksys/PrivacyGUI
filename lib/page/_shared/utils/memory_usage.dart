import 'package:privacy_gui/core/utils/usp_formatters.dart';

/// Memory in use, in percent: the router's [memUtilization] clamped to 0–100,
/// as the CPU reading is. Null when the router does not report it.
int? memoryPercentOf(int? memUtilization) => memUtilization?.clamp(0, 100);

/// Memory in use, in KB, for a router that is [percent] used of [totalKb].
///
/// [percent] is the router's
/// `Device.DeviceInfo.MemoryStatus.MemoryMonitor.MemUtilization`, which counts
/// buffers and cache as free. `MemoryStatus.Free` is the kernel's MemFree and
/// leaves that cache out, so `Total − Free` overstated use by the size of the
/// cache (79% for 63% in #1144). Firmware's rule for used memory is
/// MemUtilization × Total / 100. Null when the router does not report
/// MemUtilization, so the figure reads "--" like any other missing value.
///
/// The system info model and the system monitor's snapshots both use this,
/// so the gauge and the "used" line cannot disagree.
int? memoryUsedKbOf({required int totalKb, required int? percent}) =>
    percent == null ? null : (totalKb * percent / 100).round();

/// [kb] as a size ("260 MB"), or "--" when it is null.
String formatMemoryKb(int? kb) =>
    kb == null ? '--' : UspFormatters.formatBytes(kb * 1024);

/// [percent] as "63%", or "--" when it is null.
String formatMemoryPercent(int? percent) =>
    percent == null ? '--' : '$percent%';
