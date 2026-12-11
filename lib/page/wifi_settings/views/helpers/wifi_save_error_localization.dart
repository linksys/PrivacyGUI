import 'package:flutter/widgets.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/constants/error_code.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/localization/localization_hook.dart';

/// The message for a failed Wi-Fi save.
///
/// A guest/main SSID clash (#2058) reads as LinksysWRT 1.0's message,
/// whether the page caught it before sending or the router refused it. It is
/// an [InvalidInputError] whose `field` is [errorGuestSSIDConflict]. Anything
/// else reads as [localizeServiceError] reads it.
String localizeWifiSaveError(BuildContext context, Object error) =>
    isGuestSsidClash(error)
        ? loc(context).errorGuestSSIDConflict
        : localizeServiceError(context, error);

/// Whether [error] is the guest/main SSID clash ([localizeWifiSaveError]).
bool isGuestSsidClash(Object? error) =>
    error is InvalidInputError && error.field == errorGuestSSIDConflict;
