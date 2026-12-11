import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion.dart';

void main() {
  group('addNodesMotionFor', () {
    test('a run that looks for any node scans', () {
      for (final phase in [
        AddNodesPhase.scanning,
        AddNodesPhase.starting,
        AddNodesPhase.searching,
      ]) {
        expect(addNodesMotionFor(AddNodesState(phase: phase)),
            AddNodesMotion.scanRings,
            reason: '$phase with nothing selected');
      }
    });

    test('a run for the picked nodes starts the scene at finding (#2012)', () {
      for (final phase in [AddNodesPhase.starting, AddNodesPhase.searching]) {
        expect(
            addNodesMotionFor(
                AddNodesState(phase: phase, selected: const {'AA'})),
            AddNodesMotion.finding,
            reason: '$phase');
      }
    });

    test('onboarding hands over and joining arrives, whatever started it', () {
      for (final selected in [
        const <String>{},
        const {'AA'}
      ]) {
        expect(
            addNodesMotionFor(AddNodesState(
                phase: AddNodesPhase.onboarding, selected: selected)),
            AddNodesMotion.handingOver);
        expect(
            addNodesMotionFor(AddNodesState(
                phase: AddNodesPhase.joining, selected: selected)),
            AddNodesMotion.arriving);
      }
    });

    test('checking keeps the spinner: nothing is looked for yet', () {
      expect(addNodesMotionFor(const AddNodesState()), AddNodesMotion.spinner);
    });

    test('a session winding down spins, and plays no scene (#2072)', () {
      expect(
          addNodesMotionFor(const AddNodesState(phase: AddNodesPhase.stopping)),
          AddNodesMotion.spinner);
      expect(
          addNodesMotionFor(const AddNodesState(
              phase: AddNodesPhase.stopping, selected: {'AA:BB:CC:00:00:01'})),
          AddNodesMotion.spinner,
          reason: 'even for a Start(MACAddresses) it stopped');
    });

    test('a screen to read or act on has no motion', () {
      const waiting = {
        AddNodesPhase.checking,
        AddNodesPhase.stopping,
        AddNodesPhase.starting,
        AddNodesPhase.scanning,
        AddNodesPhase.searching,
        AddNodesPhase.onboarding,
        AddNodesPhase.joining,
      };
      for (final phase in AddNodesPhase.values) {
        if (waiting.contains(phase)) continue;
        expect(addNodesMotionFor(AddNodesState(phase: phase)), isNull,
            reason: '$phase');
      }
    });
  });

  group('addNodesEndingFor', () {
    const results = {
      AddNodesPhase.joined: AddNodesMotion.added,
      AddNodesPhase.partial: AddNodesMotion.someAdded,
      AddNodesPhase.failed: AddNodesMotion.noneAdded,
    };

    test('each beat of the scene ends by its result', () {
      for (final beat in [
        AddNodesMotion.finding,
        AddNodesMotion.handingOver,
        AddNodesMotion.arriving,
      ]) {
        for (final MapEntry(key: phase, value: ending) in results.entries) {
          expect(addNodesEndingFor(shown: beat, next: phase), ending,
              reason: '$beat to $phase');
        }
      }
    });

    test('the rings and the spinner have no ending', () {
      for (final shown in [AddNodesMotion.scanRings, AddNodesMotion.spinner]) {
        for (final phase in AddNodesPhase.values) {
          expect(addNodesEndingFor(shown: shown, next: phase), isNull,
              reason: '$shown to $phase');
        }
      }
    });

    test('nor does a screen with no motion', () {
      expect(
          addNodesEndingFor(shown: null, next: AddNodesPhase.joined), isNull);
    });

    test('an ending on show is not restarted by another result', () {
      for (final ending in results.values) {
        expect(addNodesEndingFor(shown: ending, next: AddNodesPhase.failed),
            isNull);
      }
    });

    test('a phase that is not a result has none: a cancel leaves the page', () {
      for (final phase in AddNodesPhase.values) {
        if (results.containsKey(phase)) continue;
        expect(
            addNodesEndingFor(shown: AddNodesMotion.handingOver, next: phase),
            isNull,
            reason: '$phase');
      }
    });
  });

  test('isScene and isEnding split the motions as the scene plays them', () {
    expect(AddNodesMotion.values.where((m) => m.isScene), [
      AddNodesMotion.finding,
      AddNodesMotion.handingOver,
      AddNodesMotion.arriving,
      AddNodesMotion.added,
      AddNodesMotion.someAdded,
      AddNodesMotion.noneAdded,
    ]);
    expect(AddNodesMotion.values.where((m) => m.isEnding), [
      AddNodesMotion.added,
      AddNodesMotion.someAdded,
      AddNodesMotion.noneAdded,
    ]);
  });
}
