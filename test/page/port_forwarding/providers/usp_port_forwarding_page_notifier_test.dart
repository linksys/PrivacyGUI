import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/data/data_invalidation_provider.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';
import 'package:privacy_gui/page/port_forwarding/models/port_triggering_rule_ui_model.dart';
import 'package:privacy_gui/page/port_forwarding/providers/port_forwarding_data_provider.dart';
import 'package:privacy_gui/page/port_forwarding/providers/port_triggering_data_provider.dart';
import 'package:privacy_gui/page/port_forwarding/providers/usp_port_forwarding_page_notifier.dart';
import 'package:privacy_gui/page/port_forwarding/services/usp_port_forwarding_data_service.dart';
import 'package:privacy_gui/page/port_forwarding/services/usp_port_forwarding_service.dart';
import 'package:privacy_gui/page/port_forwarding/services/usp_port_triggering_data_service.dart';

class MockUspPortForwardingService extends Mock
    implements UspPortForwardingService {}

class MockUspPortForwardingDataService extends Mock
    implements UspPortForwardingDataService {}

class MockUspPortTriggeringDataService extends Mock
    implements UspPortTriggeringDataService {}

void main() {
  late MockUspPortForwardingService mockService;

  final pf1 = PortForwardingRuleUIModel(
    rowId: uspRowId('Device.NAT.PortMapping.1.'),
    description: 'HTTP',
    externalPort: 80,
    internalPort: 80,
    internalClient: '192.168.1.100',
    protocol: 'TCP',
    enabled: true,
  );
  final pf2 = PortForwardingRuleUIModel(
    rowId: uspRowId('Device.NAT.PortMapping.2.'),
    description: 'HTTPS',
    externalPort: 443,
    internalPort: 443,
    internalClient: '192.168.1.100',
    protocol: 'TCP',
    enabled: true,
  );
  final pt1 = PortTriggeringRuleUIModel(
    rowId: uspRowId('Device.NAT.PortTrigger.1.'),
    enabled: true,
    description: 'Game',
    triggerPort: 3000,
    triggerProtocol: 'TCP',
  );

  setUpAll(() {
    registerFallbackValue(<PortForwardingRuleUIModel>[]);
    registerFallbackValue(<PortTriggeringRuleUIModel>[]);
  });

  setUp(() {
    mockService = MockUspPortForwardingService();
  });

  ProviderContainer createContainer({Stream<InvalidationEvent>? sse}) {
    final container = ProviderContainer(
      overrides: [
        uspPortForwardingServiceProvider.overrideWithValue(mockService),
        mutationGateProvider.overrideWithValue(MutationGate()),
        if (sse != null) dataInvalidationProvider.overrideWith((_) => sse),
      ],
    );
    container.listen(uspPortForwardingPageProvider, (_, __) {});
    return container;
  }

  void stubFetch({
    List<PortForwardingRuleUIModel>? forwarding,
    List<PortTriggeringRuleUIModel>? triggering,
  }) {
    when(() => mockService.fetchForwardingRules())
        .thenAnswer((_) async => forwarding ?? [pf1]);
    when(() => mockService.fetchTriggeringRules())
        .thenAnswer((_) async => triggering ?? [pt1]);
  }

  group('UspPortForwardingPageNotifier', () {
    test('build returns initial loading state', () async {
      stubFetch();
      final container = createContainer();

      final state = container.read(uspPortForwardingPageProvider);
      expect(state.status.isLoading, isTrue);
      expect(state.settings.current.forwardingRules, isEmpty);
      expect(state.settings.current.triggeringRules, isEmpty);
      await Future.delayed(Duration.zero);
      container.dispose();
    });

    test('fetch success populates both rule types', () async {
      stubFetch(forwarding: [pf1, pf2], triggering: [pt1]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final state = container.read(uspPortForwardingPageProvider);
      expect(state.settings.current.forwardingRules, hasLength(2));
      expect(state.settings.current.triggeringRules, hasLength(1));
      expect(state.settings.current.forwardingRules[0].description, 'HTTP');
      expect(state.settings.current.triggeringRules[0].description, 'Game');
      container.dispose();
    });

    test('fetch error sets error status', () async {
      when(() => mockService.fetchForwardingRules())
          .thenThrow(const NetworkError(detail: 'timeout'));
      when(() => mockService.fetchTriggeringRules())
          .thenAnswer((_) async => [pt1]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final state = container.read(uspPortForwardingPageProvider);
      expect(state.status.error, isA<NetworkError>());
      container.dispose();
    });

    test('performSave calls both batch saves', () async {
      stubFetch();
      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 1, updated: 0, deleted: 0));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 0, updated: 0, deleted: 0));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addForwardingRule(pf2);
      await notifier.save();

      verify(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).called(1);
      verify(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).called(1);
      container.dispose();
    });

    // --- Port Forwarding Mutations ---

    test('addForwardingRule appends, preserves triggering', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspPortForwardingPageProvider.notifier)
          .addForwardingRule(pf2);

      final state = container.read(uspPortForwardingPageProvider);
      expect(state.settings.current.forwardingRules, hasLength(2));
      expect(state.settings.current.triggeringRules, hasLength(1));
      container.dispose();
    });

    test('editForwardingRule replaces by value match', () async {
      stubFetch(forwarding: [pf1, pf2]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final updated = pf1.copyWith(description: 'HTTP-Updated');
      container
          .read(uspPortForwardingPageProvider.notifier)
          .editForwardingRule(pf1, updated);

      final rules = container
          .read(uspPortForwardingPageProvider)
          .settings
          .current
          .forwardingRules;
      expect(rules[0].description, 'HTTP-Updated');
      expect(rules, hasLength(2));
      container.dispose();
    });

    test('toggleForwardingRule flips enabled flag', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspPortForwardingPageProvider.notifier)
          .toggleForwardingRule(pf1, false);

      final rules = container
          .read(uspPortForwardingPageProvider)
          .settings
          .current
          .forwardingRules;
      expect(rules[0].enabled, isFalse);
      container.dispose();
    });

    test('deleteForwardingRule removes from list', () async {
      stubFetch(forwarding: [pf1, pf2]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspPortForwardingPageProvider.notifier)
          .deleteForwardingRule(pf1);

      final rules = container
          .read(uspPortForwardingPageProvider)
          .settings
          .current
          .forwardingRules;
      expect(rules, hasLength(1));
      expect(rules[0].description, 'HTTPS');
      container.dispose();
    });

    // --- Port Triggering Mutations ---

    test('addTriggeringRule appends, preserves forwarding', () async {
      stubFetch(triggering: []);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspPortForwardingPageProvider.notifier)
          .addTriggeringRule(pt1);

      final state = container.read(uspPortForwardingPageProvider);
      expect(state.settings.current.triggeringRules, hasLength(1));
      expect(state.settings.current.forwardingRules, hasLength(1));
      container.dispose();
    });

    test('deleteTriggeringRule removes from list', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspPortForwardingPageProvider.notifier)
          .deleteTriggeringRule(pt1);

      final state = container.read(uspPortForwardingPageProvider);
      expect(state.settings.current.triggeringRules, isEmpty);
      expect(state.settings.current.forwardingRules, hasLength(1));
      container.dispose();
    });

    test('editTriggeringRule replaces by value match', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final updated = pt1.copyWith(description: 'Game-Updated');
      container
          .read(uspPortForwardingPageProvider.notifier)
          .editTriggeringRule(pt1, updated);

      final rules = container
          .read(uspPortForwardingPageProvider)
          .settings
          .current
          .triggeringRules;
      expect(rules[0].description, 'Game-Updated');
      expect(rules, hasLength(1));
      container.dispose();
    });

    test('toggleTriggeringRule flips enabled flag', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      container
          .read(uspPortForwardingPageProvider.notifier)
          .toggleTriggeringRule(pt1, false);

      final rules = container
          .read(uspPortForwardingPageProvider)
          .settings
          .current
          .triggeringRules;
      expect(rules[0].enabled, isFalse);
      container.dispose();
    });

    test('performSave rethrows ServiceError and clears isSaving', () async {
      stubFetch();
      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const NetworkError(detail: 'save failed'));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 0, updated: 0, deleted: 0));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addForwardingRule(pf2);

      await expectLater(notifier.save(), throwsA(isA<ServiceError>()));

      expect(container.read(uspPortForwardingPageProvider).status.isSaving,
          isFalse);
      container.dispose();
    });

    // A failed batch can still have written some of its rules. Without a
    // re-read, a rule the router already holds stays unsaved in the working
    // copy (no instancePath), so pressing Save again Adds it a second time.
    test('a partly failed save re-reads the router and still fails', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      const added = PortForwardingRuleUIModel(
        description: 'HTTPS',
        externalPort: 443,
        internalPort: 443,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
        enabled: true,
      );
      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const UspPartialFailureError(
        summary: 'forwarding batch: Delete rejected',
        successPaths: [],
        failures: [],
      ));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 0, updated: 0, deleted: 0));

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addForwardingRule(added);
      // What the router holds after the batch: the Add went through.
      stubFetch(forwarding: [pf1, pf2]);

      await expectLater(
          notifier.save(), throwsA(isA<UspPartialFailureError>()));

      final state = container.read(uspPortForwardingPageProvider);
      expect(state.settings.current.forwardingRules, [pf1, pf2],
          reason: 'the working copy is what the router holds now');
      expect(
          state.settings.current.forwardingRules
              .where((r) => r.rowId?.serviceValue == null),
          isEmpty,
          reason: 'nothing is left to be Added again');
      expect(state.status.isSaving, isFalse);
      container.dispose();
    });

    // Each batch is tallied on its own, so a triggering batch that wrote
    // nothing reports a complete failure even when the forwarding batch before
    // it wrote every rule. The page must treat that as a partial save.
    test('a later batch failing after an earlier one wrote re-reads the router',
        () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      const added = PortForwardingRuleUIModel(
        description: 'HTTPS',
        externalPort: 443,
        internalPort: 443,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
        enabled: true,
      );
      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 1, updated: 0, deleted: 0));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const UspCompleteFailureError(
        summary: 'triggering batch: Add rejected',
        failures: [],
      ));

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addForwardingRule(added);
      notifier.addTriggeringRule(const PortTriggeringRuleUIModel(
        enabled: true,
        description: 'Voice',
        triggerPort: 5060,
        triggerProtocol: 'UDP',
      ));
      // What the router holds after the forwarding batch: its Add went through.
      stubFetch(forwarding: [pf1, pf2]);

      // The triggering batch failed outright, but the save as a whole wrote
      // the forwarding rule, so it is reported as a partial failure.
      await expectLater(
          notifier.save(), throwsA(isA<UspPartialFailureError>()));

      expect(
          container
              .read(uspPortForwardingPageProvider)
              .settings
              .current
              .forwardingRules
              .where((r) => r.rowId?.serviceValue == null),
          isEmpty,
          reason: 'the forwarding rule the router took is not Added again');
      container.dispose();
    });

    test('a save that wrote nothing keeps the edits for a retry', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      const added = PortForwardingRuleUIModel(
        description: 'HTTPS',
        externalPort: 443,
        internalPort: 443,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
        enabled: true,
      );
      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const UspCompleteFailureError(
        summary: 'forwarding batch: Add rejected',
        failures: [],
      ));
      // Both batches run; this one has nothing to do.
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 0, updated: 0, deleted: 0));

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addForwardingRule(added);

      await expectLater(
          notifier.save(), throwsA(isA<UspCompleteFailureError>()));

      expect(
          container
              .read(uspPortForwardingPageProvider)
              .settings
              .current
              .forwardingRules,
          contains(added));
      container.dispose();
    });

    // The dashboard card and the dialogs' overlap and limit checks read L1.
    test('a save that wrote something refreshes the shared rule lists',
        () async {
      stubFetch();
      final pfData = MockUspPortForwardingDataService();
      final ptData = MockUspPortTriggeringDataService();
      when(() => pfData.fetch()).thenAnswer((_) async => [pf1]);
      when(() => ptData.fetch()).thenAnswer((_) async => [pt1]);
      final container = ProviderContainer(overrides: [
        uspPortForwardingServiceProvider.overrideWithValue(mockService),
        mutationGateProvider.overrideWithValue(MutationGate()),
        uspPortForwardingDataServiceProvider.overrideWithValue(pfData),
        uspPortTriggeringDataServiceProvider.overrideWithValue(ptData),
      ]);
      addTearDown(container.dispose);
      container.listen(uspPortForwardingPageProvider, (_, __) {});
      container.listen(portForwardingDataProvider, (_, __) {});
      container.listen(portTriggeringDataProvider, (_, __) {});
      await Future.delayed(Duration.zero);
      await container.read(portForwardingDataProvider.future);
      await container.read(portTriggeringDataProvider.future);
      clearInteractions(pfData);
      clearInteractions(ptData);

      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 1, updated: 0, deleted: 0));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const UspCompleteFailureError(
        summary: 'triggering batch: Add rejected',
        failures: [],
      ));

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addForwardingRule(const PortForwardingRuleUIModel(
        description: 'HTTPS',
        externalPort: 443,
        internalPort: 443,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
        enabled: true,
      ));
      await expectLater(notifier.save(), throwsA(isA<ServiceError>()));
      await container.read(portForwardingDataProvider.future);
      await container.read(portTriggeringDataProvider.future);

      verify(() => pfData.fetch()).called(1);
      verify(() => ptData.fetch()).called(1);
    });

    // usp-client 0.14.0 (linksys/usp_framework#114): a quick add from the
    // dashboard card whose refused row could not be deleted has written that
    // row. The card and the dialogs' overlap checks read L1, so it is
    // refreshed before the error reaches the card.
    test('a quick add that wrote part of itself refreshes the rule list',
        () async {
      stubFetch();
      final pfData = MockUspPortForwardingDataService();
      when(() => pfData.fetch()).thenAnswer((_) async => [pf1]);
      final container = ProviderContainer(overrides: [
        uspPortForwardingServiceProvider.overrideWithValue(mockService),
        mutationGateProvider.overrideWithValue(MutationGate()),
        uspPortForwardingDataServiceProvider.overrideWithValue(pfData),
      ]);
      addTearDown(container.dispose);
      container.listen(portForwardingDataProvider, (_, __) {});
      await container.read(portForwardingDataProvider.future);
      clearInteractions(pfData);
      when(() => mockService.immediateAddForwarding(
                externalPort: any(named: 'externalPort'),
                internalPort: any(named: 'internalPort'),
                internalClient: any(named: 'internalClient'),
                protocol: any(named: 'protocol'),
                description: any(named: 'description'),
                enabled: any(named: 'enabled'),
                externalPortEndRange: any(named: 'externalPortEndRange'),
              ))
          .thenThrow(const UspPartialFailureError(
              summary: 's', successPaths: [], failures: []));

      await expectLater(
        container
            .read(uspPortForwardingPageProvider.notifier)
            .immediateAddForwarding(
              externalPort: 18201,
              internalPort: 80,
              internalClient: '192.168.1.1',
              protocol: 'TCP',
            ),
        throwsA(isA<UspPartialFailureError>()),
      );
      await container.read(portForwardingDataProvider.future);

      verify(() => pfData.fetch()).called(1);
    });

    // A refused forwarding step used to stop the save there, so the triggering
    // edits in the same Save were never sent, then the re-read wiped them.
    test('a forwarding batch that partly failed still saves the triggering one',
        () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const UspPartialFailureError(
        summary: 'forwarding batch: Delete rejected',
        successPaths: [],
        failures: [],
      ));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 1, updated: 0, deleted: 0));

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addForwardingRule(const PortForwardingRuleUIModel(
        description: 'HTTPS',
        externalPort: 443,
        internalPort: 443,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
        enabled: true,
      ));
      notifier.addTriggeringRule(const PortTriggeringRuleUIModel(
        enabled: true,
        description: 'Voice',
        triggerPort: 5060,
        triggerProtocol: 'UDP',
      ));

      await expectLater(notifier.save(), throwsA(isA<UspPartialFailureError>()),
          reason: 'the save still reports the forwarding failure');
      verify(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).called(1);
    });

    // A triggering-only edit: the forwarding batch has nothing to do and
    // returns zeros. When the triggering batch then fails outright, nothing
    // was written, so a retry must still have the edit.
    test('a triggering-only save that wrote nothing keeps the edit', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      const voice = PortTriggeringRuleUIModel(
        enabled: true,
        description: 'Voice',
        triggerPort: 5060,
        triggerProtocol: 'UDP',
      );
      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 0, updated: 0, deleted: 0));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const UspCompleteFailureError(
        summary: 'triggering batch: Add rejected',
        failures: [],
      ));

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      notifier.addTriggeringRule(voice);

      await expectLater(
          notifier.save(), throwsA(isA<UspCompleteFailureError>()));

      expect(
          container
              .read(uspPortForwardingPageProvider)
              .settings
              .current
              .triggeringRules,
          contains(voice));
    });

    // What one save wrote must not leak into the next: a second save that
    // wrote nothing keeps its edits even after a first save that wrote.
    test('a second save is judged on what it wrote, not the first', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);
      final notifier = container.read(uspPortForwardingPageProvider.notifier);

      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 1, updated: 0, deleted: 0));
      when(() => mockService.saveTriggeringBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 0, updated: 0, deleted: 0));
      notifier.addForwardingRule(pf2);
      await notifier.save();

      const https = PortForwardingRuleUIModel(
        description: 'Alt HTTPS',
        externalPort: 8443,
        internalPort: 8443,
        internalClient: '192.168.1.100',
        protocol: 'TCP',
        enabled: true,
      );
      when(() => mockService.saveForwardingBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const UspCompleteFailureError(
        summary: 'forwarding batch: Add rejected',
        failures: [],
      ));
      notifier.addForwardingRule(https);

      await expectLater(
          notifier.save(), throwsA(isA<UspCompleteFailureError>()));

      expect(
          container
              .read(uspPortForwardingPageProvider)
              .settings
              .current
              .forwardingRules,
          contains(https));
    });

    test('isDirty after adding, clean after revert', () async {
      stubFetch();
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspPortForwardingPageProvider.notifier);
      expect(notifier.isDirty(), isFalse);

      notifier.addForwardingRule(pf2);
      expect(notifier.isDirty(), isTrue);

      notifier.revert();
      expect(notifier.isDirty(), isFalse);
      container.dispose();
    });
  });
}
