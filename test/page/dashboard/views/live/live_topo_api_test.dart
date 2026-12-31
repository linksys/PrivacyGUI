import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';

/// Live's side of the map's API (#2145): the stack of highlights, when Live is
/// told, and what is left once Live has gone.
void main() {
  final phone = LiveTopoItem.device('aa:bb:cc:dd:ee:03');
  final laptop = LiveTopoItem.device('AA:BB:CC:DD:EE:04');
  const router = LiveTopoItem.router();

  late List<SchedulerPhase> told;
  late Set<LiveTopoItem> drawn;
  late List<LiveTopoItem> picked;
  late int unpicked;

  LiveTopoHost host() => LiveTopoHost(
        onHighlightChanged: () =>
            told.add(SchedulerBinding.instance.schedulerPhase),
        isDrawn: drawn.contains,
        onPick: picked.add,
        onUnpick: () => unpicked++,
        onFind: (_) => LiveTopoFound.none,
      );

  setUp(() {
    told = [];
    drawn = {router, phone, laptop};
    picked = [];
    unpicked = 0;
  });

  group('LiveTopoItem', () {
    test('a MAC or a device id is the same item in any case or padding', () {
      expect(LiveTopoItem.device(' aa:bb:cc:dd:ee:03 '), phone);
      expect(LiveTopoItem.node('ab12'), LiveTopoItem.node('AB12'));
      expect(LiveTopoItem.node('AB12'), isNot(LiveTopoItem.device('AB12')));
      expect(const LiveTopoItem.router(), router);
    });
  });

  group('the stack', () {
    testWidgets(
        'an active highlight shows over a standing one, whichever came '
        'first', (tester) async {
      final api = host();
      api.highlight({phone});
      api.highlight({laptop}, layer: LiveTopoLayer.standing);

      expect(api.shown?.items, {phone});
    });

    testWidgets(
        'the newest of a layer shows, and the one under it comes back '
        'as it goes', (tester) async {
      final api = host();
      final first = api.highlight({phone});
      final second = api.highlight({laptop});
      expect(api.shown?.items, {laptop});

      second.release();
      expect(api.shown?.items, {phone});
      first.release();
      expect(api.shown, isNull);
    });

    testWidgets('releasing one under the top leaves the top showing',
        (tester) async {
      final api = host();
      final under = api.highlight({phone});
      api.highlight({laptop});

      under.release();
      expect(api.shown?.items, {laptop});
    });

    testWidgets(
        'the top one shows as it is: naming nothing, it hides the one '
        'under it', (tester) async {
      final api = host();
      api.highlight({phone}, layer: LiveTopoLayer.standing);
      api.highlight(const {});

      expect(api.shown?.items, isEmpty);
    });

    testWidgets('an update keeps its place in the stack', (tester) async {
      final api = host();
      final under = api.highlight({phone});
      api.highlight({laptop});

      under.update({router}, lines: {router: 'Online'});
      expect(api.shown?.items, {laptop});
    });

    testWidgets('a highlight carries its lines', (tester) async {
      final api = host();
      api.highlight({phone}, lines: {phone: '5 GHz'});

      expect(api.shown?.lines, {phone: '5 GHz'});
    });

    testWidgets(
        'a release more than once, and an update after it, change '
        'nothing', (tester) async {
      final api = host();
      final under = api.highlight({phone});
      final top = api.highlight({laptop});
      top.release();
      top.release();
      top.update({router});

      expect(api.shown?.items, {phone});
      under.release();
      expect(api.shown, isNull);
    });
  });

  group('telling Live', () {
    testWidgets('after the frame, once for all the changes in it',
        (tester) async {
      final api = host();
      final a = api.highlight({phone});
      a.update({laptop});
      api.highlight({router});
      expect(told, isEmpty, reason: 'not while the caller runs');

      await tester.pump();
      expect(told, [SchedulerPhase.postFrameCallbacks]);
    });

    testWidgets('an update to the same items and lines asks for nothing',
        (tester) async {
      final api = host();
      final a = api.highlight({phone}, lines: {phone: 'x'});
      await tester.pump();
      told.clear();

      a.update({phone}, lines: {phone: 'x'});
      await tester.pump();
      expect(told, isEmpty);
    });

    testWidgets('a highlight taken while a tree is built is safe',
        (tester) async {
      final api = host();
      await tester.pumpWidget(Builder(builder: (context) {
        api.highlight({phone});
        return const SizedBox();
      }));

      expect(tester.takeException(), isNull);
      expect(told, [SchedulerPhase.postFrameCallbacks]);
    });
  });

  group('picking', () {
    testWidgets('an item the map draws is picked; one it does not is not',
        (tester) async {
      final api = host();

      expect(api.pick(phone), isTrue);
      expect(api.pick(LiveTopoItem.device('00:00:00:00:00:00')), isFalse);
      expect(picked, [phone]);

      api.unpick();
      expect(unpicked, 1);
    });

    testWidgets('a pick asked while a tree is built waits for the frame',
        (tester) async {
      final api = host();
      await tester.pumpWidget(Builder(builder: (context) {
        expect(api.pick(phone), isTrue);
        expect(picked, isEmpty, reason: 'not inside the build');
        return const SizedBox();
      }));

      expect(picked, [phone]);
    });

    testWidgets('the pick reported is what components hear', (tester) async {
      final api = host();
      final heard = <LiveTopoItem?>[];
      api.picked.addListener(() => heard.add(api.picked.value));

      api.showPicked(phone);
      api.showPicked(null);
      expect(heard, [phone, null]);
    });
  });

  group('once Live has gone', () {
    testWidgets('every highlight is let go, and new ones are inert',
        (tester) async {
      final api = host();
      final held = api.highlight({phone});
      api.showPicked(phone);

      api.dispose();
      expect(api.shown, isNull);
      expect(api.picked.value, isNull, reason: 'components hear it go');

      held.release();
      held.update({laptop});
      final late = api.highlight({laptop});
      late.release();
      await tester.pump();
      expect(told, isEmpty);
      expect(api.shown, isNull);
    });

    testWidgets('nothing is picked or found', (tester) async {
      final api = host()..dispose();

      expect(api.pick(phone), isFalse);
      api.unpick();
      expect(picked, isEmpty);
      expect(unpicked, 0);
      expect(api.find('phone'), same(LiveTopoFound.none));
    });
  });

  group('the map as drawn', () {
    testWidgets('components hear the items only when they change',
        (tester) async {
      final api = host();
      var heard = 0;
      api.items.addListener(() => heard++);
      const entry = LiveTopoEntry(
          item: router, name: 'Router', subtitle: '', key: 'master');

      api.showItems([entry]);
      api.showItems([entry]);
      expect(heard, 1);
      expect(api.items.value, [entry]);
    });
  });

  group('reaching it', () {
    testWidgets('inside Live the scope gives it; outside there is none',
        (tester) async {
      final api = host();
      late LiveTopoApi? inside;
      late LiveTopoApi? outside;
      await tester.pumpWidget(Column(children: [
        Builder(builder: (context) {
          outside = LiveTopoApi.maybeOf(context);
          return const SizedBox();
        }),
        LiveTopoScope(
          api: api,
          child: Builder(builder: (context) {
            inside = LiveTopoApi.maybeOf(context);
            return const SizedBox();
          }),
        ),
      ]));

      expect(inside, same(api));
      expect(outside, isNull);
    });
  });
}
