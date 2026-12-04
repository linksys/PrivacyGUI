@JS()
library usp_client;

import 'dart:js_interop';

import 'package:privacy_gui/core/usp/transport/usp_transport.dart';
import 'package:privacy_gui/core/utils/logger.dart';

/// Safely converts dartify() LinkedMap<Object?, Object?> to Map<String, dynamic>.
Map<String, dynamic> _safeConvertToStringDynamicMap(dynamic input) {
  if (input == null) return <String, dynamic>{};

  if (input is Map) {
    final result = <String, dynamic>{};
    for (final entry in input.entries) {
      final key = entry.key?.toString() ?? '';
      final value = entry.value;

      if (value is Map) {
        result[key] = _safeConvertToStringDynamicMap(value);
      } else if (value is List) {
        result[key] = value
            .map((item) =>
                item is Map ? _safeConvertToStringDynamicMap(item) : item)
            .toList();
      } else {
        result[key] = value;
      }
    }
    return result;
  }

  return <String, dynamic>{};
}

/// Builds a JS options object with {allowPartial: bool}.
/// Returns null if allowPartial is false (default), so JS sees undefined.
JSAny? _buildOptions({bool allowPartial = false}) {
  if (!allowPartial) return null;
  return {'allowPartial': allowPartial}.jsify();
}

const _tag = '[USPClient][WASM]:';

// Bind to the UspClientBuilder class exported in usp_client.js
@JS('UspClientBuilder')
extension type UspClientBuilderJS._(JSObject _) implements JSObject {
  external factory UspClientBuilderJS(String baseUrl);

  external UspClientBuilderJS endpoint(String endpoint);
  external UspClientBuilderJS authToken(String token);
  external UspClientBuilderJS extraHeader(String name, String value);
  external UspClientJS build();
}

// Bind to the UspClient class exported in usp_client.js (unified API)
@JS('UspClient')
extension type UspClientJS._(JSObject _) implements JSObject {
  external factory UspClientJS(String baseUrl);

  // Unified get: accepts string or array of paths
  external JSPromise<JSAny?> get(JSAny paths);

  external bool isAuthenticated();

  @JS('getToken')
  external String? getToken();

  external JSPromise<JSAny?> login(String password);

  external JSPromise<JSAny?> logout();

  external JSPromise<JSAny?> refreshToken(String? token);

  // Unified set: accepts parameters object {path: value, ...} + optional options
  @JS('set')
  external JSPromise<JSAny?> set_(JSAny parameters, JSAny? options);

  // Unified add: accepts single {path, params} or array + optional options
  external JSPromise<JSAny?> add(JSAny items, JSAny? options);

  // Unified delete: accepts string or array + optional options
  @JS('delete')
  external JSPromise<JSAny?> delete_(JSAny paths, JSAny? options);

  // Ordered set: array of groups [[{path, value}, ...], ...] processed in sequence
  external JSPromise<JSAny?> setOrdered(JSAny groupsArray, bool allowPartial);

  // Operate: execute a USP command. A null commandKey lets the client mint
  // one (usp-client 0.17.0). Declared required-nullable rather than optional:
  // the wrapper below always passes it, and `check_boundary.py` reads the
  // parameter count exactly.
  external JSPromise<JSAny?> operate(
      String command, JSAny args, String? commandKey);

  // List all active OBUSPA subscriptions
  external JSPromise<JSAny?> listSubscriptions();

  external void free();
}

/// Dart wrapper around JS interop bindings — unified API matching JS WASM client.
class UspClientWeb implements UspTransport {
  late final UspClientJS _client;

  UspClientWeb(String baseUrl) {
    _client = UspClientJS(baseUrl);
  }

  /// Factory constructor that accepts a pre-built JS client.
  /// Used for Remote Assistance mode where the client is built via UspClientBuilder.
  UspClientWeb.fromJsClient(UspClientJS jsClient) {
    _client = jsClient;
  }

  @override
  bool get isAuthenticated {
    try {
      return _client.isAuthenticated();
    } catch (e) {
      logger.e('$_tag isAuthenticated() exception: $e');
      return false;
    }
  }

  @override
  String? get sessionToken {
    try {
      return _client.getToken();
    } catch (e) {
      logger.e('$_tag getToken() exception: $e');
      return null;
    }
  }

  @override
  Future<void> login(String password) async {
    try {
      await _client.login(password).toDart;
    } catch (e) {
      logger.e('$_tag login() exception: $e');
      rethrow;
    }
  }

  @override
  Future<void> logout() async {
    await _client.logout().toDart;
  }

  @override
  Future<void> refreshToken({String? token}) async {
    await _client.refreshToken(token).toDart;
  }

  // ---------------------------------------------------------------------------
  // GET — unified, always List<String>
  // ---------------------------------------------------------------------------

  @override
  Future<Map<String, dynamic>> get(List<String> paths) async {
    final jsPaths = paths.map((p) => p.toJS).toList().toJS;

    JSAny? resultJs;
    try {
      resultJs = await _client.get(jsPaths).toDart;
    } catch (e) {
      logger.e('$_tag GET exception: $e');
      rethrow;
    }

    if (resultJs == null || resultJs.isUndefinedOrNull) {
      throw StateError(
          'WASM client returned null/undefined - structured response required');
    }

    // The whole envelope, as SET returns it: a failure is in `success` /
    // `error`, which the old body dropped (#1212).
    return _safeConvertToStringDynamicMap(resultJs.dartify());
  }

  // ---------------------------------------------------------------------------
  // SET — unified, always Map<String, String>
  // ---------------------------------------------------------------------------

  @override
  Future<Map<String, dynamic>> set(Map<String, String> parameters,
      {bool allowPartial = false}) async {
    final result = await _client
        .set_(parameters.jsify()!, _buildOptions(allowPartial: allowPartial))
        .toDart;

    if (result == null || result.isUndefinedOrNull) {
      throw StateError(
          'WASM client returned null/undefined - structured response required');
    }

    return _safeConvertToStringDynamicMap(result.dartify());
  }

  // ---------------------------------------------------------------------------
  // SET ORDERED — groups of [{path, value}, ...] processed in sequence
  // ---------------------------------------------------------------------------

  @override
  Future<Map<String, dynamic>> setOrdered(
      List<List<Map<String, String>>> parameterGroups,
      {bool allowPartial = false}) async {
    final jsGroups = parameterGroups
        .map((group) => group
            .map((p) => {'path': p['path'], 'value': p['value']}.jsify()!)
            .toList()
            .toJS)
        .toList()
        .toJS;

    final result = await _client.setOrdered(jsGroups, allowPartial).toDart;

    if (result == null || result.isUndefinedOrNull) {
      throw StateError(
          'WASM client returned null/undefined - structured response required');
    }

    return _safeConvertToStringDynamicMap(result.dartify());
  }

  // ---------------------------------------------------------------------------
  // ADD — unified, always List<Map>
  // ---------------------------------------------------------------------------

  @override
  Future<Map<String, dynamic>> add(List<Map<String, dynamic>> items,
      {bool allowPartial = false}) async {
    // Stringify all param values — Rust WASM expects JS strings, not
    // Number/Boolean.  Dart's jsify() preserves int→Number / bool→Boolean,
    // which Rust's JsValue::as_string() returns None for, falling back to
    // Debug format "JsValue(90)" and corrupting the data on the router.
    final stringified = items.map((item) {
      final params = item['params'];
      if (params is Map) {
        return {
          ...item,
          'params': params.map((k, v) => MapEntry(k, v?.toString() ?? '')),
        };
      }
      return item;
    }).toList();

    // Single item → pass as object; multiple → pass as array
    final JSAny jsItems;
    if (stringified.length == 1) {
      jsItems = stringified.first.jsify()!;
    } else {
      jsItems = stringified.jsify()!;
    }

    final result = await _client
        .add(jsItems, _buildOptions(allowPartial: allowPartial))
        .toDart;

    if (result == null || result.isUndefinedOrNull) {
      throw StateError(
          'WASM client returned null/undefined - structured response required');
    }

    return _safeConvertToStringDynamicMap(result.dartify());
  }

  // ---------------------------------------------------------------------------
  // DELETE — unified, always List<String>
  // ---------------------------------------------------------------------------

  @override
  Future<Map<String, dynamic>> delete(List<String> paths,
      {bool allowPartial = false}) async {
    try {
      // Single path → pass as string; multiple → pass as array
      final JSAny jsPaths;
      if (paths.length == 1) {
        jsPaths = paths.first.toJS;
      } else {
        jsPaths = paths.map((p) => p.toJS).toList().toJS;
      }

      final result = await _client
          .delete_(jsPaths, _buildOptions(allowPartial: allowPartial))
          .toDart;

      if (result == null || result.isUndefinedOrNull) {
        throw StateError(
            'WASM client returned null/undefined - structured response required');
      }

      return _safeConvertToStringDynamicMap(result.dartify());
    } catch (e) {
      logger.e('$_tag DELETE exception: $e');
      // The unified failure shape UspResultParser reads: the call failed as a
      // whole, one `kind: request` entry per path, as the client reports one.
      return {
        'success': false,
        'result': {
          'data': <String, dynamic>{},
          'errors': [
            for (final path in paths)
              {
                'kind': 'request',
                'path': path,
                'errorCode': -1,
                'errorMessage': e.toString(),
              },
          ],
        },
      };
    }
  }

  // ---------------------------------------------------------------------------
  // OPERATE
  // ---------------------------------------------------------------------------

  @override
  Future<Map<String, dynamic>> operate(String command,
      {Map<String, String> args = const {}, String? commandKey}) async {
    final result =
        await _client.operate(command, args.jsify()!, commandKey).toDart;

    if (result == null || result.isUndefinedOrNull) {
      return {
        'success': false,
        'result': {'data': <String, dynamic>{}}
      };
    }

    final map = result.dartify() as Map?;
    if (map == null) {
      return {
        'success': false,
        'result': {'data': <String, dynamic>{}}
      };
    }

    return Map<String, dynamic>.from(map);
  }

  // ---------------------------------------------------------------------------
  // SUBSCRIPTIONS
  // ---------------------------------------------------------------------------

  @override
  Future<List<Map<String, dynamic>>> listSubscriptions() async {
    final result = await _client.listSubscriptions().toDart;

    if (result == null || result.isUndefinedOrNull) return [];

    final list = result.dartify() as List?;
    if (list == null) return [];
    return list
        .whereType<Map>()
        .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
        .toList()
        .cast<Map<String, dynamic>>();
  }

  @override
  void dispose() {
    _client.free();
  }
}
