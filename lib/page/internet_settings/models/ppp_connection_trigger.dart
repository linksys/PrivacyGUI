/// How a PPP WAN connects: kept up (Keep Alive) or brought up when there is
/// traffic (On Demand), 1.0's two PPP connection modes.
///
/// The service reads it from the router's `PPP.Interface.{i}.ConnectionTrigger`
/// (`AlwaysOn`, `OnDemand`) and writes it back; nothing above the service sees
/// those values (#2189).
enum PppConnectionTrigger {
  /// `AlwaysOn`: Keep Alive.
  alwaysOn,

  /// `OnDemand`: Connect on demand.
  onDemand,

  /// Any other value the router reports (`Manual`, an empty one). The page
  /// offers neither mode as selected, and a save leaves it as it is unless
  /// the user picks one.
  other,
}
