/// The E2E hook of a node's row in the restart dialog (#2021): its ID in
/// lower case, with dashes for colons.
String nodeRestartRowIdentifier(String deviceId) =>
    'node-restart-row-${deviceId.toLowerCase().replaceAll(':', '-')}';
