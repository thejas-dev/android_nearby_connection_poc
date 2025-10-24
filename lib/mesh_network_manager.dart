import 'dart:typed_data';

import 'package:direct_and_nearby_poc/connection_status.dart';
import 'package:flutter/material.dart';
import 'package:location/location.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'dart:async';

import 'package:permission_handler/permission_handler.dart';

class MeshNetworkManager {
  final Nearby _nearby = Nearby();
  final String _serviceId =
      "com.yourapp.mesh"; // Change this to your unique service ID

  // Store connected devices
  final Map<String, ConnectionInfo> _connectedDevices = {};

  // Device info
  late String _deviceId;
  String _deviceName = '';

  // Stream controllers for updates
  final _devicesController =
      StreamController<Map<String, ConnectionInfo>>.broadcast();
  final _connectionStatusController =
      StreamController<ConnectionStatus>.broadcast();

  // Getters
  Stream<Map<String, ConnectionInfo>> get devicesStream =>
      _devicesController.stream;
  Stream<ConnectionStatus> get connectionStatusStream =>
      _connectionStatusController.stream;
  Map<String, ConnectionInfo> get connectedDevices =>
      Map.unmodifiable(_connectedDevices);
  String get deviceId => _deviceId;
  String get deviceName => _deviceName;

  bool _isAdvertising = false;
  bool _isDiscovering = false;

  Future<void> initialize(String deviceId, String deviceName) async {
    _deviceId = deviceId;
    _deviceName = deviceName;

    // Request permissions
    await _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    // Request necessary permissions for Nearby Connections
    if (await Permission.location.isGranted) {
      await Permission.location.request();
    }
    if (await Permission.location.serviceStatus.isEnabled) {
      await Location.instance.requestService();
    }

    if (await Permission.storage.isGranted) {
      await Permission.storage.request();
    }
    bool notGranted = !(await Future.wait([
      // Check Permissions
      Permission.bluetooth.isGranted,
      Permission.bluetoothAdvertise.isGranted,
      Permission.bluetoothConnect.isGranted,
      Permission.bluetoothScan.isGranted,
      Permission.locationWhenInUse.isGranted,
    ])).any((element) => false);
    print(notGranted);
    if (notGranted) {
      await [
        Permission.bluetooth,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
        Permission.locationWhenInUse,
      ].request();
    }
    await Permission.nearbyWifiDevices.request();
  }

  Future<void> startMeshNetwork() async {
    // Start both advertising and discovery simultaneously
    await Future.wait([_startAdvertising(), _startDiscovery()]);
  }

  Future<void> _startAdvertising() async {
    if (_isAdvertising) return;

    try {
      bool success = await _nearby.startAdvertising(
        _deviceName,
        Strategy.P2P_CLUSTER, // Allows multiple connections
        onConnectionInitiated: _onConnectionInitiated,
        onConnectionResult: _onConnectionResult,
        onDisconnected: _onDisconnected,
        serviceId: _serviceId,
      );

      _isAdvertising = success;
      if (success) {
        debugPrint('Started advertising as $_deviceName');
        _connectionStatusController.add(ConnectionStatus.advertising);
      }
    } catch (e) {
      debugPrint('Error starting advertising: $e');
    }
  }

  Future<void> _startDiscovery() async {
    if (_isDiscovering) return;

    try {
      await _nearby.stopDiscovery();
      bool success = await _nearby.startDiscovery(
        _deviceName,
        Strategy.P2P_CLUSTER,
        onEndpointFound: _onEndpointFound,
        onEndpointLost: _onEndpointLost,
        serviceId: _serviceId,
      );

      _isDiscovering = success;
      if (success) {
        debugPrint('Started discovery');
        _connectionStatusController.add(ConnectionStatus.discovering);
      }
    } catch (e) {
      debugPrint('Error starting discovery: $e');
    }
  }

  void _onEndpointFound(
    String endpointId,
    String endpointName,
    String serviceId,
  ) {
    debugPrint('Found endpoint: $endpointName ($endpointId)');

    // Check if already connected
    if (_connectedDevices.containsKey(endpointId)) {
      debugPrint('Already connected to $endpointName');
      return;
    }

    // Auto-request connection
    _requestConnection(endpointId, endpointName);
  }

  void _onEndpointLost(String? endpointId) {
    debugPrint('Lost endpoint: $endpointId');
  }

  Future<void> _requestConnection(
    String endpointId,
    String endpointName,
  ) async {
    try {
      await _nearby.requestConnection(
        _deviceName,
        endpointId,
        onConnectionInitiated: _onConnectionInitiated,
        onConnectionResult: _onConnectionResult,
        onDisconnected: _onDisconnected,
      );
    } catch (e) {
      debugPrint('Error requesting connection to $endpointName: $e');
    }
  }

  void _onConnectionInitiated(String endpointId, ConnectionInfo info) {
    debugPrint('Connection initiated with ${info.endpointName} ($endpointId)');

    // Auto-accept all connections for mesh network
    _nearby.acceptConnection(
      endpointId,
      onPayLoadRecieved: (endpointId, payload) =>
          _onPayloadReceived(endpointId, payload),
      onPayloadTransferUpdate: (endpointId, payloadTransferUpdate) {
        // Handle payload transfer updates if needed
      },
    );
  }

  void _onConnectionResult(String endpointId, Status status) {
    if (status == Status.CONNECTED) {
      debugPrint('Connected to $endpointId');

      // Get connection info
      _connectedDevices[endpointId] = ConnectionInfo(
        endpointId,
        _getDeviceNameFromId(endpointId),
        true,
      );

      _devicesController.add(_connectedDevices);
      _connectionStatusController.add(ConnectionStatus.connected);

      // Send initial handshake with device info
      _sendDeviceInfo(endpointId);

      // Share information about other connected devices
      _shareConnectedDevices(endpointId);
    } else if (status == Status.REJECTED) {
      debugPrint('Connection rejected by $endpointId');
    } else if (status == Status.ERROR) {
      debugPrint('Connection error with $endpointId');
    }
  }

  void _onDisconnected(String endpointId) {
    debugPrint('Disconnected from $endpointId');
    _connectedDevices.remove(endpointId);
    _devicesController.add(_connectedDevices);
    _connectionStatusController.add(ConnectionStatus.disconnected);
  }

  void _onPayloadReceived(String endpointId, Payload payload) {
    if (payload.type == PayloadType.BYTES) {
      String message = String.fromCharCodes(payload.bytes!);
      debugPrint('Received from $endpointId: $message');

      // Handle mesh network messages
      _handleMeshMessage(endpointId, message);
    }
  }

  void _handleMeshMessage(String fromEndpointId, String message) {
    // Parse mesh network messages
    // Format: "TYPE:DATA"
    List<String> parts = message.split(':');
    if (parts.length < 2) return;

    String type = parts[0];
    String data = parts.sublist(1).join(':');

    switch (type) {
      case 'DEVICE_INFO':
        // Store device information
        debugPrint('Device info from $fromEndpointId: $data');
        break;
      case 'CONNECTED_DEVICES':
        // Another device shared its connected devices
        _handleConnectedDevicesList(data);
        break;
      default:
        // Handle application-specific messages
        break;
    }
  }

  void _handleConnectedDevicesList(String devicesJson) {
    // Parse and potentially discover new devices to connect to
    // This helps create a full mesh by connecting to devices that are
    // connected to your peers but not directly to you
    debugPrint('Received connected devices list: $devicesJson');
  }

  void _sendDeviceInfo(String endpointId) {
    String info = 'DEVICE_INFO:$_deviceId|$_deviceName';
    _sendMessage(endpointId, info);
  }

  void _shareConnectedDevices(String endpointId) {
    // Share list of connected devices to help build mesh
    List<String> deviceIds = _connectedDevices.keys.toList();
    String devicesInfo = 'CONNECTED_DEVICES:${deviceIds.join(',')}';
    _sendMessage(endpointId, devicesInfo);
  }

  Future<void> sendMessage(String endpointId, String message) async {
    await _sendMessage(endpointId, message);
  }

  Future<void> _sendMessage(String endpointId, String message) async {
    try {
      await _nearby.sendBytesPayload(
        endpointId,
        Uint8List.fromList(message.codeUnits),
      );
    } catch (e) {
      debugPrint('Error sending message to $endpointId: $e');
    }
  }

  Future<void> broadcastMessage(String message) async {
    for (String endpointId in _connectedDevices.keys) {
      await sendMessage(endpointId, message);
    }
  }

  String _getDeviceNameFromId(String endpointId) {
    // Try to get device name from connection info
    return _connectedDevices[endpointId]?.endpointName ?? endpointId;
  }

  Future<void> stopMeshNetwork() async {
    await _nearby.stopAdvertising();
    await _nearby.stopDiscovery();
    await _nearby.stopAllEndpoints();

    _isAdvertising = false;
    _isDiscovering = false;
    _connectedDevices.clear();

    _devicesController.add(_connectedDevices);
    _connectionStatusController.add(ConnectionStatus.stopped);
  }

  void dispose() {
    _devicesController.close();
    _connectionStatusController.close();
  }
}
