import 'package:flutter/material.dart';
import '../models/transit_models.dart';
import '../services/transit_service.dart';

class EditMapScreen extends StatefulWidget {
  const EditMapScreen({super.key});

  @override
  State<EditMapScreen> createState() => _EditMapScreenState();
}

class _EditMapScreenState extends State<EditMapScreen> {
  final TransitService _service = TransitService();
  final _formKey = GlobalKey<FormState>();

  // Form Data
  String _routeName = '';
  String _routeColor = '#000000'; // Default black

  // Selection Data
  List<Stop> _availableStops = [];
  List<VehicleDefinition> _availableVehicles = [];

  // User Selections
  final List<Stop> _selectedStops = [];
  final List<VehicleDefinition> _selectedVehicles = [];

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await _service.loadData();
    setState(() {
      _availableStops = _service.getStops();
      _availableVehicles = _service.getAvailableVehicles();
      _isLoading = false;
    });
  }

  void _toggleStop(Stop stop) {
    setState(() {
      if (_selectedStops.contains(stop)) {
        _selectedStops.remove(stop);
      } else {
        _selectedStops.add(stop);
      }
    });
  }

  void _toggleVehicle(VehicleDefinition vehicle) {
    setState(() {
      if (_selectedVehicles.contains(vehicle)) {
        _selectedVehicles.remove(vehicle);
      } else {
        _selectedVehicles.add(vehicle);
      }
    });
  }

  Future<void> _saveRoute() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedStops.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least 2 stops.')),
      );
      return;
    }

    _formKey.currentState!.save();

    setState(() => _isLoading = true);

    try {
      await _service.saveNewRoute(
        _routeName,
        _routeColor,
        _selectedStops,
        _selectedVehicles,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Route saved successfully!')),
        );
        Navigator.pop(context, true); // Return true to indicate reload needed
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving route: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Map - Create Route'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saveRoute,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ROute Details
                    const Text('Route Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Route Name',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a route name';
                        }
                        return null;
                      },
                      onSaved: (value) => _routeName = value!,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Route Color',
                        border: OutlineInputBorder(),
                      ),
                      value: _routeColor,
                      items: const [
                        DropdownMenuItem(value: '#000000', child: Text('Black')),
                        DropdownMenuItem(value: '#FF0000', child: Text('Red')),
                        DropdownMenuItem(value: '#00FF00', child: Text('Green')),
                        DropdownMenuItem(value: '#0000FF', child: Text('Blue')),
                        DropdownMenuItem(value: '#FFFF00', child: Text('Yellow')),
                        DropdownMenuItem(value: '#FFA500', child: Text('Orange')),
                        DropdownMenuItem(value: '#800080', child: Text('Purple')),
                      ],
                      onChanged: (val) => setState(() => _routeColor = val!),
                    ),
                    const SizedBox(height: 20),

                    // Stops Selection
                    const Text('Select Stops (In Sequence)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const Text('Tap stops in the order of the route.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(height: 10),
                    Container(
                      height: 200,
                      decoration: BoxDecoration(border: Border.all(color: Colors.grey)),
                      child: ListView.builder(
                        itemCount: _availableStops.length,
                        itemBuilder: (context, index) {
                          final stop = _availableStops[index];
                          final isSelected = _selectedStops.contains(stop);
                          final sequenceIndex = _selectedStops.indexOf(stop) + 1;
                          
                          return ListTile(
                            leading: Checkbox(
                              value: isSelected,
                              onChanged: (_) => _toggleStop(stop),
                            ),
                            title: Text(stop.name),
                            trailing: isSelected 
                                ? CircleAvatar(
                                    radius: 12, 
                                    child: Text('$sequenceIndex', style: const TextStyle(fontSize: 12)),
                                  ) 
                                : null,
                            onTap: () => _toggleStop(stop),
                          );
                        },
                      ),
                    ),
                     const SizedBox(height: 20),

                    // Vehicles Selection
                    const Text('Assign Vehicles (From Master List)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    Container(
                      height: 200,
                      decoration: BoxDecoration(border: Border.all(color: Colors.grey)),
                      child: ListView.builder(
                        itemCount: _availableVehicles.length,
                        itemBuilder: (context, index) {
                          final vehicle = _availableVehicles[index];
                          final isSelected = _selectedVehicles.contains(vehicle);
                          
                          return CheckboxListTile(
                            title: Text(vehicle.label),
                            subtitle: Text('ID: ${vehicle.id}'),
                            value: isSelected,
                            onChanged: (_) => _toggleVehicle(vehicle),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
