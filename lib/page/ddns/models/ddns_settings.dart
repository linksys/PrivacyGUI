import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/page/ddns/models/ddns_server_ui_model.dart';

/// The editable working copy of the DDNS page: the provider, the account and
/// the host name of the one client the page edits.
///
/// The router models several clients (`Client.{i}`) with several host names
/// each (`Client.{i}.Hostname.{i}`). This version edits the first client and
/// its first host name, the rows the firmware ships ([clientRow],
/// [hostnameRow]); the page only Sets them and never Adds one.
///
/// Plain [Equatable] rather than `DiagnosticLoggable`: that mixin derives
/// equality from the same map it prints, so it cannot both compare the real
/// [password] and print something else. [toString] leaves the account out of
/// what this object prints; the Set that carries it is masked by the logger.
class DdnsSettings extends Equatable {
  /// The providers the router offers, in instance order.
  final List<DdnsServerUIModel> providers;

  /// The client's `Enable`: as read, then as the page will write it — true
  /// with a provider, false for "Disabled".
  ///
  /// Kept apart from [providerRow] for the one case where they disagree: an
  /// enabled client on a provider the router no longer offers (or on none).
  /// The dropdown cannot show that provider, so it reads "Disabled", and
  /// choosing "Disabled" must still be a change — it writes `Enable` false.
  final bool clientEnabled;

  /// The chosen provider's row ([DdnsServerUIModel.rowId]), or null when none
  /// is chosen.
  ///
  /// Read as the provider `Client.Server` names when the client is enabled
  /// and that provider is offered.
  final RowId? providerRow;

  final String username;

  /// The password typed on the page.
  ///
  /// The router never reads its password back (the leaf is secure and a Get
  /// returns `""`), so this starts empty. Left empty, it is not sent, and the
  /// router keeps the password it holds.
  final String password;

  final String hostname;

  /// The user name the router holds for this client, as read; never edited.
  final String storedUsername;

  /// The provider row the router holds for this client (its `Client.Server`),
  /// or null for none, as read, whether or not the client is enabled; never
  /// edited.
  final RowId? storedServerRow;

  /// The client the page edits (`Client.{i}`); null only before the first
  /// read.
  final RowId? clientRow;

  /// Its host name row (`Client.{i}.Hostname.{i}`); null only before the
  /// first read.
  final RowId? hostnameRow;

  const DdnsSettings({
    required this.providers,
    required this.clientEnabled,
    required this.providerRow,
    required this.username,
    required this.password,
    required this.hostname,
    required this.storedUsername,
    required this.storedServerRow,
    required this.clientRow,
    required this.hostnameRow,
  });

  /// Before the first read: no providers and nothing to edit.
  const DdnsSettings.empty()
      : providers = const [],
        clientEnabled = false,
        providerRow = null,
        username = '',
        password = '',
        hostname = '',
        storedUsername = '',
        storedServerRow = null,
        clientRow = null,
        hostnameRow = null;

  /// Whether a provider is chosen, so a save writes the account; false is
  /// "Disabled", which writes `Enable` false alone.
  bool get isEnabled => clientEnabled && providerRow != null;

  /// The chosen provider, or null when none is chosen.
  DdnsServerUIModel? get selectedProvider =>
      providers.where((p) => p.rowId == providerRow).firstOrNull;

  /// Whether the router holds an account for this client, read as a stored
  /// user name. The stored password cannot be read, so a stored user name is
  /// what says one was saved with it.
  bool get hasStoredAccount => storedUsername.isNotEmpty;

  /// Whether an empty [password] may keep the router's: the account on the
  /// page is the one the router holds — the same provider and the same user
  /// name — so the stored password still belongs to it. A new provider or a
  /// new user name needs its own password typed; otherwise the router would
  /// send the old account's password for the new one.
  bool get canKeepStoredPassword =>
      hasStoredAccount &&
      providerRow != null &&
      providerRow == storedServerRow &&
      username == storedUsername;

  DdnsSettings copyWith({
    bool? clientEnabled,
    RowId? providerRow,
    bool clearProviderRow = false,
    String? username,
    String? password,
    String? hostname,
  }) {
    return DdnsSettings(
      providers: providers,
      clientEnabled: clientEnabled ?? this.clientEnabled,
      providerRow: clearProviderRow ? null : (providerRow ?? this.providerRow),
      username: username ?? this.username,
      password: password ?? this.password,
      hostname: hostname ?? this.hostname,
      storedUsername: storedUsername,
      storedServerRow: storedServerRow,
      clientRow: clientRow,
      hostnameRow: hostnameRow,
    );
  }

  @override
  List<Object?> get props => [
        providers,
        clientEnabled,
        providerRow,
        username,
        password,
        hostname,
        storedUsername,
        storedServerRow,
        clientRow,
        hostnameRow,
      ];

  /// The user name and password are left out: the first is personal, the
  /// second a secret. The rows are left out too: a row is the service's to
  /// read (#2168), and the chosen one is printed as its provider's name.
  @override
  String toString() => 'DdnsSettings('
      'clientEnabled: $clientEnabled, '
      'provider: ${selectedProvider?.name}, '
      'providers: ${providers.map((p) => p.name).toList()}, '
      'username: ${username.isEmpty ? 'empty' : 'set'}, '
      'password: ${password.isEmpty ? 'untouched' : 'typed'}, '
      'hostname: $hostname, '
      'storedUsername: ${storedUsername.isEmpty ? 'empty' : 'set'}, '
      'storedServer: ${storedServerRow == null ? 'none' : 'set'})';
}
