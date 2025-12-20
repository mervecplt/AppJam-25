import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

class NearbyService {
  final Strategy strategy = Strategy.P2P_CLUSTER;
  String userName = "User-${Random().nextInt(1000)}";
  Map<String, ConnectionInfo> connectedDevices = {};

  // Callbacks
  Function(Map<String, dynamic>)? onMessageReceived;
  Function(String)? onConnectionEstablished;
  Function(String)? onConnectionLost;

  Future<void> checkPermissions() async {
    await [
      Permission.location,
      Permission.bluetooth,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.nearbyWifiDevices,
    ].request();
  }

  Future<bool> startAdvertising() async {
    try {
      bool result = await Nearby().startAdvertising(
        userName,
        strategy,
        onConnectionInitiated: (String id, ConnectionInfo info) {
          _onConnectionInitiated(id, info);
        },
        onConnectionResult: (String id, Status status) {
          _onConnectionResult(id, status);
        },
        onDisconnected: (String id) {
          _onDisconnected(id);
        },
      );
      return result;
    } catch (e) {
      print(e);
      return false;
    }
  }

  Future<bool> startDiscovery() async {
    try {
      bool result = await Nearby().startDiscovery(
        userName,
        strategy,
        onEndpointFound: (String id, String userName, String serviceId) {
          // Automatically request connection
          Nearby().requestConnection(
            this.userName,
            id,
            onConnectionInitiated: (String id, ConnectionInfo info) {
              _onConnectionInitiated(id, info);
            },
            onConnectionResult: (String id, Status status) {
              _onConnectionResult(id, status);
            },
            onDisconnected: (String id) {
              _onDisconnected(id);
            },
          );
        },
        onEndpointLost: (id) {
          print("Endpoint lost: $id");
        },
      );
      return result;
    } catch (e) {
      print(e);
      return false;
    }
  }

  void stopAll() {
    Nearby().stopAdvertising();
    Nearby().stopDiscovery();
    Nearby().stopAllEndpoints();
    connectedDevices.clear();
  }

  void _onConnectionInitiated(String id, ConnectionInfo info) {
    // Automatically accept connection
    Nearby().acceptConnection(
      id,
      onPayLoadRecieved: (String endId, Payload payload) {
        if (payload.type == PayloadType.BYTES) {
          String str = String.fromCharCodes(payload.bytes!);
          try {
            Map<String, dynamic> data = jsonDecode(str);
            if (onMessageReceived != null) {
              onMessageReceived!(data);
            }
          } catch (e) {
            print("Error parsing message: $e");
          }
        }
      },
    );
  }

  void _onConnectionResult(String id, Status status) {
    if (status == Status.CONNECTED) {
      connectedDevices[id] = ConnectionInfo(id, id, true); // Dummy info
      if (onConnectionEstablished != null) {
        onConnectionEstablished!(id);
      }
    } else {
      print("Connection to $id failed: $status");
    }
  }

  void _onDisconnected(String id) {
    connectedDevices.remove(id);
    if (onConnectionLost != null) {
      onConnectionLost!(id);
    }
  }

  Future<void> sendMessage(Map<String, dynamic> message) async {
    if (connectedDevices.isEmpty) return;

    String jsonStr = jsonEncode(message);
    Uint8List bytes = Uint8List.fromList(utf8.encode(jsonStr));

    for (String id in connectedDevices.keys) {
      try {
        await Nearby().sendBytesPayload(id, bytes);
      } catch (e) {
        print("Error sending to $id: $e");
      }
    }
  }
}
