/// What kind of failure a refused write was, as the USP layer reads the fault
/// code it was refused under (#2190).
///
/// The localizer picks a refused write's message by it when the router named
/// no reason (`RefusalReason.unknown`); nothing above the USP layer reads the
/// fault code itself.
enum RefusalKind {
  /// A value the router would not take.
  invalidInput,

  /// A setting the router does not have.
  resourceNotFound,

  /// The router refused the command.
  commandRefused,

  /// Not allowed.
  unauthorized,

  /// The request never reached the router.
  network,

  /// Anything else.
  unexpected,
}
