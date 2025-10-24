import 'package:direct_and_nearby_poc/connection_status.dart';
import 'package:direct_and_nearby_poc/discovered_device.dart';
import 'package:direct_and_nearby_poc/mesh_network_manager.dart';
import 'package:flutter/material.dart';
import 'package:nearby_connections/nearby_connections.dart';

class MeshNetworkScreen extends StatefulWidget {
  const MeshNetworkScreen({super.key});

  @override
  MeshNetworkScreenState createState() => MeshNetworkScreenState();
}

class MeshNetworkScreenState extends State<MeshNetworkScreen>
    with SingleTickerProviderStateMixin {
  final MeshNetworkManager _meshManager = MeshNetworkManager();
  Map<String, DiscoveredDevice> _discoveredDevices = {};
  Map<String, ConnectionInfo> _connectedDevices = {};
  ConnectionStatus _status = ConnectionStatus.stopped;
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _initializeMesh();
  }

  Future<void> _initializeMesh() async {
    // Generate or retrieve device ID (you can use device_info_plus package)
    String deviceId = 'DEVICE_${DateTime.now().millisecondsSinceEpoch}';
    String deviceName = 'Device_${deviceId.substring(deviceId.length - 4)}';

    await _meshManager.initialize(deviceId, deviceName);

    // Listen to discovered devices
    _meshManager.discoveredDevicesStream.listen((devices) {
      setState(() {
        _discoveredDevices = devices;
      });
    });

    // Listen to connected devices
    _meshManager.connectedDevicesStream.listen((devices) {
      setState(() {
        _connectedDevices = devices;
      });
    });

    // Listen to connection status
    _meshManager.connectionStatusStream.listen((status) {
      setState(() {
        _status = status;
      });
    });

    // Start mesh network (advertising and discovery)
    await _meshManager.startMeshNetwork();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('P2P Mesh Network'),
        actions: [
          IconButton(
            icon: Icon(Icons.info),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text('Device Info'),
                  content: Text(
                    'Device ID: ${_meshManager.deviceName}\n'
                    'Status: ${_status.toString().split('.').last}\n'
                    'Discovered: ${_discoveredDevices.length}\n'
                    'Connected: ${_connectedDevices.length}',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text('OK'),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              icon: Icon(Icons.search),
              text: 'Discovered (${_discoveredDevices.length})',
            ),
            Tab(
              icon: Icon(Icons.link),
              text: 'Connected (${_connectedDevices.length})',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildDiscoveredTab(), _buildConnectedTab()],
      ),
      floatingActionButton: _tabController.index == 1
          ? FloatingActionButton(
              onPressed: () async {
                await _meshManager.broadcastMessage(
                  'Broadcast from ${_meshManager.deviceId}',
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Broadcast sent to all devices')),
                  );
                }
              },
              tooltip: 'Broadcast Message',
              child: Icon(Icons.cast),
            )
          : null,
    );
  }

  Widget _buildDiscoveredTab() {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.all(16),
          child: Card(
            color: Colors.blue.shade50,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Tap on any device to connect',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: _discoveredDevices.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Searching for nearby devices...'),
                      SizedBox(height: 8),
                      Text(
                        'Status: ${_status.toString().split('.').last}',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: _discoveredDevices.length,
                  itemBuilder: (context, index) {
                    String endpointId = _discoveredDevices.keys.elementAt(
                      index,
                    );
                    DiscoveredDevice device = _discoveredDevices[endpointId]!;

                    return Card(
                      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.green,
                          child: Icon(Icons.phone_android),
                        ),
                        title: Text(
                          device.endpointName,
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text('ID: ${device.endpointId}'),
                        trailing: ElevatedButton.icon(
                          icon: Icon(Icons.link, size: 18),
                          label: Text('Connect'),
                          onPressed: () async {
                            await _meshManager.connectToDevice(endpointId);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Connecting to ${device.endpointName}...',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildConnectedTab() {
    return _connectedDevices.isEmpty
        ? Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.link_off, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text('No connected devices'),
                SizedBox(height: 8),
                Text(
                  'Go to Discovered tab to connect',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          )
        : ListView.builder(
            padding: EdgeInsets.all(8),
            itemCount: _connectedDevices.length,
            itemBuilder: (context, index) {
              String endpointId = _connectedDevices.keys.elementAt(index);
              ConnectionInfo info = _connectedDevices[endpointId]!;

              return Card(
                margin: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue,
                    child: Icon(Icons.phone_android),
                  ),
                  title: Text(
                    info.endpointName,
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text('Token: ${info.authenticationToken}')],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(Icons.message, color: Colors.blue),
                        onPressed: () async {
                          await _meshManager.sendMessage(
                            endpointId,
                            'Hello from ${_meshManager.deviceId}',
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Message sent to ${info.endpointName}',
                                ),
                              ),
                            );
                          }
                        },
                        tooltip: 'Send Message',
                      ),
                      IconButton(
                        icon: Icon(Icons.link_off, color: Colors.red),
                        onPressed: () async {
                          await _meshManager.disconnectDevice(endpointId);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Disconnected from ${info.endpointName}',
                                ),
                              ),
                            );
                          }
                        },
                        tooltip: 'Disconnect',
                      ),
                    ],
                  ),
                ),
              );
            },
          );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _meshManager.stopMeshNetwork();
    _meshManager.dispose();
    super.dispose();
  }
}
