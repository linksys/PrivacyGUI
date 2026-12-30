/// How a Quick Setup security choice lands on each band.
///
/// Quick Setup applies one security mode to a whole group of networks (main or
/// guest). 6 GHz (Wi-Fi 6E) takes only WPA3 or Enhanced Open, so a 6 GHz band
/// is saved with the nearest of those, as 1.x does (`simpleModeSecurityType`):
///   - an open choice (None / Enhanced Open) → `OWE`
///   - any other choice                      → `WPA3-Personal`
///
/// `OWE` is the TR-181 token firmware accepts for Enhanced Open. Every other
/// band is saved with the choice itself.
///
/// This is a pure utility with no Flutter or provider dependencies.
library;

/// The security mode a Quick Setup save writes on a [band] network for the
/// [selectedMode] the user chose.
String quickSetupModeOnBand({
  required String band,
  required String selectedMode,
}) {
  if (!band.contains('6')) return selectedMode;
  const openModes = {'None', 'OWE', ''};
  return openModes.contains(selectedMode) ? 'OWE' : 'WPA3-Personal';
}
