import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const List<String> weeklyId = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];

/// The key of the day [dayId], one of [weeklyId], in the day's identifier
/// (constitution 11.3): the id in lower case, such as `su`.
String dayIdentifierKey(String dayId) => dayId.toLowerCase();

class DayPickerView extends ConsumerStatefulWidget {
  const DayPickerView({
    Key? key,
    this.weeklyBool = const [
      false,
      false,
      false,
      false,
      false,
      false,
      false,
    ],
    this.onChanged,
    this.identifier,
  }) : super(key: key);

  final List<bool> weeklyBool;
  final Function(List<bool> changed)? onChanged;

  /// The picker's identifier, from its caller: each day is
  /// `{identifier}-{key}`, its key from [dayIdentifierKey] (constitution
  /// 11.3).
  final String? identifier;

  @override
  ConsumerState<DayPickerView> createState() => _DayPickerViewState();
}

class _DayPickerViewState extends ConsumerState<DayPickerView> {
  Map<String, bool> days = {};

  @override
  void initState() {
    super.initState();
    days = widget.weeklyBool
        .asMap()
        .map((key, value) => MapEntry(weeklyId[key], value));
  }

  void changeStatus(String key) {
    setState(() {
      days[key] = !days[key]!;
    });
    widget.onChanged?.call(List.from(days.values));
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      for (var item in days.keys)
        Expanded(
            // A raw GestureDetector, so the identifier is on a node of its own
            // (constitution 11.1.2).
            child: Semantics(
                container: true,
                identifier: widget.identifier == null
                    ? null
                    : '${widget.identifier}-${dayIdentifierKey(item)}',
                child: GestureDetector(
                  child: Container(
                      height: 46,
                      margin: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                          color: days[item]!
                              ? const Color.fromRGBO(151, 151, 151, 1.0)
                              : Colors.transparent,
                          border: Border.all(
                              color: const Color.fromRGBO(0, 0, 0, 0.2),
                              width: 1)),
                      child: Center(
                          child: Text(item,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w500)))),
                  onTap: () => changeStatus(item),
                )))
    ]);
  }
}
