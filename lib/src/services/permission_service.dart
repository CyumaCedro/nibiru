import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  Future<bool> ensureTransportPermissions() async {
    if (!Platform.isAndroid) {
      return true;
    }

    final statuses = await <Permission>[
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.bluetoothAdvertise,
      Permission.locationWhenInUse,
      Permission.nearbyWifiDevices,
    ].request();

    final scanGranted = statuses[Permission.bluetoothScan]?.isGranted ?? false;
    final connectGranted = statuses[Permission.bluetoothConnect]?.isGranted ?? false;
    final advertiseGranted = statuses[Permission.bluetoothAdvertise]?.isGranted ?? false;
    final locationGranted = statuses[Permission.locationWhenInUse]?.isGranted ?? false;
    final wifiGranted = statuses[Permission.nearbyWifiDevices]?.isGranted ?? true;

    return scanGranted && connectGranted && advertiseGranted && locationGranted && wifiGranted;
  }
}
