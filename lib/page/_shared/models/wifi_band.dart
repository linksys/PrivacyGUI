/// A Wi-Fi band as the app names it.
///
/// The services read the band the router reports into it (`wifiBandOf`); the
/// pages decide with it — which badge, which bit-rate scale, which order, which
/// channels are DFS — and never read the router's band text (#2189). The
/// enum's order is the order bands are listed in: 2.4, 5, 6, then unknown.
enum WifiBand {
  ghz2_4,
  ghz5,
  ghz6,

  /// A band the router reports outside the contract (`2.4GHz` / `5GHz` /
  /// `6GHz`), or none. Pages show what the router reported instead.
  unknown;

  /// How the app names the band: "2.4 GHz", "5 GHz", "6 GHz"; null when it is
  /// [unknown].
  String? get label => switch (this) {
        WifiBand.ghz2_4 => '2.4 GHz',
        WifiBand.ghz5 => '5 GHz',
        WifiBand.ghz6 => '6 GHz',
        WifiBand.unknown => null,
      };
}
