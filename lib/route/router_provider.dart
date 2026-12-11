import 'package:privacy_gui/page/instant_verify/views/help/help_view.dart';
import 'package:privacy_gui/page/instant_verify/views/instant_test_view.dart';
import 'package:privacy_gui/page/instant_verify/views/my_network_tab_view.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/constants/build_config.dart';
import 'package:privacy_gui/constants/pref_key.dart';
import 'package:privacy_gui/core/jnap/models/device_info.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/advanced_settings/_advanced_settings.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/static_routing_rule_view.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/static_routing_view.dart';
import 'package:privacy_gui/page/dashboard/_dashboard.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ddns/_ddns.dart';
import 'package:privacy_gui/page/instant_device/_instant_device.dart';
import 'package:privacy_gui/page/instant_device/views/select_device_view.dart';
import 'package:privacy_gui/page/firmware_update/_firmware_update.dart';
import 'package:privacy_gui/page/health_check/_health_check.dart';
import 'package:privacy_gui/page/instant_privacy/views/instant_privacy_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_isp_auth_view.dart';

import 'package:privacy_gui/page/login/views/_views.dart';
import 'package:privacy_gui/page/login/views/local_reset_router_password_view.dart';
import 'package:privacy_gui/page/login/views/login_cloud_auth_view.dart';
import 'package:privacy_gui/page/instant_admin/_instant_admin.dart';
import 'package:privacy_gui/page/nodes/_nodes.dart';
import 'package:privacy_gui/page/nodes/views/add_nodes_view.dart';
import 'package:privacy_gui/page/instant_setup/data/pnp_provider.dart';
import 'package:privacy_gui/page/instant_setup/pnp_admin_view.dart';
import 'package:privacy_gui/page/instant_setup/pnp_setup_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_isp_save_settings_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_ipoe_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_pppoe_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_isp_type_selection_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_static_ip_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_modem_lights_off_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_unplug_modem_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_waiting_modem_view.dart';
import 'package:privacy_gui/page/instant_safety/views/instant_safety_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_no_internet_connection_view.dart';
import 'package:privacy_gui/page/instant_verify/views/instant_verify_view.dart';
import 'package:privacy_gui/page/instant_verify/prototypes/prototype_shell.dart';
import 'package:privacy_gui/page/support/faq_list_view.dart';
import 'package:privacy_gui/page/instant_topology/views/instant_topology_view.dart';
import 'package:privacy_gui/page/troubleshooting/_troubleshooting.dart';
import 'package:privacy_gui/page/vpn/views/vpn_settings_view.dart';
import 'package:privacy_gui/page/wifi_settings/_wifi_settings.dart';
import 'package:privacy_gui/providers/auth/_auth.dart';
import 'package:privacy_gui/providers/connectivity/_connectivity.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/route/router_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';
import 'package:privacy_gui/core/jnap/providers/ip_getter/get_local_ip.dart'
    if (dart.library.io) 'package:privacy_gui/core/jnap/providers/ip_getter/mobile_get_local_ip.dart'
    if (dart.library.html) 'package:privacy_gui/core/jnap/providers/ip_getter/web_get_local_ip.dart';

part 'route_home.dart';
part 'route_cloud_login.dart';
part 'route_local_login.dart';
part 'route_dashboard.dart';
part 'route_advanced_settings.dart';
part 'route_pnp.dart';
part 'route_add_nodes.dart';
part 'route_menu.dart';

// init path enum
enum LocalWhereToGo {
  pnp,
  login,
  ;
}

/// Where a login that may not write is sent instead of [location], or null to
/// let it through (#1637).
///
/// Covers the flows entered by goNamed or a typed URL that only exist to write:
/// every PnP route (both trees share the [RoutePath.pnp] prefix). PnP must not
/// be entered at all: it also logs the user out and flips the login to local,
/// which the JNAP gate cannot see.
String? writeFlowRedirect(String location) {
  if (location.startsWith(RoutePath.pnp)) {
    return RoutePath.dashboardHome;
  }
  return null;
}

final routerKey = GlobalKey<NavigatorState>();
final routerProvider = Provider<GoRouter>((ref) {
  final router = RouterNotifier(ref);
  return GoRouter(
    navigatorKey: routerKey,
    refreshListenable: router,
    observers: [ref.read(routerLoggerProvider)],
    initialLocation: '/',
    routes: [
      localLoginRoute,
      cloudLoginAuthRoute,
      homeRoute,
      LinksysRoute(
        name: RouteNamed.prepareDashboard,
        path: RoutePath.prepareDashboard,
        config: LinksysRouteConfig(
          column: ColumnGrid(column: 4, centered: true),
        ),
        builder: (context, state) => const PrepareDashboardView(),
      ),
      dashboardRoute,
      pnpRoute,
      pnpTroubleshootingRoute,
      addNodesRoute,
      // Instant-Test preview on mock data, used by tools/instant_test only.
      // Needs its own define: force=local alone is every firmware GUI.
      if (BuildConfig.enableInstantTestPrototype) instantPrototypeRoute(),
    ],
    redirect: (context, state) {
      if (!ref.read(accessPolicyProvider).canWrite) {
        final target = writeFlowRedirect(state.matchedLocation);
        if (target != null) {
          logger.i('[Route]: read-only: ${state.matchedLocation} -> $target');
          return target;
        }
      }
      if (state.matchedLocation == '/') {
        return router._autoConfigurationLogic(state);
      } else if (state.matchedLocation == RoutePath.localLoginPassword) {
        // Deliberately NOT re-running _autoConfigurationLogic here. It was
        // fired without await and its result discarded, but the damage was the
        // side effect, not the lost return value: when it elects PnP (which it
        // does whenever userAcknowledgedAutoConfiguration is false, i.e. all of
        // first-time setup) it calls authProvider.logout(), and _redirectLogic
        // watches authProvider — so the redirect re-ran and elected PnP again,
        // bouncing pnp -> localLoginPassword -> pnp in a self-driving loop.
        // Awaiting it would only serialise that loop, not break it.
        // The '/' branch above already owns the pnp-vs-login election; once we
        // have matched localLoginPassword the destination is settled.
        return router._redirectLogic(state);
      } else if (state.matchedLocation.startsWith(RoutePath.pnp)) {
        return router._goPnpPath(state);
      } else if (BuildConfig.enableInstantTestPrototype &&
          state.matchedLocation.startsWith(RoutePath.instantPrototype)) {
        // Local test builds only: the Instant-Test preview runs on mock data
        // and makes no router calls, so it needs no login.
        return state.uri.toString();
      }
      return router._redirectLogic(state);
    },
    debugLogDiagnostics: true,
  );
});

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;
  RouterNotifier(this._ref);

  Future<String?> _autoConfigurationLogic(GoRouterState state) async {
    await _ref.read(connectivityProvider.notifier).forceUpdate();
    final loginType = _ref.read(authProvider
        .select((value) => value.value?.loginType ?? LoginType.none));
    final pnp = _ref.read(pnpProvider.notifier);
    LocalWhereToGo whereToGo = LocalWhereToGo.login;
    final routerType =
        _ref.read(connectivityProvider).connectivityInfo.routerType;
    if (BuildConfig.forceCommandType == ForceCommand.local ||
        (routerType != RouterType.others && loginType != LoginType.remote)) {
      whereToGo = await pnp
          .fetchDeviceInfo(false)
          .then((_) async => await pnp.autoConfigurationCheck())
          .then((config) async {
        // Un supported PnP or Unable to get AutoConfigurationSettings case -
        if (config == null) {
          return LocalWhereToGo.login;
        }
        // If isAutoConfigurationSupported is not true, then go to Login
        if (config.isAutoConfigurationSupported != true) {
          // Retail factory reset case - Check admin password
          final isAdminPasswordSet = await pnp.isRouterPasswordSet();
          return isAdminPasswordSet == false
              ? LocalWhereToGo.pnp
              : LocalWhereToGo.login;
        }
        // AutoConfigurationSupported is true case -

        // Check isAutoConfigurationSupported and userAcknowledgedAutoConfiguration

        final userAcknowledgedAutoConfiguration =
            config.userAcknowledgedAutoConfiguration;
        if (userAcknowledgedAutoConfiguration == false) {
          // PnP case -
          // Go PnP -> AutoConfigurationSupported is true and userAcknowledgedAutoConfiguration is false
          // Login -> else
          return LocalWhereToGo.pnp;
        }
        // Factory Reset (UnConfigured) case -
        // Go PnP -> isAdminPasswordDefault is true and isAdminPasswordSetByUser is false
        // Login -> else
        //
        final isRouterPasswordSet = await pnp.isRouterPasswordSet();
        return isRouterPasswordSet == false
            ? LocalWhereToGo.pnp
            : LocalWhereToGo.login;
      }).onError((error, __) {
        logger.e('[Route]: [AutoConfigurationLogic]: Error - $error');
        return LocalWhereToGo.login;
      });
    } else {
      whereToGo = LocalWhereToGo.login;
    }
    logger.i('[Route]: [AutoConfigurationLogic]: whereToGo - $whereToGo');
    if (whereToGo == LocalWhereToGo.pnp) {
      // PnP case -
      await _ref.read(authProvider.notifier).logout();
      return _goPnp(state.uri.query);
    } else {
      // Login case -
      return _authCheck(state);
    }
  }

  Future<String?> _redirectLogic(GoRouterState state) async {
    final loginType =
        _ref.watch(authProvider.select((data) => data.value?.loginType));

    // if no network Id for remote login
    final managedNetworkId = _ref.read(selectedNetworkIdProvider);
    if (loginType == LoginType.remote && managedNetworkId == null) {
      FlutterNativeSplash.remove();
      logger.d('[Route]: Remote: there is no managed network ID');
      return _prepare(state);
    }

    // check query parameter in remote login
    // if session is not null and different with current session which stores in pref,
    // then logout
    final queryParameters = state.uri.queryParameters;
    final prefs = await SharedPreferences.getInstance();
    final currentSession = prefs.getString(pGRASessionId);
    if (loginType == LoginType.remote &&
        (currentSession == null ||
            (queryParameters['token'] != null &&
                queryParameters['session'] != null &&
                queryParameters['session'] != currentSession))) {
      FlutterNativeSplash.remove();
      logger
          .d('[Route]: session is not null and different with current session');
      await _ref.read(authProvider.notifier).logout();
      return _prepare(state);
    }

    // if have no login type and navigate into dashboard, then back to home
    if ((loginType == null || loginType == LoginType.none) &&
        state.matchedLocation.startsWith('/dashboard')) {
      logger.d('[Route]: No login type but intend to dashboard, lead to Home');
      return _home();
    }
    return state.matchedLocation == RoutePath.home
        ? _home()
        : await (_prepare(state).then((_) => null));
  }

  FutureOr<String?> _goPnp(String query) {
    FlutterNativeSplash.remove();
    final queryParams = query.isEmpty
        ? Uri.tryParse(getFullLocation(_ref))?.query ?? ''
        : query;
    final path = '${RoutePath.pnp}?$queryParams';
    logger.i('[Route]: Go to PnP, URI=$path');
    return path;
  }

  Future<String?> _authCheck(GoRouterState state) {
    return _ref.read(authProvider.notifier).init().then((authState) async {
      logger.i(
          '[Route]: Check credentials done: Login type = ${authState?.loginType}');

      // check query parameter in remote login
      // if session is not null and different with current session which stores in pref,
      // then logout
      final queryParameters = state.uri.queryParameters;
      final prefs = await SharedPreferences.getInstance();
      final currentSession = prefs.getString(pGRASessionId);
      if (authState?.loginType == LoginType.remote &&
          (currentSession == null ||
              (queryParameters['token'] != null &&
                  queryParameters['session'] != null &&
                  queryParameters['session'] != currentSession))) {
        FlutterNativeSplash.remove();
        logger.d(
            '[Route]: session is not null and different with current session');
        await _ref.read(authProvider.notifier).logout();
        return _home(state.uri.query);
      }
      FlutterNativeSplash.remove();
      return switch (authState?.loginType ?? LoginType.none) {
        LoginType.remote => await _prepare(state, RoutePath.dashboardHome)
            .then((path) => path ?? RoutePath.dashboardHome),
        LoginType.local => await _prepare(state, RoutePath.dashboardHome)
            .then((path) => path ?? RoutePath.dashboardHome),
        _ => _home(state.uri.query),
      };
    });
  }

  String _home([String? query]) {
    final path = BuildConfig.forceCommandType == ForceCommand.local
        ? RoutePath.localLoginPassword
        : RoutePath.cloudLoginAuth;
    // No query, or an empty one, must not put "?null" or a bare "?" in the
    // address bar.
    return query == null || query.isEmpty ? path : '$path?$query';
  }

  FutureOr<String?> _goPnpPath(GoRouterState state) {
    if (_ref.read(pnpProvider).deviceInfo == null) {
      return _goPnp(state.uri.query);
    } else {
      // bypass any pnp views
      return state.uri.toString();
    }
  }

  Future<String?> _prepare(GoRouterState state, [String? goToPath]) async {
    logger.d('[Prepare]: prepare data. Go to path: $goToPath');
    final loginType =
        _ref.read(authProvider.select((value) => value.value?.loginType));
    if (loginType == LoginType.remote) {
      final prefs = await SharedPreferences.getInstance();
      final naviPath = await _prepareRemote(
          prefs.getString(pCurrentSN), prefs.getString(pGRASessionId));
      if (naviPath != null) {
        logger.i('[Prepare]: naviPath - $naviPath');
        return naviPath;
      }
    }
    // The session's start is the same from here and from PnP (#1904).
    final nodeDeviceInfo =
        await _ref.read(dashboardManagerProvider.notifier).startSession();
    if (nodeDeviceInfo == null) {
      // TODO #LINKSYS Error handling for unable to get deviceinfo
      logger.i('[Prepare]: Error handling for unable to get deviceinfo');
      return _home('error=noDeviceInfo');
    }
    final naviPath = goToPath ?? state.uri.toString();
    logger.d('[Prepare]: Prepare go to $naviPath');
    return naviPath;
  }

  Future<String?> _prepareRemote(
      String? serialNumber, String? sessionId) async {
    logger.i('[Prepare]: remote - $serialNumber, $sessionId');
    if (serialNumber != null && sessionId != null) {
      if (isSerialNumberChanged(serialNumber)) {
        return null;
      }
      await _ref
          .read(dashboardManagerProvider.notifier)
          .saveSelectedNetwork(serialNumber, '');
    } else if (_ref.read(selectedNetworkIdProvider) == null) {
      // A Guardian login stores both. Without them, and with no network
      // picked, there is no router to open, and the account login's network
      // picker is gone (#1849). So log out, as [_authCheck] does.
      await _ref.read(authProvider.notifier).logout();
      return _home();
    }
    return null;
  }

  bool isSerialNumberChanged(String? serialNumber) =>
      serialNumber != null &&
      serialNumber == _getStateDeviceInfo()?.serialNumber;
  NodeDeviceInfo? _getStateDeviceInfo() =>
      _ref.read(dashboardManagerProvider).deviceInfo;
}
