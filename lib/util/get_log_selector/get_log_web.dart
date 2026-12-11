import 'package:flutter/widgets.dart';
import 'package:privacy_gui/core/utils/logger.dart';

Future<String> getLog(BuildContext context) async {
  return await outputFullWebLog(context);
}
