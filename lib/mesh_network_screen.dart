import 'package:direct_and_nearby_poc/connection_status.dart';
import 'package:direct_and_nearby_poc/mesh_network_manager.dart';
import 'package:flutter/material.dart';
import 'package:nearby_connections/nearby_connections.dart';

class MeshNetworkScreen extends StatefulWidget {
  const MeshNetworkScreen({super.key});

  @override
  MeshNetworkScreenState createState() => MeshNetworkScreenState();
}

class MeshNetworkScreenState extends State<MeshNetworkScreen> {
  final MeshNetworkManager _meshManager = MeshNetworkManager();
  Map<String, ConnectionInfo> _devices = {};
  ConnectionStatus _status = ConnectionStatus.stopped;

  @override
  void initState() {
    super.initState();
    _initializeMesh();
  }

  Future<void> _initializeMesh() async {
    // Generate or retrieve device ID (you can use device_info_plus package)
    String deviceId = 'DEVICE_${DateTime.now().millisecondsSinceEpoch}';
    String deviceName = 'Device_${deviceId.substring(deviceId.length - 4)}';

    await _meshManager.initialize(deviceId, deviceName);

    // Listen to device updates
    _meshManager.devicesStream.listen((devices) {
      setState(() {
        _devices = devices;
      });
    });

    // Listen to connection status
    _meshManager.connectionStatusStream.listen((status) {
      setState(() {
        _status = status;
      });
    });

    // Auto-start mesh network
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
                    'Status: ${_status.toString().split('.').last}',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status: ${_status.toString().split('.').last}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Connected Devices: ${_devices.length}',
                      style: TextStyle(fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _devices.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Searching for nearby devices...'),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _devices.length,
                    itemBuilder: (context, index) {
                      String endpointId = _devices.keys.elementAt(index);
                      ConnectionInfo info = _devices[endpointId]!;

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.blue,
                          child: Icon(Icons.phone_android),
                        ),
                        title: Text(info.endpointName),
                        subtitle: Text('ID: ${info.endpointName}'),
                        trailing: IconButton(
                          icon: Icon(Icons.message),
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
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            heroTag: 'broadcast',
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
          ),
          SizedBox(height: 16),
          FloatingActionButton(
            heroTag: 'refresh',
            onPressed: () async {
              await _meshManager.stopMeshNetwork();
              await _meshManager.startMeshNetwork();
            },
            tooltip: 'Restart Network',
            child: Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _meshManager.stopMeshNetwork();
    _meshManager.dispose();
    super.dispose();
  }
}
