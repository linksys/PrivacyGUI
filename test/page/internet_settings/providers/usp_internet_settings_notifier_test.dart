import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/sse_manager.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/internet_settings/models/internet_settings_read_only_info.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_internet_settings_form.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_wan_connection_type.dart';
import 'package:privacy_gui/page/internet_settings/providers/usp_internet_settings_notifier.dart';
import 'package:privacy_gui/page/internet_settings/providers/wan_data_provider.dart';
import 'package:privacy_gui/page/internet_settings/services/usp_internet_settings_service.dart';

import '../../../mocks/provider_overrides/mock_wan_data.dart';

class MockUspClient extends Mock implements UspClient {}

class MockUspInternetSettingsService extends Mock
    implements UspInternetSettingsService {}

class MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

class MockSseManager extends Mock implements SseManager {}

class MockBridgeRequestThrottler extends Mock
    implements BridgeRequestThrottler {}

void main() {
  late MockUspClient mockUsp;
  late MockUspInternetSettingsService mockService;
  late MockUspAuthCoordinator mockAuthCoordinator;
  late MockSseManager mockSseManager;

  final testForm = UspInternetSettingsForm(
    connectionType: UspWanConnectionType.dhcp,
    mtu: 1500,
    ipv6Enabled: true,
  );
  final testFetchResult = InternetSettingsFetchResult(
    form: testForm,
    readOnlyInfo: const InternetSettingsReadOnlyInfo(),
  );

  setUpAll(() {
    registerFallbackValue(uspRowId('Device.Fallback.1.'));
    registerFallbackValue(const UspInternetSettingsForm(
        connectionType: UspWanConnectionType.dhcp));
  });

  setUp(() {
    mockUsp = MockUspClient();
    mockService = MockUspInternetSettingsService();
    mockAuthCoordinator = MockUspAuthCoordinator();
    mockSseManager = MockSseManager();
    when(() => mockUsp.isAuthenticated).thenReturn(true);
    when(() => mockSseManager.disconnect()).thenAnswer((_) async {});
  });

  ProviderContainer createContainer(
      {Duration? bridgeSettleDelay,
      Duration readBackInterval = Duration.zero,
      bool listen = true,
      List<Override> overrides = const []}) {
    final container = ProviderContainer(
      overrides: [
        ...overrides,
        if (bridgeSettleDelay != null)
          bridgeSettleDelayProvider.overrideWithValue(bridgeSettleDelay),
        wanSaveReadBackIntervalProvider.overrideWithValue(readBackInterval),
        uspClientProvider.overrideWithValue(mockUsp),
        uspInternetSettingsServiceProvider.overrideWithValue(mockService),
        mutationGateProvider.overrideWithValue(MutationGate()),
        uspAuthCoordinatorProvider.overrideWithValue(mockAuthCoordinator),
        sseManagerProvider.overrideWithValue(mockSseManager),
      ],
    );
    if (listen) container.listen(uspInternetSettingsProvider, (_, __) {});
    return container;
  }

  group('UspInternetSettingsNotifier', () {
    test('build returns initial loading state', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();

      final state = container.read(uspInternetSettingsProvider);
      expect(state.status.isLoading, isTrue);
      await Future.delayed(Duration.zero);
      container.dispose();
    });

    test('fetch success populates form and read-only info', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final state = container.read(uspInternetSettingsProvider);
      expect(state.settings.current.form.connectionType,
          UspWanConnectionType.dhcp);
      expect(state.settings.current.form.mtu, 1500);
      expect(state.settings.current.form.ipv6Enabled, isTrue);
      expect(state.status.isLoading, isFalse);
      container.dispose();
    });

    test('fetch error sets error status', () async {
      when(() => mockService.fetchSettings())
          .thenThrow(const NetworkError(detail: 'bridge unreachable'));
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final state = container.read(uspInternetSettingsProvider);
      expect(state.status.error, isA<NetworkError>());
      container.dispose();
    });

    test('enterEditMode and exitEditMode toggle isEditing', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);

      notifier.enterEditMode();
      expect(
          container.read(uspInternetSettingsProvider).status.isEditing, isTrue);

      notifier.exitEditMode();
      expect(container.read(uspInternetSettingsProvider).status.isEditing,
          isFalse);
      container.dispose();
    });

    test('exitEditMode reverts form to original', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.enterEditMode();
      notifier.updateField((f) => f.copyWith(mtu: 9000));
      expect(
          container.read(uspInternetSettingsProvider).settings.current.form.mtu,
          9000);

      notifier.exitEditMode();
      expect(
          container.read(uspInternetSettingsProvider).settings.current.form.mtu,
          1500);
      container.dispose();
    });

    test('updateField modifies form in current settings', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspInternetSettingsProvider.notifier)
          .updateField((f) => f.copyWith(dnsServer1: '1.1.1.1'));

      expect(
          container
              .read(uspInternetSettingsProvider)
              .settings
              .current
              .form
              .dnsServer1,
          '1.1.1.1');
      container.dispose();
    });

    test('updateConnectionType to bridge leaves MTU and mode untouched',
        () async {
      // Bridge ignores MTU entirely — the service sends neither MaxMTUSize nor
      // X_LINKSYS_MTUMode, and the view renders a fixed "Auto" row. Rewriting
      // the form here would make a bridge round-trip look like a mode change
      // and push a mode the user never chose.
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspInternetSettingsProvider.notifier)
          .updateConnectionType(UspWanConnectionType.bridge);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.connectionType, UspWanConnectionType.bridge);
      expect(form.mtu, 1500);
      expect(form.mtuAuto, isFalse);
      container.dispose();
    });

    test('updateConnectionType to PPPoE clamps over-limit MTU to 1492',
        () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      // Initial MTU is 1500 (DHCP), which exceeds PPPoE's 1492 max.
      container
          .read(uspInternetSettingsProvider.notifier)
          .updateConnectionType(UspWanConnectionType.pppoe);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.connectionType, UspWanConnectionType.pppoe);
      expect(form.mtu, 1492);
      container.dispose();
    });

    test('a bridge round-trip preserves the MTU the device reported', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.updateConnectionType(UspWanConnectionType.bridge);
      notifier.updateConnectionType(UspWanConnectionType.dhcp);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.connectionType, UspWanConnectionType.dhcp);
      expect(form.mtu, 1500);
      expect(form.mtuAuto, isFalse);
      container.dispose();
    });

    test('updateConnectionType clamps on the way out of bridge too', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.updateConnectionType(UspWanConnectionType.bridge);
      // 1500 survives bridge, then exceeds PPPoE's 1492 max on the way out.
      notifier.updateConnectionType(UspWanConnectionType.pppoe);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.mtu, 1492);
      container.dispose();
    });

    test('updateConnectionType does not clamp the MTU while in auto mode',
        () async {
      // In auto mode the number is device-reported, not user-owned — the app
      // has no business rewriting it, and the save path sends nothing anyway.
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.updateField((f) => f.copyWith(mtuAuto: true));
      notifier.updateConnectionType(UspWanConnectionType.pppoe);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.connectionType, UspWanConnectionType.pppoe);
      expect(form.mtu, 1500, reason: 'auto mode keeps the device-reported MTU');
      expect(form.mtuAuto, isTrue);
      container.dispose();
    });

    test('updateConnectionType keeps an in-range MTU unchanged', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      // 789 is valid for both DHCP and PPPoE (issue #1083 "last changed value").
      notifier.updateField((f) => f.copyWith(mtu: 789));
      notifier.updateConnectionType(UspWanConnectionType.pppoe);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.connectionType, UspWanConnectionType.pppoe);
      expect(form.mtu, 789);
      container.dispose();
    });

    test('isDirty after field update, clean after revert', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      expect(notifier.isDirty(), isFalse);

      notifier.updateField((f) => f.copyWith(mtu: 9000));
      expect(notifier.isDirty(), isTrue);

      notifier.revert(); // revert calls exitEditMode
      expect(notifier.isDirty(), isFalse);
      container.dispose();
    });

    test('revert exits edit mode', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.enterEditMode();
      expect(
          container.read(uspInternetSettingsProvider).status.isEditing, isTrue);

      notifier.revert();
      expect(container.read(uspInternetSettingsProvider).status.isEditing,
          isFalse);
      container.dispose();
    });

    test('performSave calls service.saveAll and exits edit mode', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      when(() => mockService.saveAll(any(), any())).thenAnswer((_) async {});

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.enterEditMode();
      notifier.updateField((f) => f.copyWith(mtu: 9000));
      await notifier.save();

      verify(() => mockService.saveAll(any(), any())).called(1);
      expect(container.read(uspInternetSettingsProvider).status.isEditing,
          isFalse);
      container.dispose();
    });

    test(
        'save entering bridge disconnects SSE and skips the post-save re-fetch',
        () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      when(() => mockService.saveAll(any(), any())).thenAnswer((_) async {});

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.enterEditMode();
      // Baseline is DHCP; switching to bridge is an entering-bridge transition.
      notifier.updateConnectionType(UspWanConnectionType.bridge);
      await notifier.save();

      // SSE is dropped so the recovery flow never fires on top of the dialog.
      verify(() => mockSseManager.disconnect()).called(1);
      // Only the initial build() fetch — save() must NOT re-fetch, because the
      // router is now unreachable on this origin (a re-fetch would time out and
      // surface a spurious error for a save that actually succeeded).
      verify(() => mockService.fetchSettings()).called(1);
      // Form still reflects the edited bridge value; state stays clean.
      final state = container.read(uspInternetSettingsProvider);
      expect(state.settings.current.form.connectionType,
          UspWanConnectionType.bridge);
      expect(state.status.isEditing, isFalse);
      expect(notifier.isDirty(), isFalse);
      container.dispose();
    });

    test('a save hands saveAll the PPP and VLAN rows the fetch read (#2168)',
        () {
      // The rows go from the fetch result to the status and from the status
      // to saveAll untouched. RowId equality is what verify() compares, so a
      // swapped or dropped row fails here.
      fakeAsync((async) {
        final ppp = uspRowId('Device.PPP.Interface.7.');
        final vlan = uspRowId('Device.Ethernet.VLANTermination.3.');
        when(() => mockService.fetchSettings())
            .thenAnswer((_) async => InternetSettingsFetchResult(
                  form: testForm,
                  readOnlyInfo: const InternetSettingsReadOnlyInfo(),
                  pppRowId: ppp,
                  vlanRowId: vlan,
                ));
        when(() => mockService.saveAll(any(), any(),
            pppRow: any(named: 'pppRow'),
            vlanRow: any(named: 'vlanRow'))).thenAnswer((_) async {});

        final container = createContainer();
        async.flushMicrotasks();
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        expect(
            container.read(uspInternetSettingsProvider).status.pppRowId, ppp);
        notifier.enterEditMode();
        notifier.updateConnectionType(UspWanConnectionType.bridge);
        notifier.save();
        async.elapse(const Duration(seconds: 20));

        verify(() =>
                mockService.saveAll(any(), any(), pppRow: ppp, vlanRow: vlan))
            .called(1);
        container.dispose();
      });
    });

    test('entering bridge disconnects SSE before the settle wait', () {
      // SSE left up during the wait would reach its 2-failure recovery
      // threshold (~3-5s) and raise the recovery dialog over the redirect.
      fakeAsync((async) {
        when(() => mockService.fetchSettings())
            .thenAnswer((_) async => testFetchResult);
        when(() => mockService.saveAll(any(), any(),
            pppRow: any(named: 'pppRow'),
            vlanRow: any(named: 'vlanRow'))).thenAnswer((_) async {});

        final container = createContainer();
        async.flushMicrotasks();
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        notifier.enterEditMode();
        notifier.updateConnectionType(UspWanConnectionType.bridge);

        var done = false;
        notifier.save().then<void>((_) => done = true);
        async.elapse(const Duration(seconds: 1));

        expect(done, isFalse, reason: 'still inside the settle wait');
        verify(() => mockSseManager.disconnect()).called(1);

        async.elapse(const Duration(seconds: 19));
        expect(done, isTrue);
        // Only the build() fetch: no post-save re-fetch against a gone origin.
        verify(() => mockService.fetchSettings()).called(1);
        container.dispose();
      });
    });

    test('entering bridge holds the save for the settle delay', () {
      fakeAsync((async) {
        when(() => mockService.fetchSettings())
            .thenAnswer((_) async => testFetchResult);
        when(() => mockService.saveAll(any(), any(),
            pppRow: any(named: 'pppRow'),
            vlanRow: any(named: 'vlanRow'))).thenAnswer((_) async {});

        final container =
            createContainer(bridgeSettleDelay: const Duration(seconds: 5));
        async.flushMicrotasks();
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        notifier.enterEditMode();
        notifier.updateConnectionType(UspWanConnectionType.bridge);

        var done = false;
        notifier.save().then<void>((_) => done = true);
        async.elapse(const Duration(milliseconds: 4900));
        expect(done, isFalse);
        async.elapse(const Duration(milliseconds: 200));
        expect(done, isTrue);
        container.dispose();
      });
    });

    test('the bridge settle delay is 20s by default', () {
      // #762 comment 5987286082: reachable at T+20-25s after the bridge SET.
      final container = ProviderContainer();
      expect(container.read(bridgeSettleDelayProvider),
          const Duration(seconds: 20));
      container.dispose();
    });

    test('save for a non-bridge change re-fetches and does not disconnect SSE',
        () async {
      var reads = 0;
      // The page load, then the router with the MTU written.
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => reads++ == 0
              ? testFetchResult
              : InternetSettingsFetchResult(
                  form: testForm.copyWith(mtu: 9000),
                  readOnlyInfo: const InternetSettingsReadOnlyInfo(),
                ));
      when(() => mockService.saveAll(any(), any())).thenAnswer((_) async {});

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.enterEditMode();
      // Stays DHCP — only an unrelated field changes.
      notifier.updateField((f) => f.copyWith(mtu: 9000));
      await notifier.save();

      verifyNever(() => mockSseManager.disconnect());
      // build() fetch + post-save re-fetch = 2 fetchSettings calls.
      verify(() => mockService.fetchSettings()).called(2);
      container.dispose();
    });

    test('performSave sets isSaving flag during save', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      when(() => mockService.saveAll(any(), any())).thenAnswer((_) async {});

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.updateField((f) => f.copyWith(mtu: 9000));

      // After save completes, isSaving should be false.
      await notifier.save();
      expect(
          container.read(uspInternetSettingsProvider).status.isSaving, isFalse);
      container.dispose();
    });

    test('renewDhcpLease calls service and tracks activeMutation', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      when(() => mockService.renewDhcpLease()).thenAnswer((_) async {});

      final container = createContainer();
      await Future.delayed(Duration.zero);

      await container
          .read(uspInternetSettingsProvider.notifier)
          .renewDhcpLease();

      verify(() => mockService.renewDhcpLease()).called(1);
      // After completion, activeMutation should be cleared.
      expect(container.read(uspInternetSettingsProvider).status.activeMutation,
          isNull);
      container.dispose();
    });

    test('renewDhcpv6Lease calls service and tracks activeMutation', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      when(() => mockService.renewDhcpv6Lease()).thenAnswer((_) async {});

      final container = createContainer();
      await Future.delayed(Duration.zero);

      await container
          .read(uspInternetSettingsProvider.notifier)
          .renewDhcpv6Lease();

      verify(() => mockService.renewDhcpv6Lease()).called(1);
      expect(container.read(uspInternetSettingsProvider).status.activeMutation,
          isNull);
      container.dispose();
    });

    test('performSave rethrows ServiceError and clears isSaving', () async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);
      when(() => mockService.saveAll(any(), any()))
          .thenThrow(const NetworkError(detail: 'save failed'));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.updateField((f) => f.copyWith(mtu: 9000));

      await expectLater(notifier.save(), throwsA(isA<ServiceError>()));

      expect(
          container.read(uspInternetSettingsProvider).status.isSaving, isFalse);
      container.dispose();
    });

    // The router applies a save one step at a time, so a failed save can leave
    // part of it applied (issue #1711). The read-back itself is
    // saveReadingBackAfterFailure's, tested in
    // test/framework/preservable_partial_write_test.dart; these pin what this
    // page adds to it.
    group('a failed save', () {
      // What a DHCP → PPTP save leaves on the router when the tunnel step is
      // refused after the WAN row and the PPP link have landed.
      final pptpOnRouter = InternetSettingsFetchResult(
        form: testForm.copyWith(
          connectionType: UspWanConnectionType.pptp,
          pppUsername: 'user',
        ),
        readOnlyInfo: const InternetSettingsReadOnlyInfo(),
      );
      const refusedAfterTheWanRow = SavePartlyAppliedError(
          InvalidInputError(field: 'Invalid server', code: 7012));

      void editToPptp(UspInternetSettingsNotifier notifier) {
        notifier.enterEditMode();
        notifier.updateField((f) => f.copyWith(
              connectionType: UspWanConnectionType.pptp,
              serverAddress: '203.0.113.10',
              pppUsername: 'user',
              pppPassword: 'pass',
            ));
      }

      test('that changed the router shows what it holds, out of edit mode',
          () async {
        final reads = [testFetchResult, pptpOnRouter];
        when(() => mockService.fetchSettings())
            .thenAnswer((_) async => reads.removeAt(0));
        when(() => mockService.saveAll(any(), any()))
            .thenThrow(refusedAfterTheWanRow);

        final container = createContainer();
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        editToPptp(notifier);

        await expectLater(
            notifier.save(), throwsA(same(refusedAfterTheWanRow)));

        final state = container.read(uspInternetSettingsProvider);
        expect(state.settings.current.form, pptpOnRouter.form);
        expect(state.settings.original.form, pptpOnRouter.form);
        expect(state.status.isEditing, isFalse);
        container.dispose();
      });

      test('that left the router as it was keeps the edits, still editing',
          () async {
        when(() => mockService.fetchSettings())
            .thenAnswer((_) async => testFetchResult);
        when(() => mockService.saveAll(any(), any()))
            .thenThrow(const NetworkError(detail: 'timed out'));

        final container = createContainer();
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        editToPptp(notifier);
        final edited = container.read(uspInternetSettingsProvider).edited;

        await expectLater(notifier.save(), throwsA(isA<NetworkError>()));

        final state = container.read(uspInternetSettingsProvider);
        expect(state.edited, edited);
        expect(state.settings.original.form, testForm);
        expect(state.status.isEditing, isTrue);
        container.dispose();
      });

      test('refreshes the dashboard\'s WAN data', () async {
        when(() => mockService.fetchSettings())
            .thenAnswer((_) async => testFetchResult);
        when(() => mockService.saveAll(any(), any()))
            .thenThrow(refusedAfterTheWanRow);
        var wanReads = 0;
        final container = createContainer(overrides: [
          wanDataProvider.overrideWith(() => _CountedWan(() => wanReads++)),
        ]);
        container.listen(wanDataProvider, (_, __) {});
        await container.read(wanDataProvider.future);
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        editToPptp(notifier);

        await expectLater(
            notifier.save(), throwsA(same(refusedAfterTheWanRow)));
        await container.read(wanDataProvider.future);

        expect(wanReads, 2,
            reason: 'read once on start, and again after the failed save');
        container.dispose();
      });

      // The read-back is part of the save: a second Save started while it
      // runs would be overwritten when it lands. The IPoE reset path saves
      // with no spinner over the page, so Save must stay disabled.
      test('is still saving while it reads the router back', () async {
        final readBack = Completer<InternetSettingsFetchResult>();
        var reads = 0;
        when(() => mockService.fetchSettings()).thenAnswer((_) =>
            ++reads == 1 ? Future.value(testFetchResult) : readBack.future);
        when(() => mockService.saveAll(any(), any()))
            .thenThrow(refusedAfterTheWanRow);

        final container = createContainer();
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        editToPptp(notifier);

        final saving = notifier.save();
        for (var i = 0; i < 20 && reads < 2; i++) {
          await Future.delayed(Duration.zero);
        }
        expect(reads, 2, reason: 'the read-back has started');
        expect(container.read(uspInternetSettingsProvider).status.isSaving,
            isTrue);

        readBack.complete(pptpOnRouter);
        await expectLater(saving, throwsA(same(refusedAfterTheWanRow)));
        expect(container.read(uspInternetSettingsProvider).status.isSaving,
            isFalse);
        container.dispose();
      });

      // A read-back that throws outside ServiceError (a bug of ours, not the
      // router's answer) must not leave the page stuck saving, with Save,
      // Cancel and Edit all disabled.
      test('is no longer saving when its read-back throws an unexpected error',
          () async {
        var reads = 0;
        when(() => mockService.fetchSettings()).thenAnswer((_) async {
          if (++reads == 1) return testFetchResult;
          throw StateError('a bug in the read');
        });
        when(() => mockService.saveAll(any(), any()))
            .thenThrow(refusedAfterTheWanRow);

        final container = createContainer();
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        editToPptp(notifier);

        await expectLater(notifier.save(), throwsA(anything));

        final status = container.read(uspInternetSettingsProvider).status;
        expect(status.isSaving, isFalse);
        expect(status.activeMutation, isNull);
        container.dispose();
      });

      // The user can leave the page while the read-back runs.
      test('that outlives the page still ends with its own error', () async {
        final readBack = Completer<InternetSettingsFetchResult>();
        var reads = 0;
        when(() => mockService.fetchSettings()).thenAnswer((_) =>
            ++reads == 1 ? Future.value(testFetchResult) : readBack.future);
        when(() => mockService.saveAll(any(), any()))
            .thenThrow(refusedAfterTheWanRow);

        final container = createContainer();
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        editToPptp(notifier);

        final saving = notifier.save();
        for (var i = 0; i < 20 && reads < 2; i++) {
          await Future.delayed(Duration.zero);
        }
        expect(reads, 2, reason: 'the read-back has started');
        container.dispose();
        readBack.complete(pptpOnRouter);

        await expectLater(saving, throwsA(same(refusedAfterTheWanRow)));
      });

      test('whose read-back fails keeps the edits, still editing', () async {
        var reads = 0;
        when(() => mockService.fetchSettings()).thenAnswer((_) async {
          if (++reads == 1) return testFetchResult;
          throw const NetworkError(detail: 'router unreachable');
        });
        when(() => mockService.saveAll(any(), any()))
            .thenThrow(refusedAfterTheWanRow);

        final container = createContainer();
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        editToPptp(notifier);
        final edited = container.read(uspInternetSettingsProvider).edited;

        await expectLater(
            notifier.save(), throwsA(same(refusedAfterTheWanRow)));

        final state = container.read(uspInternetSettingsProvider);
        expect(state.edited, edited);
        expect(state.settings.original.form, testForm);
        expect(state.status.isEditing, isTrue);
        expect(state.status.error, isNull,
            reason: 'a failed read-back is not a load error on the page');
        container.dispose();
      });
    });

    // A write that landed and whose read-backs all failed says so
    // (SavedButUnconfirmedError), and keeps the values written. A read can
    // fail during the WAN restart, so it is retried (#2009); one that waits
    // out its own timeout is not followed by another past the limit (the
    // read-back group below).
    test(
        'a save that landed and could not be read back keeps what was written '
        'and is unconfirmed', () async {
      var reads = 0;
      when(() => mockService.fetchSettings()).thenAnswer((_) async {
        if (++reads == 1) return testFetchResult;
        throw const NetworkError(detail: 'router unreachable');
      });
      when(() => mockService.saveAll(any(), any())).thenAnswer((_) async {});

      final container = createContainer();
      await Future.delayed(Duration.zero);
      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.enterEditMode();
      notifier.updateField((f) => f.copyWith(mtu: 9000));

      await expectLater(
          notifier.save(), throwsA(isA<SavedButUnconfirmedError>()));
      expect(reads, 1 + wanSaveReadBackAttempts,
          reason: 'the page load, then every read-back');
      final state = container.read(uspInternetSettingsProvider);
      expect(state.edited.mtu, 9000);
      expect(state.status.error, isNull, reason: 'no error page');
      container.dispose();
    });

    // #2009: the firmware answers a WAN Set before it applies it; the new MTU
    // is readable about 2 s later. The read-back after a save waits, and reads
    // again while what the save wrote does not show yet.
    group('the read-back after a save that landed', () {
      final manual1400 = InternetSettingsFetchResult(
        form: testForm.copyWith(mtu: 1400),
        readOnlyInfo: const InternetSettingsReadOnlyInfo(),
      );

      /// The page load, then the router's answers to the read-backs in order;
      /// the last one repeats.
      void routerReads(List<Object> answers) {
        var reads = 0;
        when(() => mockService.fetchSettings()).thenAnswer((_) async {
          if (reads++ == 0) return testFetchResult;
          final answer = answers[(reads - 2).clamp(0, answers.length - 1)];
          if (answer is ServiceError) throw answer;
          return answer as InternetSettingsFetchResult;
        });
      }

      Future<UspInternetSettingsNotifier> editMtu(
          ProviderContainer container) async {
        when(() => mockService.saveAll(any(), any())).thenAnswer((_) async {});
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        notifier.enterEditMode();
        notifier.updateField((f) => f.copyWith(mtu: 1400));
        return notifier;
      }

      test('reads again until the written MTU shows, and ends on it', () async {
        routerReads([testFetchResult, testFetchResult, manual1400]);
        final container = createContainer();
        addTearDown(container.dispose);
        final notifier = await editMtu(container);

        await notifier.save();

        expect(container.read(uspInternetSettingsProvider).original.mtu, 1400);
        // The page load, then three read-backs.
        verify(() => mockService.fetchSettings()).called(4);
      });

      test('each read asks the router, not the GET cache', () async {
        // The cache keeps an answer for 5 s and the reads are 2 s apart, and
        // the dashboard's WAN card re-reads the moment the save invalidates
        // it: without the drop, the read-back is that pre-apply answer.
        final throttler = MockBridgeRequestThrottler();
        when(() => mockUsp.throttler).thenReturn(throttler);
        routerReads([testFetchResult, manual1400]);
        final container = createContainer();
        addTearDown(container.dispose);
        final notifier = await editMtu(container);

        await notifier.save();

        verify(() => throttler.clearCache()).called(2);
      });

      test('a first read that shows it is the only one', () async {
        routerReads([manual1400]);
        final container = createContainer();
        addTearDown(container.dispose);
        final notifier = await editMtu(container);

        await notifier.save();

        expect(container.read(uspInternetSettingsProvider).original.mtu, 1400);
        verify(() => mockService.fetchSettings()).called(2);
      });

      test('a read that fails is retried', () async {
        routerReads([const NetworkError(detail: 'WAN restarting'), manual1400]);
        final container = createContainer();
        addTearDown(container.dispose);
        final notifier = await editMtu(container);

        await notifier.save();

        expect(container.read(uspInternetSettingsProvider).original.mtu, 1400);
      });

      test(
          'reads that never show it end on what the router holds, with no '
          'error', () async {
        routerReads([testFetchResult]);
        final container = createContainer();
        addTearDown(container.dispose);
        final notifier = await editMtu(container);

        await notifier.save();

        final state = container.read(uspInternetSettingsProvider);
        expect(state.original.mtu, 1500);
        expect(state.edited.mtu, 1500);
        expect(state.status.error, isNull);
        verify(() => mockService.fetchSettings())
            .called(1 + wanSaveReadBackAttempts);
      });

      test('a field the save did not write may move on its own', () async {
        // After a WAN restart the DHCP lease can change the address.
        routerReads([
          InternetSettingsFetchResult(
            form: testForm.copyWith(mtu: 1400, staticIpAddress: '10.0.0.3'),
            readOnlyInfo: const InternetSettingsReadOnlyInfo(),
          ),
        ]);
        final container = createContainer();
        addTearDown(container.dispose);
        final notifier = await editMtu(container);

        await notifier.save();

        verify(() => mockService.fetchSettings()).called(2);
      });

      test('a save to Auto waits for Auto', () async {
        final auto = InternetSettingsFetchResult(
          form: testForm.copyWith(mtuAuto: true),
          readOnlyInfo: const InternetSettingsReadOnlyInfo(),
        );
        routerReads([testFetchResult, auto]);
        when(() => mockService.saveAll(any(), any())).thenAnswer((_) async {});
        final container = createContainer();
        addTearDown(container.dispose);
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspInternetSettingsProvider.notifier);
        notifier.enterEditMode();
        notifier.updateField((f) => f.copyWith(mtuAuto: true));

        await notifier.save();

        expect(container.read(uspInternetSettingsProvider).original.mtuAuto,
            isTrue);
        verify(() => mockService.fetchSettings()).called(3);
      });

      test('the first read waits for the firmware to apply the Set', () {
        fakeAsync((async) {
          routerReads([manual1400]);
          final container =
              createContainer(readBackInterval: const Duration(seconds: 2));
          async.flushMicrotasks();
          when(() => mockService.saveAll(any(), any()))
              .thenAnswer((_) async {});
          final notifier = container.read(uspInternetSettingsProvider.notifier);
          notifier.enterEditMode();
          notifier.updateField((f) => f.copyWith(mtu: 1400));

          var done = false;
          notifier.save().then<void>((_) => done = true);
          async.elapse(const Duration(milliseconds: 1900));
          verify(() => mockService.fetchSettings()).called(1);
          expect(done, isFalse);

          async.elapse(const Duration(milliseconds: 200));
          expect(done, isTrue);
          verify(() => mockService.fetchSettings()).called(1);
          container.dispose();
        });
      });

      test('while it waits the page stays on what was written, still saving',
          () {
        // The Auto-IPoE reset path saves with no spinner over the page, so a
        // read that does not show the write yet must not reach the page.
        fakeAsync((async) {
          routerReads([testFetchResult, manual1400]);
          final container =
              createContainer(readBackInterval: const Duration(seconds: 2));
          async.flushMicrotasks();
          when(() => mockService.saveAll(any(), any()))
              .thenAnswer((_) async {});
          final notifier = container.read(uspInternetSettingsProvider.notifier);
          notifier.enterEditMode();
          notifier.updateField((f) => f.copyWith(mtu: 1400));

          var done = false;
          notifier.save().then<void>((_) => done = true);
          async.elapse(const Duration(milliseconds: 2100));

          // The first read-back answered 1500.
          var state = container.read(uspInternetSettingsProvider);
          expect(done, isFalse);
          expect(state.original.mtu, 1400);
          expect(state.status.isSaving, isTrue,
              reason: 'Edit stays disabled until the read-back ends');

          async.elapse(const Duration(seconds: 2));
          state = container.read(uspInternetSettingsProvider);
          expect(done, isTrue);
          expect(state.original.mtu, 1400);
          expect(state.status.isSaving, isFalse);
          container.dispose();
        });
      });

      test('an old value then failed reads: unconfirmed, on what was written',
          () async {
        routerReads([
          testFetchResult,
          const NetworkError(detail: 'WAN restarting'),
        ]);
        final container = createContainer();
        addTearDown(container.dispose);
        final notifier = await editMtu(container);

        await expectLater(
            notifier.save(), throwsA(isA<SavedButUnconfirmedError>()));

        final state = container.read(uspInternetSettingsProvider);
        expect(state.original.mtu, 1400,
            reason: '"not confirmed" beside the old value would read as '
                'the save not applying');
        expect(state.status.isSaving, isFalse);
      });

      test('no read starts after the limit', () {
        fakeAsync((async) {
          // Each read-back waits 10 s and returns the old value: reads start
          // at 2 s and 14 s, and the next would start at 26 s.
          var reads = 0;
          when(() => mockService.fetchSettings()).thenAnswer((_) async {
            if (reads++ == 0) return testFetchResult;
            await Future<void>.delayed(const Duration(seconds: 10));
            return testFetchResult;
          });
          final container =
              createContainer(readBackInterval: const Duration(seconds: 2));
          async.flushMicrotasks();
          when(() => mockService.saveAll(any(), any()))
              .thenAnswer((_) async {});
          final notifier = container.read(uspInternetSettingsProvider.notifier);
          notifier.enterEditMode();
          notifier.updateField((f) => f.copyWith(mtu: 1400));

          var done = false;
          notifier.save().then<void>((_) => done = true);
          async.elapse(const Duration(seconds: 60));

          expect(done, isTrue);
          expect(reads, 3, reason: 'the page load, then two read-backs');
          container.dispose();
        });
      });

      test('a page left during the wait reads nothing more', () {
        fakeAsync((async) {
          routerReads([testFetchResult]);
          final container = createContainer(
              readBackInterval: const Duration(seconds: 2), listen: false);
          final sub = container.listen(uspInternetSettingsProvider, (_, __) {});
          async.flushMicrotasks();
          when(() => mockService.saveAll(any(), any()))
              .thenAnswer((_) async {});
          final notifier = container.read(uspInternetSettingsProvider.notifier);
          notifier.enterEditMode();
          notifier.updateField((f) => f.copyWith(mtu: 1400));

          notifier.save().ignore();
          async.elapse(const Duration(milliseconds: 2100));
          verify(() => mockService.fetchSettings()).called(2);

          // The user leaves: nothing listens, so the autoDispose page goes.
          sub.close();
          async.elapse(const Duration(seconds: 20));

          verifyNever(() => mockService.fetchSettings());
          container.dispose();
        });
      });
    });

    // Regression: issue #1119. The provider must NOT gate its fetch on the raw
    // usp.isAuthenticated flag — in Remote Assistance that flag stays false by
    // design (authToken bypass), yet the data layer serves fine. Auth is
    // enforced by the router, not here.
    test('fetch proceeds when usp.isAuthenticated is false (RA bypass)',
        () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => testFetchResult);

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final state = container.read(uspInternetSettingsProvider);
      expect(state.status.error, isNull);
      expect(state.status.isLoading, isFalse);
      expect(state.settings.current.form.connectionType,
          UspWanConnectionType.dhcp);
      verify(() => mockService.fetchSettings()).called(1);
      container.dispose();
    });

    test('fetch throws ServiceNotInitializedError when usp is null', () async {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(null),
          uspInternetSettingsServiceProvider.overrideWithValue(mockService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          uspAuthCoordinatorProvider.overrideWithValue(mockAuthCoordinator),
          sseManagerProvider.overrideWithValue(mockSseManager),
        ],
      );
      container.listen(uspInternetSettingsProvider, (_, __) {});
      await Future.delayed(Duration.zero);

      final state = container.read(uspInternetSettingsProvider);
      expect(state.status.error, isA<ServiceNotInitializedError>());
      container.dispose();
    });
  });

  // #1072: FW 2.0.4 ships the WAN VLAN row off with VLAN ID 1 and refuses 0.
  group('UspInternetSettingsNotifier - setVlanEnabled (#1072)', () {
    final pppoeForm = UspInternetSettingsForm(
      connectionType: UspWanConnectionType.pppoe,
      mtu: 1492,
      vlanEnabled: false,
      vlanId: 1,
    );

    Future<ProviderContainer> loadPppoeInEditMode() async {
      when(() => mockService.fetchSettings())
          .thenAnswer((_) async => InternetSettingsFetchResult(
                form: pppoeForm,
                readOnlyInfo: const InternetSettingsReadOnlyInfo(),
              ));
      final container = createContainer();
      await Future.delayed(Duration.zero);
      container.read(uspInternetSettingsProvider.notifier).enterEditMode();
      return container;
    }

    test('turning VLAN off drops an ID cleared while it was on', () async {
      final container = await loadPppoeInEditMode();
      final notifier = container.read(uspInternetSettingsProvider.notifier);

      notifier.setVlanEnabled(true);
      // What the VLAN ID field writes when the user empties it.
      notifier.updateField((f) => f.copyWith(vlanId: 0));
      notifier.setVlanEnabled(false);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.vlanEnabled, isFalse);
      expect(form.vlanId, 1,
          reason: 'with VLAN off the save would write this ID, and FW 2.0.4 '
              'refuses 0');
      expect(notifier.isDirty(), isFalse,
          reason: 'on, cleared, then off again leaves nothing to save');
      container.dispose();
    });

    test('turning VLAN off drops an ID typed while it was on', () async {
      final container = await loadPppoeInEditMode();
      final notifier = container.read(uspInternetSettingsProvider.notifier);

      notifier.setVlanEnabled(true);
      notifier.updateField((f) => f.copyWith(vlanId: 200));
      notifier.setVlanEnabled(false);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.vlanId, 1,
          reason: 'with VLAN off the save would write the abandoned 200');
      expect(notifier.isDirty(), isFalse);
      container.dispose();
    });

    test(
        'turning VLAN off drops a priority picked while it was on (issue #1754)',
        () async {
      final container = await loadPppoeInEditMode();
      final notifier = container.read(uspInternetSettingsProvider.notifier);

      notifier.setVlanEnabled(true);
      notifier.updateField((f) => f.copyWith(vlanId: 200, vlanPriority: 5));
      notifier.setVlanEnabled(false);

      final form =
          container.read(uspInternetSettingsProvider).settings.current.form;
      expect(form.vlanPriority, -1);
      expect(notifier.isDirty(), isFalse,
          reason: 'on, ID and priority set, then off again leaves nothing to '
              'save');
      container.dispose();
    });

    test('changing the WAN type keeps VLAN, its ID and priority (issue #1754)',
        () async {
      final container = await loadPppoeInEditMode();
      final notifier = container.read(uspInternetSettingsProvider.notifier);
      notifier.setVlanEnabled(true);
      notifier.updateField((f) => f.copyWith(vlanId: 200, vlanPriority: 5));

      for (final type in [
        UspWanConnectionType.dhcp,
        UspWanConnectionType.staticIp,
        UspWanConnectionType.pptp,
      ]) {
        notifier.updateConnectionType(type);
        final form =
            container.read(uspInternetSettingsProvider).settings.current.form;
        expect(
            (form.vlanEnabled, form.vlanId, form.vlanPriority), (true, 200, 5),
            reason: type.name);
      }
      container.dispose();
    });
  });
}

/// A WAN that counts its reads, so a test sees the page refresh it.
class _CountedWan extends FixedWan {
  final void Function() onRead;

  _CountedWan(this.onRead) : super(wanUpModel);

  @override
  Future<WanData> build() {
    onRead();
    return super.build();
  }
}
