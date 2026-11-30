import 'dart:convert';
import 'package:flutter/material.dart';
import '../../globals.dart';
import '../../loading.dart';
import '../../services/auth_storage_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/animated_back_arrow.dart';
import '../../widgets/vehicle_dropdown_picker.dart';
import '../documents/document_screens.dart';
import '../fastag/fastag_screen.dart';
import '../qr/my_qr_screen.dart';
import '../reminder/reminders_screen.dart';
import 'my_vehicles_screen.dart';

class VehicleDetailsScreen extends StatefulWidget {
  final VehicleProfileItem vehicle;

  const VehicleDetailsScreen({
    super.key,
    required this.vehicle,
  });

  @override
  State<VehicleDetailsScreen> createState() => _VehicleDetailsScreenState();
}

class _VehicleDetailsScreenState extends State<VehicleDetailsScreen> {
  bool _isLoading = true;
  bool _hasQr = false;
  String? _qrCode;
  bool _qrActive = false;
  List<VehicleDocument> _documents = [];
  List<Map<String, dynamic>> _reminders = [];

  @override
  void initState() {
    super.initState();
    _loadVehicleDetails();
  }

  String _normReg(String? value) {
    return (value ?? '').replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
  }

  Future<void> _loadVehicleDetails() async {
    setState(() => _isLoading = true);

    final targetId = widget.vehicle.id;
    final targetReg = _normReg(widget.vehicle.regNumber);

    bool hasQr = false;
    String? qrCode;
    bool qrActive = false;
    final List<VehicleDocument> matchedDocs = [];
    final List<Map<String, dynamic>> reminders = [];

    await Future.wait([
      // 1. Fetch QR Tags
      () async {
        try {
          final res = await AuthStorageService.authenticatedGet('/app-qr/tags')
              .timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            final List rawTags = decoded is List
                ? decoded
                : (decoded['data'] ?? decoded['tags'] ?? []);
            for (final item in rawTags) {
              if (item is! Map) continue;
              final tagVehicleId = (item['vehicleId'] ?? item['vehicle']?['id'] ?? '').toString();
              final tagReg = _normReg(
                (item['regNumber'] ?? item['vehicleReg'] ?? item['vehicle']?['regNumber'] ?? item['vehicle']?['reg'] ?? '').toString(),
              );
              if ((targetId.isNotEmpty && tagVehicleId == targetId) ||
                  (targetReg.isNotEmpty && tagReg == targetReg)) {
                hasQr = true;
                qrCode = (item['code'] ?? item['tagId'] ?? '').toString();
                qrActive = item['isActive'] == true ||
                    (item['status']?.toString().toLowerCase() == 'active');
                break;
              }
            }
          }
        } catch (e) {
          debugPrint('VehicleDetails QR fetch error: $e');
        }
      }(),

      // 2. Fetch Documents
      () async {
        try {
          final res = await AuthStorageService.authenticatedGet('/documents')
              .timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            final List rawDocs = decoded is List
                ? decoded
                : (decoded['data'] ?? decoded['documents'] ?? []);
            for (final item in rawDocs) {
              if (item is! Map<String, dynamic>) continue;
              final docVehicleId = (item['vehicleId'] ?? '').toString();
              final docReg = _normReg((item['regNumber'] ?? '').toString());
              if ((targetId.isNotEmpty && docVehicleId == targetId) ||
                  (targetReg.isNotEmpty && docReg == targetReg)) {
                matchedDocs.add(VehicleDocument.fromJson(item));
              }
            }
          }
        } catch (e) {
          debugPrint('VehicleDetails documents fetch error: $e');
        }
      }(),

      // 3. Fetch Reminders
      () async {
        try {
          final res = await AuthStorageService.authenticatedGet('/reminders')
              .timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            final List rawReminders = decoded is List
                ? decoded
                : (decoded['data'] ?? decoded['reminders'] ?? []);
            for (final item in rawReminders) {
              if (item is Map<String, dynamic>) {
                reminders.add(item);
              }
            }
          }
        } catch (e) {
          debugPrint('VehicleDetails reminders fetch error: $e');
        }
      }(),
    ]);

    if (!mounted) return;
    setState(() {
      _hasQr = hasQr;
      _qrCode = qrCode;
      _qrActive = qrActive;
      _documents = matchedDocs;
      _reminders = reminders;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppTheme.isLightNotifier,
      builder: (context, isLight, _) {
        final v = widget.vehicle;
        final bgColor = isLight ? const Color(0xFFF7F9FC) : const Color(0xFF040A18);
        final cardColor = isLight ? Colors.white : const Color(0xFF101726);
        final borderColor = isLight ? const Color(0xFFE2E8F0) : const Color(0xFF1C273C);

        return Scaffold(
          backgroundColor: bgColor,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            centerTitle: true,
            leadingWidth: 56,
            leading: AnimatedBackArrowButton(onTap: () => Navigator.pop(context)),
            title: Text(
              'Vehicle Details',
              style: TextStyle(
                color: isLight ? const Color(0xFF0F172A) : Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: _isLoading
              ? const Center(child: AppLoadingSpinner(size: 36))
              : RefreshIndicator(
                  onRefresh: _loadVehicleDetails,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Selected Vehicle Header Card
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isLight ? AppTheme.primaryBlue : const Color(0xFF00C2FF),
                              width: 1.4,
                            ),
                            boxShadow: isLight ? AppTheme.cardShadow : null,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: isLight
                                      ? const Color(0xFFF1F5F9)
                                      : const Color(0xFF0D1424),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: v.imagePath.isNotEmpty && v.imagePath.startsWith('http')
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(14),
                                        child: Image.network(
                                          v.imagePath,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Icon(
                                            VehicleDropdownPicker.isTwoWheeler(v.name)
                                                ? Icons.two_wheeler_rounded
                                                : Icons.directions_car_rounded,
                                            color: AppTheme.primaryBlue,
                                            size: 32,
                                          ),
                                        ),
                                      )
                                    : Icon(
                                        VehicleDropdownPicker.isTwoWheeler(v.name)
                                            ? Icons.two_wheeler_rounded
                                            : Icons.directions_car_rounded,
                                        color: AppTheme.primaryBlue,
                                        size: 32,
                                      ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            v.name,
                                            style: TextStyle(
                                              color: isLight ? const Color(0xFF0F172A) : Colors.white,
                                              fontSize: 17,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF10B981).withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: const Text(
                                            'Active on Home',
                                            style: TextStyle(
                                              color: Color(0xFF10B981),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      v.regNumber.isNotEmpty ? v.regNumber : Globals.vehicleRegistration,
                                      style: TextStyle(
                                        color: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (v.fuelAndYear.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        v.fuelAndYear,
                                        style: TextStyle(
                                          color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // 2. Quick Status Row (QR & Documents: Green if available, Red if not)
                        Row(
                          children: [
                            Expanded(
                              child: _buildStatusChipCard(
                                title: 'QR Tag',
                                statusText: _hasQr
                                    ? (_qrActive ? 'Generated (Active)' : 'Generated')
                                    : 'Not Generated',
                                isPositive: _hasQr,
                                icon: Icons.qr_code_2_rounded,
                                isLight: isLight,
                                cardColor: cardColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildStatusChipCard(
                                title: 'Documents',
                                statusText: _documents.isNotEmpty
                                    ? '${_documents.length} Uploaded'
                                    : 'Not Uploaded',
                                isPositive: _documents.isNotEmpty,
                                icon: Icons.description_outlined,
                                isLight: isLight,
                                cardColor: cardColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // 3. QR Section
                        _buildSectionCard(
                          title: 'QR Code',
                          icon: Icons.qr_code_rounded,
                          badgeText: _hasQr ? 'Generated' : 'Not Generated',
                          badgePositive: _hasQr,
                          actionLabel: _hasQr ? 'View QR' : 'Generate QR',
                          onAction: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const MyQrScreen()),
                            ).then((_) => _loadVehicleDetails());
                          },
                          isLight: isLight,
                          cardColor: cardColor,
                          borderColor: borderColor,
                          child: _hasQr
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _qrCode?.isNotEmpty == true ? _qrCode! : 'Linked QR Tag',
                                          style: TextStyle(
                                            color: isLight ? const Color(0xFF0F172A) : Colors.white,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _qrActive ? 'Status: Active' : 'Status: Linked',
                                          style: const TextStyle(
                                            color: Color(0xFF10B981),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 22),
                                  ],
                                )
                              : const Text(
                                  'No QR tag generated or linked for this vehicle yet.',
                                  style: TextStyle(color: Color(0xFFEF4444), fontSize: 13),
                                ),
                        ),
                        const SizedBox(height: 14),

                        // 4. Documents Section
                        _buildSectionCard(
                          title: 'Documents (${_documents.length})',
                          icon: Icons.folder_open_rounded,
                          badgeText: _documents.isNotEmpty ? 'Uploaded' : 'Missing',
                          badgePositive: _documents.isNotEmpty,
                          actionLabel: 'Manage',
                          onAction: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const VehicleDocumentsScreen()),
                            ).then((_) => _loadVehicleDetails());
                          },
                          isLight: isLight,
                          cardColor: cardColor,
                          borderColor: borderColor,
                          child: _documents.isEmpty
                              ? const Text(
                                  'No documents uploaded for this vehicle.',
                                  style: TextStyle(color: Color(0xFFEF4444), fontSize: 13),
                                )
                              : Column(
                                  children: _documents.map((doc) {
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  doc.title,
                                                  style: TextStyle(
                                                    color: isLight ? const Color(0xFF0F172A) : Colors.white,
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                if (doc.expiryDate.isNotEmpty)
                                                  Text(
                                                    'Valid till: ${doc.expiryDate}',
                                                    style: TextStyle(
                                                      color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: doc.statusBgColor,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              doc.statusText,
                                              style: TextStyle(
                                                color: doc.statusTextColor,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                        ),
                        const SizedBox(height: 14),

                        // 5. Reminders Section
                        _buildSectionCard(
                          title: 'Reminders (${_reminders.length})',
                          icon: Icons.notifications_active_outlined,
                          actionLabel: 'Open Reminders',
                          onAction: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const RemindersScreen()),
                            ).then((_) => _loadVehicleDetails());
                          },
                          isLight: isLight,
                          cardColor: cardColor,
                          borderColor: borderColor,
                          child: _reminders.isEmpty
                              ? Text(
                                  'No active reminders set.',
                                  style: TextStyle(
                                    color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                    fontSize: 13,
                                  ),
                                )
                              : Column(
                                  children: _reminders.take(4).map((r) {
                                    final title = (r['title'] ?? 'Reminder').toString();
                                    final rawDate = (r['date'] ?? '').toString().split('T').first;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              title,
                                              style: TextStyle(
                                                color: isLight ? const Color(0xFF0F172A) : Colors.white,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          if (rawDate.isNotEmpty)
                                            Text(
                                              rawDate,
                                              style: TextStyle(
                                                color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                                fontSize: 12,
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                        ),
                        const SizedBox(height: 14),

                        // 6. FASTag Section
                        _buildSectionCard(
                          title: 'FASTag',
                          icon: Icons.toll_rounded,
                          actionLabel: 'Open FASTag',
                          onAction: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const FastagScreen()),
                            );
                          },
                          isLight: isLight,
                          cardColor: cardColor,
                          borderColor: borderColor,
                          child: Text(
                            'Manage FASTag account, balance & recharge for ${v.regNumber.isNotEmpty ? v.regNumber : v.name}.',
                            style: TextStyle(
                              color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _buildStatusChipCard({
    required String title,
    required String statusText,
    required bool isPositive,
    required IconData icon,
    required bool isLight,
    required Color cardColor,
  }) {
    final accent = isPositive ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.2),
        boxShadow: isLight ? AppTheme.cardShadow : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: isLight ? const Color(0xFF0F172A) : Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              statusText,
              style: TextStyle(
                color: accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    String? badgeText,
    bool badgePositive = true,
    required String actionLabel,
    required VoidCallback onAction,
    required bool isLight,
    required Color cardColor,
    required Color borderColor,
    required Widget child,
  }) {
    final badgeColor = badgePositive ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: isLight ? AppTheme.cardShadow : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.primaryBlue, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: isLight ? const Color(0xFF0F172A) : Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (badgeText != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            color: badgeColor,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  actionLabel,
                  style: TextStyle(
                    color: AppTheme.primaryBlue,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
