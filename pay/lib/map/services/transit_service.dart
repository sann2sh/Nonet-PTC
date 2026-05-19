import 'dart:async';
import 'dart:io';
import 'dart:math' show cos, sqrt, asin;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../models/transit_models.dart';

class TransitService {
  List<Stop> _stops = [];

  List<TransitRoute> _routes = [];
  List<RouteStop> _routeStops = [];
  List<Vehicle> _vehicleAssignments = []; // vehicles.csv (id, route_id, label) - keeping the model class name 'Vehicle' for simplicity but it acts as assignment
  List<VehicleDefinition> _vehicleDefinitions = []; // vehicles_info.csv (id, label)

  bool _isLoaded = false;

  Future<void> loadData() async {
    // Initialize files if needed
    await _initFile('routes.csv');
    await _initFile('vehicles.csv');
    await _initFile('stops.csv');
    await _initFile('route_stops.csv');
    await _initFile('vehicles_info.csv'); // Copy master list to local storage

    // Now read everything from local storage
    _vehicleDefinitions = await _loadCsv('vehicles_info.csv', VehicleDefinition.fromCsv);

    _stops = await _loadCsv('stops.csv', Stop.fromCsv);
    _routes = await _loadCsv('routes.csv', TransitRoute.fromCsv);
    _routeStops = await _loadCsv('route_stops.csv', RouteStop.fromCsv);
    _vehicleAssignments = await _loadCsv('vehicles.csv', Vehicle.fromCsv);

    _isLoaded = true;
  }

  Future<void> _initFile(String filename) async {
    final file = await _getLocalFile(filename);
    if (!await file.exists()) {
      print('Initializing $filename from assets...');
      try {
        // Try to load from assets/data/ first as default
        final data = await rootBundle.loadString('assets/data/$filename');
        await file.writeAsString(data);
      } catch (e) {
        print('Error initializing $filename from assets: $e. Creating empty file.');
        // If asset doesn't exist (like if vehicles.csv is fresh), create empty with header depending on file?
        // Actually vehicles.csv header: vehicle_id,route_id,label
        await file.writeAsString(''); // Just empty for now to avoid crash, or better empty header.
      }
    }
  }



  Future<List<T>> _loadCsv<T>(String filename, T Function(List<dynamic>) factory) async {
    final file = await _getLocalFile(filename);
    if (!await file.exists()) return [];

    final String data = await file.readAsString();
    final List<String> lines = data.split('\n');
    final List<T> result = [];

    // Skip header
    for (int i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final parts = line.split(',');
      if (parts.isNotEmpty) {
        try {
           result.add(factory(parts));
        } catch (e) {
          print('Error parsing line $i in $filename: $line. Error: $e');
        }
      }
    }
    return result;
  }

  List<Stop> getStops() => _stops;
  
  List<VehicleDefinition> getAvailableVehicles() => _vehicleDefinitions;

  // Helper to calculate distance
  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    var p = 0.017453292519943295;
    var c = cos;
    var a = 0.5 - c((lat2 - lat1) * p) / 2 +
        c(lat1 * p) * c(lat2 * p) *
            (1 - c((lon2 - lon1) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }

  Stop findNearestStop(LatLng position) {
    if (_stops.isEmpty) {
        throw Exception('No stops loaded');
    }
    
    Stop? nearest;
    double minDistance = double.infinity;

    for (var stop in _stops) {
      final distance = _calculateDistance(
          position.latitude, position.longitude, stop.position.latitude, stop.position.longitude);
      if (distance < minDistance) {
        minDistance = distance;
        nearest = stop;
      }
    }
    return nearest!;
  }

  List<RoutePlan> findRoutes(int fromStopId, int toStopId) {

    List<RoutePlan> plans = [];

    // 1. Direct Routes
    final directRoutes = _findDirectRoutes(fromStopId, toStopId);
    plans.addAll(directRoutes);

    // 2. Transfer Routes (Max 1 transfer)
    final transferRoutes = _findTransferRoutes(fromStopId, toStopId);
    plans.addAll(transferRoutes);

    return plans;
  }

  List<RoutePlan> _findDirectRoutes(int fromId, int toId) {
    List<RoutePlan> plans = [];
    
    // Find routes containing both stops
    final fromRouteStops = _routeStops.where((rs) => rs.stopId == fromId).toList();
    final toRouteStops = _routeStops.where((rs) => rs.stopId == toId).toList();

    for (var startRs in fromRouteStops) {
      for (var endRs in toRouteStops) {
        if (startRs.routeId == endRs.routeId) {
          // Check direction: sequence must increase
          if (startRs.sequence < endRs.sequence) {
             final route = _routes.firstWhere((r) => r.id == startRs.routeId);
             final leg = _createLeg(route, startRs, endRs);
             
             plans.add(RoutePlan(
               type: 'direct', 
               legs: [leg], 
               instruction: 'Go to ${leg.fromStop.name}. Board ${route.name}. Get off at ${leg.toStop.name}.'
             ));
          }
        }
      }
    }
    return plans;
  }

  List<RoutePlan> _findTransferRoutes(int fromId, int toId) {
    List<RoutePlan> plans = [];
    
    // R1: Start -> T
    // R2: T -> End
    
    final startRouteStops = _routeStops.where((rs) => rs.stopId == fromId).toList();
    final endRouteStops = _routeStops.where((rs) => rs.stopId == toId).toList();

    for (var startRs in startRouteStops) {
       // Potential Transfer Stops on this route (after start)
       final possibleStopsOnRoute1 = _routeStops.where((rs) => rs.routeId == startRs.routeId && rs.sequence > startRs.sequence).toList();
       
       for (var transferRs1 in possibleStopsOnRoute1) {
           // Can we go from Transfer Node to End?
           // Find RouteStops for Transfer Node on OTHER routes
           final transferStopsOnOtherRoutes = _routeStops.where((rs) => rs.stopId == transferRs1.stopId && rs.routeId != startRs.routeId).toList();
           
           for (var transferRs2 in transferStopsOnOtherRoutes) {
              // Now check if this route goes to End
              final endRsMatches = endRouteStops.where((rs) => rs.routeId == transferRs2.routeId && rs.sequence > transferRs2.sequence).toList();
              
              for (var endRs in endRsMatches) {
                 // Found a valid transfer!
                 final r1 = _routes.firstWhere((r) => r.id == startRs.routeId);
                 final r2 = _routes.firstWhere((r) => r.id == transferRs2.routeId);
                 
                 final leg1 = _createLeg(r1, startRs, transferRs1);
                 final leg2 = _createLeg(r2, transferRs2, endRs);
                 
                 final transferStop = _stops.firstWhere((s) => s.id == transferRs1.stopId);

                 plans.add(RoutePlan(
                   type: 'transfer',
                   legs: [leg1, leg2],
                   instruction: 'Take ${r1.name} from ${leg1.fromStop.name} to ${transferStop.name}. Transfer to ${r2.name} and go to ${leg2.toStop.name}.'
                 ));
              }
           }
       }
    }
    
    // Deduplicate or limit? For now just return valid ones
    return plans;
  }

  Future<void> saveNewRoute(String name, String color, List<Stop> stops, List<VehicleDefinition> vehicles) async {
    // 1. Generate new Route ID
    int newRouteId = 101;
    if (_routes.isNotEmpty) {
      newRouteId = _routes.map((r) => r.id).reduce((a, b) => a > b ? a : b) + 1;
    }

    // 2. Append to routes.csv
    // Format: route_id,name,color
    final newRouteLine = '$newRouteId,$name,$color';
    await _appendLineToCsv('routes.csv', newRouteLine);

    // 3. Append to route_stops.csv
    // Format: route_id,stop_id,stop_sequence
    for (int i = 0; i < stops.length; i++) {
      final stop = stops[i];
      final newRouteStopLine = '$newRouteId,${stop.id},${i + 1}';
      await _appendLineToCsv('route_stops.csv', newRouteStopLine);
    }

    // 4. Update vehicles.csv (Assignments)
    await _saveVehicleAssignments(newRouteId, vehicles);

    // 5. Reload data
    _isLoaded = false;
    await loadData();
  }

  Future<void> _appendLineToCsv(String filename, String line) async {
    try {
      final file = await _getLocalFile(filename);
      await file.writeAsString('\n$line', mode: FileMode.append);
    } catch (e) {
      print('Error writing to $filename: $e');
      throw e;
    }
  }

  Future<void> _saveVehicleAssignments(int newRouteId, List<VehicleDefinition> selectedVehicles) async {
    // We append new assignments to the end of vehicles.csv
    // Format: vehicle_id,route_id,label
    // Note: If a vehicle was already assigned, we technically should remove old assignment?
    // For MVP, just appending new assignment might be okay, but duplication is bad.
    // The user requirement says "save the vechile info with route in vehicles.csv".
    // I will read, remove old assignments for these vehicle IDs, then append new ones.
    
    try {
        final file = await _getLocalFile('vehicles.csv');
        List<String> lines = [];
        if (await file.exists()) {
             lines = await file.readAsLines();
        } else {
             // Create header
             lines.add('vehicle_id,route_id,label');
        }
        
        // Remove existing lines for the selected vehicle IDs to avoid duplicates for same vehicle
        // (Assuming a vehicle can only be on one route at a time)
        final selectedIds = selectedVehicles.map((v) => v.id).toSet();
        
        final List<String> keptLines = [];
        // Keep header
        if (lines.isNotEmpty) keptLines.add(lines.first);
        
        for (int i = 1; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.isEmpty) continue;
            final parts = line.split(',');
            if (parts.length >= 1) {
                int vId = int.parse(parts[0]);
                if (!selectedIds.contains(vId)) {
                    keptLines.add(line);
                }
            }
        }
        
        // Add new assignments
        for (var v in selectedVehicles) {
            keptLines.add('${v.id},$newRouteId,${v.label}');
        }
        
        await file.writeAsString(keptLines.join('\n'));

    } catch (e) {
      print('Error saving vehicle assignments: $e');
      throw e;
    }
  }
  
  Future<File> _getLocalFile(String filename) async {
    // Platform-specific External path for Android 
    // This usually maps to /storage/emulated/0/Android/data/com.example.map/files
    final directory = await getExternalStorageDirectory(); 
    return File('${directory!.path}/$filename');
  }

  RouteLeg _createLeg(TransitRoute route, RouteStop start, RouteStop end) {
     final fromStop = _stops.firstWhere((s) => s.id == start.stopId);
     final toStop = _stops.firstWhere((s) => s.id == end.stopId);
     
     // Get all stops in between for polyline
     final segmentStops = _routeStops.where((rs) => rs.routeId == route.id && rs.sequence >= start.sequence && rs.sequence <= end.sequence)
         .map((rs) => _stops.firstWhere((s) => s.id == rs.stopId))
         .toList();
         
     final rawSegment = _routeStops.where((rs) => rs.routeId == route.id && rs.sequence >= start.sequence && rs.sequence <= end.sequence).toList();
     rawSegment.sort((a, b) => a.sequence.compareTo(b.sequence));
     final orderedStops = rawSegment.map((rs) => _stops.firstWhere((s) => s.id == rs.stopId)).toList();

     // Find vehicles for this route from assignments
     final vehicles = _vehicleAssignments.where((v) => v.routeId == route.id).toList();

     return RouteLeg(
       route: route,
       fromStop: fromStop,
       toStop: toStop,
       stops: orderedStops,
       vehicles: vehicles,
     );
  }
}
