/// A byte count as the app prints it: binary units (1 KB = 1024 B) from B to
/// TB, one decimal below 10 of a unit and none from 10 up ("1.5 KB",
/// "512 MB"). Past 1024 TB it stays in TB.
///
/// The app's own format, with no codegen dependency (#2220). It used to wrap
/// the codegen's `Transforms.formatBytes`, which it matches; the connection
/// layer may still use that one.
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  return '${value.toStringAsFixed(value < 10 ? 1 : 0)} ${units[unitIndex]}';
}
