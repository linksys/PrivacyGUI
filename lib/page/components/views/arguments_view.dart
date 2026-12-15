import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract class ArgumentsBaseConsumerStatefulView<T>
    extends ConsumerStatefulWidget {
  final Map<String, T> args;
  const ArgumentsBaseConsumerStatefulView({Key? key, this.args = const {}})
      : super(key: key);
}

abstract class ArgumentsConsumerStatefulView
    extends ArgumentsBaseConsumerStatefulView<dynamic> {
  const ArgumentsConsumerStatefulView({
    Key? key,
    super.args,
  }) : super(key: key);
}

abstract class ArgumentsBaseConsumerStatelessView<T> extends ConsumerWidget {
  final Map<String, T> args;
  const ArgumentsBaseConsumerStatelessView({Key? key, this.args = const {}})
      : super(key: key);
}

abstract class ArgumentsConsumerStatelessView
    extends ArgumentsBaseConsumerStatelessView<dynamic> {
  const ArgumentsConsumerStatelessView({
    Key? key,
    super.args,
  }) : super(key: key);
}
