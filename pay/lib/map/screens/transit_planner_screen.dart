
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../models/transit_models.dart';
import '../services/transit_service.dart';
import 'edit_map_screen.dart';

class TransitPlannerScreen extends StatefulWidget {
  const TransitPlannerScreen({super.key});

  @override
  State<TransitPlannerScreen> createState() => _TransitPlannerScreenState();
}

enum SelectionMode { none, start, end }

class _TransitPlannerScreenState extends State<TransitPlannerScreen> {
  final TransitService _service = TransitService();
  List<Stop> _stops = [];
  bool _isLoading = true;

  // Route Data
  Stop? _fromStop;
  Stop? _toStop;
  LatLng? _startLocation;
  LatLng? _endLocation;
  
  List<RoutePlan> _routes = [];
  RoutePlan? _selectedRoute;

  // Map State
  GoogleMapController? _mapController;
  Set<Polyline> _polylines = {};
  Set<Marker> _markers = {};
  SelectionMode _selectionMode = SelectionMode.none;
  
  static const CameraPosition _kInitialPosition = CameraPosition(
    target: LatLng(27.7172, 85.3240), // Kathmandu
    zoom: 12,
  );

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await _service.loadData();
    setState(() {
      _stops = _service.getStops();
      _isLoading = false;
    });
  }

  void _onMapTap(LatLng position) {
    if (_selectionMode == SelectionMode.none) return;

    final nearestShop = _service.findNearestStop(position); // Logic implemented in service

    setState(() {
      if (_selectionMode == SelectionMode.start) {
        _startLocation = position;
        _fromStop = nearestShop;
        _selectionMode = SelectionMode.none; // Auto-exit mode after selection
        _updateMapOnlyMarkers(); // Refresh markers to show selection
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Start set to near: ${nearestShop.name}')));
      } else if (_selectionMode == SelectionMode.end) {
        _endLocation = position;
        _toStop = nearestShop;
        _selectionMode = SelectionMode.none;
        _updateMapOnlyMarkers();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Destination set to near: ${nearestShop.name}')));
      }
    });
  }

  void _findRoutes() {
    if (_fromStop == null || _toStop == null) {
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select both Start and Destination on the map.')));
       return;
    }
    
    setState(() {
      _routes = _service.findRoutes(_fromStop!.id, _toStop!.id);
      _selectedRoute = null;
      _polylines.clear();
      // Keep start/end markers
      _updateMapOnlyMarkers(); 
    });

    if (_routes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No routes found with max 1 transfer.')));
    } else {
      _selectRoute(_routes.first);
    }
  }

  void _selectRoute(RoutePlan plan) {
    setState(() {
      _selectedRoute = plan;
      _updateMapWithRoute(plan);
    });
  }
  
  void _updateMapOnlyMarkers() {
      // Helper to just draw start/end user locations and nearest stops
      Set<Marker> newMarkers = {};
      
      if (_startLocation != null) {
          newMarkers.add(Marker(
            markerId: const MarkerId('user_start'),
            position: _startLocation!,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
            infoWindow: const InfoWindow(title: 'Your Start Location'),
          ));
      }
      if (_endLocation != null) {
          newMarkers.add(Marker(
            markerId: const MarkerId('user_end'),
            position: _endLocation!,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            infoWindow: const InfoWindow(title: 'Your Destination'),
          ));
      }
      
      // Also show the nearest stops? Maybe as different markers or just rely on text
      if (_fromStop != null) {
          newMarkers.add(Marker(
            markerId: const MarkerId('stop_start'),
            position: _fromStop!.position,
            alpha: 0.7,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
            infoWindow: InfoWindow(title: 'Nearest Stop: ${_fromStop!.name}'),
          ));
      }
      if (_toStop != null) {
          newMarkers.add(Marker(
            markerId: const MarkerId('stop_end'),
            position: _toStop!.position,
            alpha: 0.7,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
             infoWindow: InfoWindow(title: 'Nearest Stop: ${_toStop!.name}'),
          ));
      }

      _markers = newMarkers;
  }

  void _updateMapWithRoute(RoutePlan plan) {
    Set<Polyline> newPolylines = {};
    // Start with current markers (User Start/End, Nearest Stops)
    _updateMapOnlyMarkers();
    Set<Marker> newMarkers = Set.from(_markers);
    
    LatLngBounds? bounds;

    // Process Legs
    for (var leg in plan.legs) {
        Color color = Colors.blue; 
        try {
           String hex = leg.route.color.replaceAll('#', '');
           if (hex.length == 6) {
             color = Color(int.parse('0xFF$hex'));
           }
        } catch (_) {}

        List<LatLng> points = leg.stops.map((s) => s.position).toList();
        
        newPolylines.add(Polyline(
          polylineId: PolylineId('route_${leg.route.id}_${leg.fromStop.id}'),
          points: points,
          color: color,
          width: 5,
        ));

        // Transfer Marker
        if (plan.legs.length > 1 && leg == plan.legs.first) {
             newMarkers.add(Marker(
              markerId: const MarkerId('transfer'),
              position: leg.toStop.position,
              infoWindow: InfoWindow(title: 'Transfer: ${leg.toStop.name}'),
              icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow),
            ));
        }
        
        // Bounds calc
        for (var point in points) {
           if (bounds == null) {
             bounds = LatLngBounds(southwest: point, northeast: point);
           } else {
             bounds = LatLngBounds(
               southwest: LatLng(
                 point.latitude < bounds!.southwest.latitude ? point.latitude : bounds!.southwest.latitude,
                 point.longitude < bounds!.southwest.longitude ? point.longitude : bounds!.southwest.longitude,
               ),
               northeast: LatLng(
                 point.latitude > bounds!.northeast.latitude ? point.latitude : bounds!.northeast.latitude,
                 point.longitude > bounds!.northeast.longitude ? point.longitude : bounds!.northeast.longitude,
               ),
             );
           }
        }
    }
    
    // Expand bounds to include user start/end
    if (_startLocation != null) bounds = _expandBounds(bounds, _startLocation!);
    if (_endLocation != null) bounds = _expandBounds(bounds, _endLocation!);

    setState(() {
      _polylines = newPolylines;
      _markers = newMarkers;
    });

    if (bounds != null && _mapController != null) {
      try {
        _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds!, 50));
      } catch (e) {
        print('Error animating camera: $e');
      }
    }
  }
  
  LatLngBounds _expandBounds(LatLngBounds? bounds, LatLng point) {
      if (bounds == null) return LatLngBounds(southwest: point, northeast: point);
      return LatLngBounds(
        southwest: LatLng(
          point.latitude < bounds.southwest.latitude ? point.latitude : bounds.southwest.latitude,
          point.longitude < bounds.southwest.longitude ? point.longitude : bounds.southwest.longitude,
        ),
        northeast: LatLng(
           point.latitude > bounds.northeast.latitude ? point.latitude : bounds.northeast.latitude,
           point.longitude > bounds.northeast.longitude ? point.longitude : bounds.northeast.longitude,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true, // For map to go behind
      appBar: AppBar(
        title: const Text('Transit Planner', style: TextStyle(color: Colors.black87)),
        backgroundColor: Colors.white.withOpacity(0.9),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const EditMapScreen()),
              );
              if (result == true) {
                setState(() => _isLoading = true);
                _loadData();
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // 1. Map Layer
          GoogleMap(
            initialCameraPosition: _kInitialPosition,
            onMapCreated: (c) {
              _mapController = c;
              if (_selectedRoute != null) {
                _updateMapWithRoute(_selectedRoute!);
              }
            },
            onTap: _onMapTap,
            polylines: _polylines,
            markers: _markers,
            padding: const EdgeInsets.only(bottom: 100), // Space for bottom sheet
          ),

          // 2. Selection UI (Top Overlay)
          Positioned(
             top: 100,
             left: 16,
             right: 16,
             child: Card(
               elevation: 4,
               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
               child: Padding(
                 padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                 child: Column(
                   mainAxisSize: MainAxisSize.min,
                   children: [
                     Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                         _buildSelectionButton(
                           label: 'Set Start', 
                           icon: Icons.location_on_outlined, 
                           color: Colors.green, 
                           isSelected: _selectionMode == SelectionMode.start,
                           onTap: () => setState(() => _selectionMode = SelectionMode.start)
                         ),
                         _buildSelectionButton(
                           label: 'Set Dest', 
                           icon: Icons.flag_outlined, 
                           color: Colors.red, 
                           isSelected: _selectionMode == SelectionMode.end,
                           onTap: () => setState(() => _selectionMode = SelectionMode.end)
                         ),
                      ],
                    ),
                    if (_fromStop != null) 
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(children: [const Icon(Icons.my_location, size: 16, color: Colors.green), const SizedBox(width: 8), Text('Start: ${_fromStop!.name}')]),
                      ),
                    if (_toStop != null) 
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(children: [const Icon(Icons.flag, size: 16, color: Colors.red), const SizedBox(width: 8), Text('End: ${_toStop!.name}')]),
                      ),
                    
                    if (_fromStop != null && _toStop != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _findRoutes,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blueAccent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Find Best Route'),
                          ),
                        ),
                      ),
                   ],
                 ),
               ),
             ),
          ),

          // 3. Route Details Bottom Sheet
          if (_selectedRoute != null)
            DraggableScrollableSheet(
              initialChildSize: 0.4,
              minChildSize: 0.2, // Summary view
              maxChildSize: 0.8, // Full details
              builder: (context, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                    boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, -2))],
                  ),
                  child: Column(
                    children: [
                      // Handle
                      Center(
                        child: Container(
                          margin: const EdgeInsets.only(top: 12, bottom: 8),
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                      
                      // Summary Header
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                        child: Row(
                          children: [
                            Icon(
                              _selectedRoute!.type == 'direct' ? Icons.directions_bus : Icons.transfer_within_a_station,
                              color: Colors.blueAccent,
                              size: 28,
                            ),
                            const SizedBox(width: 16),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _selectedRoute!.type == 'direct' ? 'Direct Route' : 'Transfer Route',
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                Text('${_selectedRoute!.legs.length} Leg(s) • Estimated Fare: Rs 25'), // Dummy fare
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      
                      // Step-by-Step Instructions
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          children: _buildRouteInstructions(_selectedRoute!),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

          if (_isLoading)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }

  Widget _buildSelectionButton({
    required String label, 
    required IconData icon, 
    required Color color, 
    required bool isSelected, 
    required VoidCallback onTap
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? color : Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(color: isSelected ? color : Colors.black87, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRouteInstructions(RoutePlan plan) {
    List<Widget> steps = [];
    
    // 1. Goto Start
    steps.add(_buildTimelineStep(
      icon: Icons.directions_walk,
      color: Colors.green,
      title: 'Goto ${plan.legs.first.fromStop.name}',
      subtitle: 'Walk to the starting bus stop',
      isLast: false,
    ));

    for (int i = 0; i < plan.legs.length; i++) {
       final leg = plan.legs[i];
       bool isLastLeg = i == plan.legs.length - 1;
       
       // 2. Take Bus
       steps.add(_buildTimelineStep(
         icon: Icons.directions_bus,
         color: Colors.blueAccent,
         title: 'Take a bus to ${leg.toStop.name}',
         subtitle: 'Route: ${leg.route.name}',
         content: _buildVehicleList(leg.vehicles),
         isLast: false,
       ));
       
       // 3. Reach End of Leg
       if (!isLastLeg) {
          // Transfer logic
          steps.add(_buildTimelineStep(
            icon: Icons.location_on,
            color: Colors.orange,
            title: 'Reach ${leg.toStop.name}',
            subtitle: 'Get off here',
            isLast: false,
          ));
          
          steps.add(_buildTimelineStep(
            icon: Icons.transfer_within_a_station,
            color: Colors.orange,
            title: 'Transfer',
            subtitle: 'Wait for next bus',
            isLast: false,
          ));
       } else {
          // Final Destination
           steps.add(_buildTimelineStep(
            icon: Icons.flag,
            color: Colors.red,
            title: 'Reach ${leg.toStop.name}',
            subtitle: 'Get off at final destination',
            isLast: true,
          ));
       }
    }
    
    return steps;
  }

  Widget _buildTimelineStep({
    required IconData icon, 
    required Color color, 
    required String title, 
    required String subtitle, 
    Widget? content,
    required bool isLast
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline Line
          Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 18),
              ),
              if (!isLast) Expanded(child: Container(width: 2, color: Colors.grey.shade300)),
            ],
          ),
          const SizedBox(width: 16),
          
          // Content
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
                  if (content != null) ...[
                    const SizedBox(height: 8),
                    content,
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleList(List<Vehicle> vehicles) {
    if (vehicles.isEmpty) return const SizedBox.shrink();
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8.0, top: 4.0),
          child: Text(
            'Available Vehicles (${vehicles.length})', 
            style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700, fontWeight: FontWeight.w600)
          ),
        ),
        SizedBox(
          height: 60,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: vehicles.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.shade100),
                  boxShadow: [
                    BoxShadow(color: Colors.blue.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.directions_bus_filled, color: Colors.blue.shade700, size: 20),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vehicles[index].label, 
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)
                        ),
                        const Text('Active', style: TextStyle(color: Colors.green, fontSize: 10)),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
