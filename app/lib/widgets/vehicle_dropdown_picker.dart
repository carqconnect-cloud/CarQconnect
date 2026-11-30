import 'package:flutter/material.dart';
import '../globals.dart';
import '../screens/trip/trip_service.dart';
import '../theme/app_theme.dart';
import '../services/screen_refresh_service.dart';

/// Shows an anchored dropdown menu of all user vehicles and updates the active selection.
class VehicleDropdownPicker {
  static String activeVehicleId = '';

  static bool isTwoWheeler(String name) {
    final lower = name.toLowerCase();
    return lower.contains('activa') ||
        lower.contains('splendor') ||
        lower.contains('pulsar') ||
        lower.contains('bullet') ||
        lower.contains('classic') ||
        lower.contains('royal enfield') ||
        lower.contains('iqube') ||
        lower.contains('tvs') ||
        lower.contains('jupiter') ||
        lower.contains('access') ||
        lower.contains('apache') ||
        lower.contains('shine') ||
        lower.contains('unicorn') ||
        lower.contains('ather') ||
        lower.contains('ola ') ||
        lower.contains('chetak') ||
        lower.contains('ninja') ||
        lower.contains('bike') ||
        lower.contains('scooter') ||
        lower.contains('scooty') ||
        lower.contains('r15') ||
        lower.contains('mt15') ||
        lower.contains('ktm') ||
        lower.contains('duke') ||
        lower.contains('yamaha') ||
        lower.contains('fz');
  }

  static Future<void> show(
    BuildContext context, {
    required GlobalKey anchorKey,
    String? currentName,
    String? currentReg,
    required void Function(String name, String regNumber) onSelected,
  }) async {
    List<Map<String, dynamic>> vehicles = await TripService.loadCachedUserVehicles();
    if (vehicles.isEmpty) {
      vehicles = await TripService.getUserVehicles();
    } else {
      // Refresh in background for next open
      TripService.getUserVehicles();
    }

    if (vehicles.isEmpty && Globals.vehicleModel.isNotEmpty) {
      vehicles = [
        {
          'name': Globals.vehicleModel,
          'regNumber': Globals.vehicleRegistration,
        },
      ];
    }

    if (!context.mounted) return;

    if (vehicles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No vehicles found. Add a vehicle in My Vehicles.'),
        ),
      );
      return;
    }

    final renderBox = anchorKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    RelativeRect position = const RelativeRect.fromLTRB(20, 140, 20, 0);

    if (renderBox != null && overlay != null) {
      final offset = renderBox.localToGlobal(Offset.zero, ancestor: overlay);
      position = RelativeRect.fromLTRB(
        offset.dx,
        offset.dy + renderBox.size.height + 4,
        overlay.size.width - offset.dx - renderBox.size.width,
        0,
      );
    }

    final isLight = AppTheme.isLightNotifier.value;
    final activeReg = (currentReg?.isNotEmpty == true ? currentReg! : Globals.vehicleRegistration).trim().toLowerCase();
    final activeName = (currentName?.isNotEmpty == true ? currentName! : Globals.vehicleModel).trim().toLowerCase();

    final selected = await showMenu<Map<String, dynamic>>(
      context: context,
      position: position,
      color: isLight ? Colors.white : const Color(0xFF101726),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isLight ? const Color(0xFFE2E8F0) : const Color(0xFF1E2D4A),
        ),
      ),
      constraints: BoxConstraints(
        minWidth: renderBox?.size.width ?? 280,
        maxWidth: renderBox?.size.width ?? 360,
        maxHeight: 320,
      ),
      items: vehicles.map((v) {
        final name = (v['name'] ?? v['model'] ?? 'Vehicle').toString();
        final reg = (v['regNumber'] ?? v['reg'] ?? '').toString();
        final isSelected = (activeReg.isNotEmpty && reg.trim().toLowerCase() == activeReg) ||
            (activeReg.isEmpty && name.trim().toLowerCase() == activeName);

        return PopupMenuItem<Map<String, dynamic>>(
          value: v,
          child: Row(
            children: [
              Icon(
                isTwoWheeler(name)
                    ? Icons.two_wheeler_rounded
                    : Icons.directions_car_rounded,
                size: 18,
                color: isSelected
                    ? AppTheme.primaryBlue
                    : (isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isLight ? const Color(0xFF0F172A) : Colors.white,
                        fontSize: 14,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                    if (reg.isNotEmpty)
                      Text(
                        reg,
                        style: TextStyle(
                          color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: AppTheme.primaryBlue,
                ),
            ],
          ),
        );
      }).toList(),
    );

    if (selected != null) {
      final id = (selected['id'] ?? '').toString();
      final name = (selected['name'] ?? selected['model'] ?? 'Vehicle').toString();
      final reg = (selected['regNumber'] ?? selected['reg'] ?? '').toString();
      activeVehicleId = id;
      Globals.vehicleModel = name;
      Globals.vehicleRegistration = reg;
      ScreenRefreshService.notifyRefreshed();
      onSelected(name, reg);
    }
  }
}
