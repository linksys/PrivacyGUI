import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/mode/app_mode_profile.dart';
import 'package:privacy_gui/core/mode/remote_mode_profile.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/framework/mode/session_end.dart';
import 'package:privacy_gui/page/_shared/models/time_settings_ui_model.dart';
import 'package:privacy_gui/page/admin/models/admin_ui_models.dart';
import 'package:privacy_gui/page/admin/models/network_action_models.dart';
import 'package:privacy_gui/page/admin/providers/time_data_provider.dart';
import 'package:privacy_gui/page/admin/providers/usp_admin_notifier.dart';
import 'package:privacy_gui/page/admin/services/usp_admin_service.dart';
import 'package:privacy_gui/providers/auth/auth_provider.dart';

class MockUspClient extends Mock implements UspClient {}

class MockUspAdminService extends Mock implements UspAdminService {}

class MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

class MockAuthNotifier extends AsyncNotifier<AuthState>
    with Mock
    implements AuthNotifier {
  int logoutCallCount = 0;

  /// The [EndCause] of the most recent `logout()`, or `null` if none.
  ///
  /// Recorded rather than ignored because #1323 made the cause part of the
  /// contract: this notifier's own production caller is the relogin-failed arm of
  /// `updateAdminPassword`, which is an automatic exit and must not claim the user
  /// asked to leave — remotely that would fire `endSessionForCA` with a token the
  /// router has just invalidated.
  EndCause? lastLogoutCause;

  @override
  Future<AuthState> build() async => AuthState(loginType: LoginType.local);

  @override
  Future<void> logout({EndCause cause = EndCause.sessionLost}) async {
    logoutCallCount++;
    lastLogoutCause = cause;
  }
}

/// Test-only time data notifier returning canned data.
class _TestTimeDataNotifier extends TimeDataNotifier {
  final TimeData _data;
  _TestTimeDataNotifier(this._data);

  /// Counts rebuilds, which is what `ref.invalidate(timeDataProvider)` causes —
  /// the only observable this test can use to tell a refresh happened (#1609).
  int builds = 0;

  @override
  Future<TimeData> build() async {
    builds++;
    return _data;
  }
}

void main() {
  setUpAll(() => registerFallbackValue(uspRowId('Device.Fallback.1.')));

  late MockUspClient mockUsp;
  late MockUspAdminService mockAdminService;
  late MockUspAuthCoordinator mockAuthCoordinator;
  late MockAuthNotifier mockAuthNotifier;
  late _TestTimeDataNotifier testTimeNotifier;

  final testAdmin = AdminUserUIModel(
    rowId: uspRowId('Device.Users.User.1.'),
    username: 'admin',
    enable: true,
  );

  const testTimeSettings = TimeSettingsUIModel(
    enable: true,
    status: 'Synchronized',
    currentLocalTime: '2026-01-01T00:00:00',
    localTimeZone: 'US/Pacific',
    ntpServer1: 'pool.ntp.org',
    ntpServer2: '',
    isSynchronized: true,
  );

  final testTimeData = TimeData(model: testTimeSettings);

  setUp(() {
    mockUsp = MockUspClient();
    mockAdminService = MockUspAdminService();
    mockAuthCoordinator = MockUspAuthCoordinator();
    mockAuthNotifier = MockAuthNotifier();
    testTimeNotifier = _TestTimeDataNotifier(testTimeData);

    when(() => mockUsp.isAuthenticated).thenReturn(true);
    when(() => mockAuthCoordinator.reloginWithNewPassword(any()))
        .thenAnswer((_) async {});
  });

  ProviderContainer createContainer({List<Override> extra = const []}) {
    final container = ProviderContainer(
      overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        uspAdminServiceProvider.overrideWithValue(mockAdminService),
        mutationGateProvider.overrideWithValue(MutationGate()),
        timeDataProvider.overrideWith(() => testTimeNotifier),
        uspAuthCoordinatorProvider.overrideWithValue(mockAuthCoordinator),
        authProvider.overrideWith(() => mockAuthNotifier),
        ...extra,
      ],
    );
    return container;
  }

  group('UspAdminNotifier', () {
    test('build fetches admin user and time settings', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      final container = createContainer();

      final state = await container.read(uspAdminProvider.future);
      expect(state.adminUser.username, 'admin');
      expect(state.adminUser.rowId.serviceValue, 'Device.Users.User.1.');
      expect(state.timeSettings.localTimeZone, 'US/Pacific');
      container.dispose();
    });

    test('build error sets AsyncError', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenThrow(const NetworkError(detail: 'admin fetch failed'));
      final container = createContainer();

      try {
        await container.read(uspAdminProvider.future);
      } catch (_) {}

      final state = container.read(uspAdminProvider);
      expect(state.hasError, isTrue);
      expect(state.error, isA<NetworkError>());
      container.dispose();
    });

    test('setAdminPassword calls service with correct path', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.updatePassword(
            row: any(named: 'row'),
            newPassword: any(named: 'newPassword'),
          )).thenAnswer((_) async {});

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      await container
          .read(uspAdminProvider.notifier)
          .setAdminPassword('new123');

      verify(() => mockAdminService.updatePassword(
            row: uspRowId('Device.Users.User.1.'),
            newPassword: 'new123',
          )).called(1);
      container.dispose();
    });

    test('updateTimezone passes the zone ID and DST through', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.updateTimezone(
            zone: any(named: 'zone'),
            ntpServer1: any(named: 'ntpServer1'),
          )).thenAnswer((_) async {});

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      await container.read(uspAdminProvider.notifier).updateTimezone(
        zone: (id: 'JST-9-NO-DST', autoAdjustForDst: false),
      );

      verify(() => mockAdminService.updateTimezone(
            zone: (id: 'JST-9-NO-DST', autoAdjustForDst: false),
            ntpServer1: null,
          )).called(1);
      container.dispose();
    });

    // A call with no zone and no NTP server writes nothing. The caller would
    // then report "saved".
    test('updateTimezone refuses a call with nothing to write', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      expect(
        () => container.read(uspAdminProvider.notifier).updateTimezone(),
        throwsA(isA<ArgumentError>()),
      );
      verifyNever(() => mockAdminService.updateTimezone(
            zone: any(named: 'zone'),
            ntpServer1: any(named: 'ntpServer1'),
          ));
      container.dispose();
    });

    // #1609 review round 1. The zone and the NTP server go out as two
    // requests, so the first can land and the second fail — the zone really changed
    // while the user is told the edit failed. Re-reading is the only thing that
    // stops the card showing a zone that is no longer set, and it used to be
    // skipped because `ref.invalidate` sat after the `try` and the catch
    // rethrew.
    test('a failed timezone update still refreshes the card', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.updateTimezone(
            zone: any(named: 'zone'),
            ntpServer1: any(named: 'ntpServer1'),
          )).thenThrow(const NetworkError(detail: 'NTP write failed'));

      final container = createContainer();
      await container.read(uspAdminProvider.future);
      await container.read(timeDataProvider.future);
      final before = testTimeNotifier.builds;

      await expectLater(
        container.read(uspAdminProvider.notifier).updateTimezone(
          zone: (id: 'EST5', autoAdjustForDst: true),
          ntpServer1: 'time.cloudflare.com',
        ),
        throwsA(isA<ServiceError>()),
      );
      await container.read(timeDataProvider.future);

      expect(testTimeNotifier.builds, greaterThan(before),
          reason: 'the write may have half-landed, so the card must re-read');
      container.dispose();
    });

    test('reboot calls service reboot and returns how the router took it',
        () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.reboot())
          .thenAnswer((_) async => RouterRestartStart.network);

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      final start = await container.read(uspAdminProvider.notifier).reboot();

      expect(start, RouterRestartStart.network);
      verify(() => mockAdminService.reboot()).called(1);
      container.dispose();
    });

    test(
        'factoryReset calls service factoryReset and returns how the router '
        'took it', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.factoryReset())
          .thenAnswer((_) async => RouterRestartStart.alreadyRunning);

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      final start =
          await container.read(uspAdminProvider.notifier).factoryReset();

      expect(start, RouterRestartStart.alreadyRunning);
      verify(() => mockAdminService.factoryReset()).called(1);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // Error handling
    // -----------------------------------------------------------------------

    test('setAdminPassword rethrows ServiceError when updatePassword fails',
        () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.updatePassword(
            row: any(named: 'row'),
            newPassword: any(named: 'newPassword'),
          )).thenThrow(const NetworkError(detail: 'timeout'));

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      expect(
        () => container
            .read(uspAdminProvider.notifier)
            .setAdminPassword('new123'),
        throwsA(isA<NetworkError>()),
      );
      container.dispose();
    });

    test(
        'setAdminPassword triggers logout when relogin fails after password change',
        () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.updatePassword(
            row: any(named: 'row'),
            newPassword: any(named: 'newPassword'),
          )).thenAnswer((_) async {});
      when(() => mockAuthCoordinator.reloginWithNewPassword(any()))
          .thenThrow(const NetworkError(detail: 'connection lost'));

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      // Should not throw — password was changed successfully
      await container
          .read(uspAdminProvider.notifier)
          .setAdminPassword('new123');

      // Verify updatePassword was called (password changed)
      verify(() => mockAdminService.updatePassword(
            row: uspRowId('Device.Users.User.1.'),
            newPassword: 'new123',
          )).called(1);

      // Verify logout was triggered due to relogin failure
      expect(mockAuthNotifier.logoutCallCount, 1);
      // #1323: and that it did NOT claim the user asked to leave. The default is
      // what carries this, so the assertion is here to stop someone "fixing" the
      // site by passing userRequested — a password change *is* a user action, so
      // the wrong value reads as the obvious one. Remotely it would put a
      // `endSessionForCA` call on a token the router just invalidated.
      expect(mockAuthNotifier.lastLogoutCause, EndCause.sessionLost);

      container.dispose();
    });

    test('reboot rethrows ServiceError', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.reboot())
          .thenThrow(const ConnectivityError(detail: 'connection refused'));

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      expect(
        () => container.read(uspAdminProvider.notifier).reboot(),
        throwsA(isA<ConnectivityError>()),
      );
      container.dispose();
    });

    // #2007: the router can start resetting before it answers
    // Device.FactoryReset(). With the real service under the real lock, an
    // Operate that never answers is a reset under way once the answer window
    // ends, not the lock's 30 s TimeoutError ("The operation timed out").
    test(
        'a factory reset the router does not answer is under way within the '
        'answer window, and frees the lock', () {
      fakeAsync((async) {
        when(() => mockUsp.get(any(), fresh: any(named: 'fresh')))
            .thenAnswer((_) async => {});
        when(() => mockUsp.operate(any()))
            .thenAnswer((_) => Completer<Map<String, dynamic>>().future);
        final container = createContainer(extra: [
          uspAdminServiceProvider.overrideWithValue(UspAdminService(mockUsp)),
        ]);
        RouterRestartStart? start;
        Object? error;
        container
            .read(uspAdminProvider.notifier)
            .factoryReset()
            .then<void>((s) => start = s, onError: (Object e) => error = e);

        async.elapse(UspAdminService.factoryResetAnswerWindow);
        expect(error, isNull);
        expect(start, RouterRestartStart.router);

        var next = false;
        container.read(mutationGateProvider).withLock(() async => next = true);
        async.flushMicrotasks();
        expect(next, isTrue, reason: 'the lock is not held for the answer');
        container.dispose();
      });
    });

    test('factoryReset rethrows ServiceError', () async {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.factoryReset())
          .thenThrow(const SessionTokenExpiredError());

      final container = createContainer();
      await container.read(uspAdminProvider.future);

      expect(
        () => container.read(uspAdminProvider.notifier).factoryReset(),
        throwsA(isA<SessionTokenExpiredError>()),
      );
      container.dispose();
    });
  });

  // #1496 phase 6, acceptance 6. The half of the acceptance that is about
  // operations rather than about classes: `reboot` and `factoryReset` are the
  // pair the whole phase turns on, they sit four lines apart in the same class,
  // and in Remote Assistance exactly one of them may run.
  //
  // Asserted through the *notifier* and not through the view, because the view is
  // where phase 7 (#1497) will hide the affordance and this is the floor
  // underneath that: a refusal that holds even if the button is reachable — via a
  // deep link, a stale build, or a `SurfaceStrategy` arm somebody forgot. The
  // service mock is stubbed to succeed in both tests, so a green here can only
  // come from the operation never being attempted.
  group('the operation guard (#1496)', () {
    setUp(() {
      when(() => mockAdminService.fetchAdmin())
          .thenAnswer((_) async => testAdmin);
      when(() => mockAdminService.reboot())
          .thenAnswer((_) async => RouterRestartStart.network);
      when(() => mockAdminService.factoryReset())
          .thenAnswer((_) async => RouterRestartStart.network);
    });

    /// Remote Assistance, selected by overriding the composition root.
    ///
    /// Falsification criterion 3 of #1474: no new remote test may assign
    /// `BuildConfig.forceCommandType`. One override, no static to restore, and no
    /// `tearDown` to forget.
    ProviderContainer remoteContainer() => createContainer(extra: [
          appModeProfileProvider.overrideWithValue(const RemoteModeProfile()),
        ]);

    test('factory reset is refused, and the command is never sent', () async {
      final container = remoteContainer();
      await container.read(uspAdminProvider.future);

      await expectLater(
        container.read(uspAdminProvider.notifier).factoryReset(),
        throwsA(isA<UnauthorizedError>()),
      );

      verifyNever(() => mockAdminService.factoryReset());
      // The second expectation is the one that matters. A guard that threw
      // *after* the USP command would pass the first: the router would already be
      // resetting, the agent would see an error, and the box would come back with
      // the sticker password and nobody in the building. So the refusal has to be
      // upstream of the mutation lock, which is where the enforce call sits.
      container.dispose();
    });

    test('reboot is not refused', () async {
      final container = remoteContainer();
      await container.read(uspAdminProvider.future);

      await container.read(uspAdminProvider.notifier).reboot();

      verify(() => mockAdminService.reboot()).called(1);
      // An agent's most common request. If this ever goes red, the guard has
      // stopped classifying by consequence and started classifying by how
      // destructive an operation looks — see `DisruptionClass`.
      container.dispose();
    });
  });

  // #1777. The whole-network command replies at once and the controller goes
  // down last, so the flow waits on the network status before counting down.
  // Each test feeds the status reads one value per poll.
  group('awaitNetworkAction', () {
    const interval = UspAdminNotifier.networkActionPollInterval;

    /// Runs one wait under fake time, with [reads] answering the status reads
    /// in order (a [ServiceError] is thrown). Returns the outcome once it
    /// settled within [elapse], and how many reads went out.
    ({NetworkActionOutcome? outcome, int reads}) runWait(
      List<Object?> reads, {
      Duration elapse = const Duration(minutes: 4),
      Duration readTakes = Duration.zero,
      void Function(FakeAsync async, _FixedConnectionNotifier connection)?
          during,
    }) {
      late ({NetworkActionOutcome? outcome, int reads}) result;
      fakeAsync((async) {
        when(() => mockAdminService.fetchAdmin())
            .thenAnswer((_) async => testAdmin);
        var count = 0;
        when(() => mockAdminService.readNetworkActionStatus())
            .thenAnswer((_) async {
          final next = reads[count < reads.length ? count : reads.length - 1];
          count++;
          if (readTakes > Duration.zero) await Future<void>.delayed(readTakes);
          if (next is ServiceError) throw next;
          return next as NetworkActionStatus?;
        });
        final connection =
            _FixedConnectionNotifier(AppConnectionState.waitingForRecovery);
        final container = createContainer(extra: [
          appConnectionStateProvider.overrideWith(() => connection),
        ]);
        // The flow keeps the autoDispose notifier alive the same way.
        final keepAlive = container.listen(uspAdminProvider, (_, __) {});
        async.flushMicrotasks();

        NetworkActionOutcome? outcome;
        container
            .read(uspAdminProvider.notifier)
            .awaitNetworkAction()
            .then((o) => outcome = o);
        if (during != null) {
          during(async, connection);
        } else {
          async.elapse(elapse);
        }
        result = (outcome: outcome, reads: count);
        keepAlive.close();
        container.dispose();
      });
      return result;
    }

    test('returns controllerGoingDown at the first Completed', () {
      final r = runWait([
        NetworkActionStatus.running,
        NetworkActionStatus.running,
        NetworkActionStatus.completed,
      ]);
      expect(r.outcome, NetworkActionOutcome.controllerGoingDown);
      expect(r.reads, 3);
    });

    test('returns failed at Failed', () {
      final r =
          runWait([NetworkActionStatus.running, NetworkActionStatus.failed]);
      expect(r.outcome, NetworkActionOutcome.failed);
      expect(r.reads, 2);
    });

    test('returns unreachable at the first failed read, and reads no more', () {
      final r = runWait([
        NetworkActionStatus.running,
        const NetworkError(detail: 'timeout'),
        NetworkActionStatus.completed,
      ]);
      expect(r.outcome, NetworkActionOutcome.unreachable);
      expect(r.reads, 2,
          reason: 'a read after the controller restarted would go out on a '
              'credential a factory reset has wiped');
    });

    test('keeps waiting through "" before Running', () {
      final r = runWait([
        NetworkActionStatus.idle,
        NetworkActionStatus.idle,
        NetworkActionStatus.running,
        NetworkActionStatus.completed,
      ]);
      expect(r.outcome, NetworkActionOutcome.controllerGoingDown);
      expect(r.reads, 4);
    });

    // Neither settles anything: the definition gives `""` no meaning once an
    // action has started, and an absent leaf is also what a read the router
    // answered with a per-path error looks like. Taking either as the end
    // would report the router back while the controller is still to go.
    test('keeps waiting through "" after Running', () {
      final r = runWait([
        NetworkActionStatus.running,
        NetworkActionStatus.idle,
        NetworkActionStatus.completed,
      ]);
      expect(r.outcome, NetworkActionOutcome.controllerGoingDown);
      expect(r.reads, 3);
    });

    test('keeps waiting through a value the definition does not name', () {
      final r = runWait([
        NetworkActionStatus.running,
        NetworkActionStatus.unknown,
        NetworkActionStatus.completed,
      ]);
      expect(r.outcome, NetworkActionOutcome.controllerGoingDown);
      expect(r.reads, 3);
    });

    test('keeps waiting through an absent leaf', () {
      final r = runWait([
        NetworkActionStatus.running,
        null,
        NetworkActionStatus.completed,
      ]);
      expect(r.outcome, NetworkActionOutcome.controllerGoingDown);
      expect(r.reads, 3);
    });

    test('returns timedOut when nothing settles it by the limit', () {
      final r = runWait([NetworkActionStatus.running, null]);
      expect(r.outcome, NetworkActionOutcome.timedOut);
    });

    test('does not settle before the limit while it is running', () {
      final r = runWait(
        [NetworkActionStatus.running],
        elapse: UspAdminNotifier.networkActionLimit - interval,
      );
      expect(r.outcome, isNull);
    });

    // Remote Assistance reads through Guardian. Counting reads against the
    // limit would let slow reads stretch it past the recovery ceiling.
    test('slow reads do not stretch the limit', () {
      final r = runWait(
        [NetworkActionStatus.running],
        readTakes: const Duration(seconds: 2),
        elapse: UspAdminNotifier.networkActionLimit + interval * 3,
      );
      expect(r.outcome, NetworkActionOutcome.timedOut);
    });

    test('stops reading once the app is no longer waiting', () {
      final r = runWait(
        [NetworkActionStatus.running],
        during: (async, connection) {
          async.elapse(interval * 2);
          connection.set(AppConnectionState.loggedOut);
          async.elapse(interval * 5);
        },
      );
      expect(r.outcome, NetworkActionOutcome.abandoned);
      expect(r.reads, 2);
    });
  });
}

/// A connection state a test sets by hand, with none of the real notifier's
/// SSE or auth wiring.
class _FixedConnectionNotifier extends AppConnectionStateNotifier {
  _FixedConnectionNotifier(this._initial);

  final AppConnectionState _initial;

  @override
  AppConnectionState build() => _initial;

  void set(AppConnectionState next) => state = next;
}
