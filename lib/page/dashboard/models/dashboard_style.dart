/// How the dashboard is shown (#2145).
///
/// A style is laid over the cards the user already has, not a list of cards of
/// its own: switching styles never touches the grid's arrangement, which is
/// what a [UspDashboardPreset] would do.
enum DashboardStyle {
  /// The card grid the user arranges.
  grid,

  /// The network map, with the user's cards beside it or in a drawer.
  live,
}
