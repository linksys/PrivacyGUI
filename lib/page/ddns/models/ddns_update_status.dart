/// What a Dynamic DNS client's last update came to, read from the three
/// TR-181 values that carry it: `Client.Status`, `Client.LastError` and the
/// host name's `Status` (linksys/FWDEV#191 implementation doc §7.3 and §9.3).
///
/// 1.0 reported this as one enum (`GetDDNSStatus2`). TR-181 has no such enum,
/// so the firmware gives each 1.0 state a distinct combination of standard
/// values, and the service reads the combination back
/// (`UspDdnsStatusDataService.statusFromWire`); nothing above it sees those
/// values (#2189).
enum DdnsUpdateStatus {
  /// `Disabled`: the client sends nothing. The page shows no status.
  disabled,

  /// `Connecting` (or TR-181's `Authenticating`, which this firmware does not
  /// report): an update is on its way.
  connecting,

  /// `Updated`: the provider took the last update.
  success,

  /// `Error` + `AUTHENTICATION_ERROR`: the provider refused the user name or
  /// password.
  authenticationFailed,

  /// `Error_Misconfigured` + the host name's `Error`: the host name is badly
  /// formed, or the provider does not know it. The only combination with that
  /// pair, so a missing password never reads as this.
  invalidHostname,

  /// `Error_Misconfigured` with the host name in any other state: the
  /// provider, the account or the host name is missing.
  settingsIncomplete,

  /// `Error` + `CONNECTION_ERROR`: the provider did not answer, or the router
  /// has no WAN address, or only a private one.
  connectionFailed,

  /// `Error` with any other `LastError`: the provider refused the update.
  failed,

  /// A `Client.Status` outside the firmware's contract. Shown as unknown
  /// rather than guessed.
  unknown,
}
