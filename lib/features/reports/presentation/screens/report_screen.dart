import 'dart:io';
import 'package:baranguard/core/services/sto_tomas_geofence_service.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart' as permissions;
import 'package:baranguard/core/utils/app_error_message.dart';

import '../../services/report_service.dart';
import '../../services/cloudinary_service.dart';
import '../../widgets/full_screen_report_image.dart';
import '../../widgets/report_photo_section.dart';
import '../../widgets/report_category_section.dart';
import '../../widgets/report_purok_subdivision_section.dart';
import '../../widgets/report_description_section.dart';
import '../../widgets/submit_report_button.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../moderation/citizen_reporting_access.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const double _similarReportDistanceMeters = 30.0;
  static const double _distanceTieEpsilonMeters = 0.01;

  final ReportService reportService = ReportService();
  final CloudinaryService cloudinaryService = CloudinaryService();
  final CitizenReportingAccessService moderationService =
      CitizenReportingAccessService();

  final _formKey = GlobalKey<FormState>();
  final descriptionController = TextEditingController();

  LatLng? currentLocation;

  String? selectedCategory;
  String? selectedPurokSubdivision;
  File? selectedImage;

  bool locationLoaded = false;
  bool isSubmitting = false;
  bool _isLoadingLocation = false;
  String? _locationError;
  bool _canRetryLocation = true;
  bool _isLocationServiceDisabled = false;

  @override
  void initState() {
    super.initState();

    descriptionController.addListener(_updateFormState);
    getCurrentLocation();
  }

  @override
  void dispose() {
    descriptionController.removeListener(_updateFormState);
    descriptionController.dispose();
    super.dispose();
  }

  void _updateFormState() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _showLocationPermissionDialog() async {
    if (!mounted) return;

    debugPrint('Showing Location Permission Required dialog');

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Location Permission Required"),
          content: const Text(
            "Location access is disabled. Please enable Location permission in your device settings so BARANGUARD can get your current location.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await permissions.openAppSettings();
              },
              child: const Text("Open Settings"),
            ),
          ],
        );
      },
    );
  }

  Future<void> _retryCurrentLocation() async {
    debugPrint('CURRENT LOCATION RETRY PRESSED');
    await getCurrentLocation(tracePermissionFlow: true);
  }

  Future<void> getCurrentLocation({bool tracePermissionFlow = false}) async {
    if (_isLoadingLocation) {
      if (tracePermissionFlow) {
        debugPrint(
          'Current Location Retry blocked: location is already loading',
        );
      }
      return;
    }

    setState(() {
      _isLoadingLocation = true;
      _locationError = null;
      locationLoaded = false;
      _isLocationServiceDisabled = false;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!mounted) return;
      if (tracePermissionFlow) {
        debugPrint('Location service enabled: $serviceEnabled');
      }

      if (!serviceEnabled) {
        setState(() {
          _isLocationServiceDisabled = true;
          _locationError =
              "Turn on your device location to get your current location.";
          _canRetryLocation = true;
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (!mounted) return;
      if (tracePermissionFlow) {
        debugPrint('Permission before request: $permission');
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Entering deniedForever branch');
        setState(() {
          _locationError =
              "Location permission is permanently denied. Enable it in your device settings.";
          _canRetryLocation = true;
        });
        await _showLocationPermissionDialog();
        return;
      }

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (!mounted) return;
        if (tracePermissionFlow) {
          debugPrint('Permission after request: $permission');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Entering deniedForever branch');
        setState(() {
          _locationError =
              "Location permission is permanently denied. Enable it in your device settings.";
          _canRetryLocation = true;
        });
        await _showLocationPermissionDialog();
        return;
      }

      if (permission == LocationPermission.denied) {
        setState(() {
          _locationError =
              "Location permission was denied. Allow access and try again.";
          _canRetryLocation = true;
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition();

      if (!mounted) return;
      setState(() {
        currentLocation = LatLng(position.latitude, position.longitude);
        locationLoaded = true;
      });
    } catch (e) {
      debugPrint("GPS retrieval error: $e");
      if (mounted) {
        setState(() {
          _locationError =
              "Unable to get your current location. Please try again.";
          _canRetryLocation = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingLocation = false;
        });
      }
    }
  }

  Future<void> submitReport() async {
    if (isSubmitting) {
      return;
    }

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (selectedImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please take an incident photo."),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please select a category."),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (selectedPurokSubdivision == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Please select the Purok or Subdivision of the incident.",
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (currentLocation == null || !locationLoaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Current location is not available yet."),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    try {
      // Check reporting access before any external image upload or quota write.
      final moderation = await moderationService.getCurrentState();
      if (!mounted) return;
      if (moderation?.isActiveAt(DateTime.now()) == true) {
        await showReportingSuspendedDialog(context, moderation!);
        return;
      }

      final geofencedLocation = StoTomasGeofenceService.enableStoTomasGeofence
          ? currentLocation!
          : null;
      await StoTomasGeofenceService.validateCoordinates(
        latitude: (geofencedLocation ?? currentLocation!).latitude,
        longitude: (geofencedLocation ?? currentLocation!).longitude,
        outsideMessage:
            'Reports can only be submitted for locations within Barangay Sto. Tomas.',
      );
      if (!mounted) return;

      final shouldContinue = await _checkForPossibleSimilarReport();
      if (!mounted || !shouldContinue) return;

      // Avoid uploading when today's quota is already exhausted.
      try {
        await reportService.checkDailyQuota();
      } on DailyReportLimitException {
        rethrow;
      } catch (e) {
        throw _ReportSubmissionException(
          appErrorMessage(
            e,
            fallback:
                'Unable to check your daily report limit. Please try again.',
          ),
        );
      }
      if (!mounted) return;

      // Upload only after the moderation and quota prechecks succeed.
      late final String imageUrl;
      try {
        imageUrl = await cloudinaryService.uploadReportImage(selectedImage!);
      } catch (e) {
        debugPrint("Report image upload error: $e");
        throw _ReportSubmissionException(
          appErrorMessage(
            e,
            fallback: "Unable to upload the report photo. Please try again.",
          ),
        );
      }

      // 2. Save the report information to Firestore
      try {
        await reportService.submitReport(
          category: selectedCategory!,
          description: descriptionController.text.trim(),
          purokSubdivision: selectedPurokSubdivision!,
          latitude: (geofencedLocation ?? currentLocation!).latitude,
          longitude: (geofencedLocation ?? currentLocation!).longitude,
          imageUrl: imageUrl,
        );
      } catch (e) {
        debugPrint("Report Firestore submission error: $e");
        if (e is DailyReportLimitException) {
          rethrow;
        }
        if (e is FirebaseException && e.code == 'permission-denied') {
          rethrow;
        }
        throw _ReportSubmissionException(
          appErrorMessage(
            e,
            fallback: "Unable to save your report. Please try again.",
          ),
        );
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Report submitted successfully."),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      if (e is DailyReportLimitException) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text("Daily Report Limit Reached"),
            content: const Text(
              "You have reached the maximum of 5 reports allowed today. "
              "You can submit reports again after 12:00 AM Philippine time.",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("OK"),
              ),
            ],
          ),
        );
        return;
      }

      if (e is FirebaseException && e.code == 'permission-denied') {
        try {
          final moderation = await moderationService.getCurrentState();
          if (!mounted) return;
          if (moderation?.isActiveAt(DateTime.now()) == true) {
            await showReportingSuspendedDialog(context, moderation!);
            return;
          }
        } catch (moderationError) {
          debugPrint("Moderation permission fallback error: $moderationError");
        }
      }

      final message = e is StoTomasGeofenceException
          ? e.message
          : e is _ReportSubmissionException
          ? e.message
          : appErrorMessage(
              e,
              fallback: "Failed to submit report. Please try again.",
            );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );

      debugPrint("Report submission error: $e");
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  Future<bool> _checkForPossibleSimilarReport() async {
    while (mounted) {
      try {
        final similarReport = await _findNearestSimilarReport();
        if (!mounted) return false;
        if (similarReport == null) return true;
        return await _showPossibleSimilarReportWarning(similarReport);
      } on FirebaseException catch (error) {
        debugPrint(
          'Similar report Firestore check failed (${error.code}): '
          '${error.message}',
        );
        if (!mounted) return false;

        if (error.code == 'permission-denied') {
          try {
            final moderation = await moderationService.getCurrentState();
            if (!mounted) return false;
            if (moderation?.isActiveAt(DateTime.now()) == true) {
              await showReportingSuspendedDialog(context, moderation!);
              return false;
            }
          } catch (moderationError) {
            debugPrint(
              'Similar report moderation fallback failed: $moderationError',
            );
          }
          if (!mounted) return false;
          await _showSimilarReportUnavailableDialog(
            'BARANGUARD could not verify access to active reports. '
            'Please try again.',
          );
          return false;
        }

        if (error.code == 'failed-precondition') {
          await _showSimilarReportUnavailableDialog(
            'Similar report checking is temporarily unavailable. '
            'Please try again.',
          );
          return false;
        }

        if (_isTransientFirestoreError(error.code)) {
          final decision = await _showTransientSimilarityFailureDialog();
          if (!mounted) return false;
          if (decision == _SimilarityFailureDecision.retry) continue;
          return decision == _SimilarityFailureDecision.continueSubmission;
        }

        final retry = await _showRetrySimilarityCheckDialog();
        if (!mounted || !retry) return false;
      } catch (error) {
        debugPrint('Similar report check failed: $error');
        if (!mounted) return false;
        final retry = await _showRetrySimilarityCheckDialog();
        if (!mounted || !retry) return false;
      }
    }
    return false;
  }

  Future<_SimilarReportPreview?> _findNearestSimilarReport() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('reports')
        .where('category', isEqualTo: selectedCategory!)
        .where('status', whereIn: const ['Pending', 'In Progress'])
        .get();

    _SimilarReportPreview? nearest;
    for (final document in snapshot.docs) {
      final data = document.data();
      if (data['isRemoved'] == true) continue;

      final latitude = (data['latitude'] as num?)?.toDouble();
      final longitude = (data['longitude'] as num?)?.toDouble();
      if (latitude == null ||
          longitude == null ||
          !latitude.isFinite ||
          !longitude.isFinite ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180) {
        continue;
      }

      final distance = Geolocator.distanceBetween(
        currentLocation!.latitude,
        currentLocation!.longitude,
        latitude,
        longitude,
      );
      if (distance > _similarReportDistanceMeters) continue;

      final createdAtValue = data['createdAt'];
      final createdAt = createdAtValue is Timestamp
          ? createdAtValue.toDate()
          : createdAtValue is DateTime
          ? createdAtValue
          : DateTime.fromMillisecondsSinceEpoch(0);
      final candidate = _SimilarReportPreview(
        reportId: document.id,
        imageUrl: data['imageUrl']?.toString().trim() ?? '',
        category: data['category']?.toString() ?? 'Report',
        status: data['status']?.toString() ?? 'Pending',
        purokSubdivision:
            data['purokSubdivision']?.toString() ?? 'Not specified',
        description: data['description']?.toString() ?? 'No description',
        createdAt: createdAt,
        distanceMeters: distance,
      );

      final distanceDifference = nearest == null
          ? double.infinity
          : candidate.distanceMeters - nearest.distanceMeters;
      if (nearest == null ||
          distanceDifference < -_distanceTieEpsilonMeters ||
          (distanceDifference.abs() <= _distanceTieEpsilonMeters &&
              candidate.createdAt.isAfter(nearest.createdAt)) ||
          (distanceDifference.abs() <= _distanceTieEpsilonMeters &&
              candidate.createdAt.isAtSameMomentAs(nearest.createdAt) &&
              candidate.reportId.compareTo(nearest.reportId) < 0)) {
        nearest = candidate;
      }
    }
    return nearest;
  }

  Future<bool> _showPossibleSimilarReportWarning(
    _SimilarReportPreview report,
  ) async {
    final shouldSubmit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Possible Similar Report Found'),
        content: const SingleChildScrollView(
          child: Text(
            'Another active report with the same category was found near '
            'this location. It may be related to the same issue.\n\n'
            'Do you still want to submit your report?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _showSimilarReportPreview(dialogContext, report),
            child: const Text('View Report'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Submit Anyway'),
          ),
        ],
      ),
    );
    return shouldSubmit == true;
  }

  Future<void> _showSimilarReportPreview(
    BuildContext warningDialogContext,
    _SimilarReportPreview report,
  ) {
    return showDialog<void>(
      context: warningDialogContext,
      builder: (previewContext) => AlertDialog(
        title: const Text('Similar Report'),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (report.imageUrl.isNotEmpty) ...[
                  Semantics(
                    button: true,
                    label: 'Open incident photo full screen',
                    child: GestureDetector(
                      onTap: () => FullScreenReportImage.open(
                        previewContext,
                        report.imageUrl,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.network(
                            report.imageUrl,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, progress) =>
                                progress == null
                                ? child
                                : const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                            errorBuilder: (context, error, stackTrace) =>
                                const Center(
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    size: 44,
                                    color: Colors.grey,
                                  ),
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.standard),
                ],
                _SimilarReportDetail(label: 'Category', value: report.category),
                _SimilarReportDetail(label: 'Status', value: report.status),
                _SimilarReportDetail(
                  label: 'Purok / Subdivision',
                  value: report.purokSubdivision,
                ),
                _SimilarReportDetail(
                  label: 'Description',
                  value: report.description,
                ),
                _SimilarReportDetail(
                  label: 'Reported',
                  value: _formatSimilarReportDateTime(report.createdAt),
                ),
                _SimilarReportDetail(
                  label: 'Approximate Distance',
                  value: '${report.distanceMeters.round()} m away',
                  isLast: true,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(previewContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<_SimilarityFailureDecision?> _showTransientSimilarityFailureDialog() {
    return showDialog<_SimilarityFailureDecision>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unable to Check Similar Reports'),
        content: const Text(
          'BARANGUARD could not check for similar nearby reports. '
          'You can retry or continue with the normal submission.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _SimilarityFailureDecision.retry),
            child: const Text('Retry'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              _SimilarityFailureDecision.continueSubmission,
            ),
            child: const Text('Continue Submission'),
          ),
        ],
      ),
    );
  }

  Future<bool> _showRetrySimilarityCheckDialog() async {
    final retry = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unable to Check Similar Reports'),
        content: const Text(
          'Similar report checking is temporarily unavailable. '
          'Please try again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
    return retry == true;
  }

  Future<void> _showSimilarReportUnavailableDialog(String message) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unable to Check Similar Reports'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  bool _isTransientFirestoreError(String code) {
    return code == 'unavailable' ||
        code == 'deadline-exceeded' ||
        code == 'cancelled' ||
        code == 'resource-exhausted';
  }

  String _formatSimilarReportDateTime(DateTime value) {
    final local = value.toLocal();
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'AM' : 'PM';
    return '${months[local.month - 1]} ${local.day}, ${local.year} - '
        '$hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final bool canSubmit = !isSubmitting;

    return Scaffold(
      appBar: AppBar(title: const Text("Report Incident")),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.standard,
            AppSpacing.large,
            AppSpacing.standard,
            AppSpacing.xLarge,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Create a Report",
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    const SizedBox(height: AppSpacing.xSmall),
                    Text(
                      "Provide clear incident details to help your barangay respond.",
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.secondaryText,
                      ),
                    ),

                    const SizedBox(height: AppSpacing.standard),

                    Card(
                      color: AppColors.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.standard),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: AppSpacing.medium),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "What can I report?",
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          color: AppColors.primaryDark,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: AppSpacing.xSmall),
                                  Text(
                                    "BARANGUARD is for environmental sanitation and community safety concerns within Barangay Sto. Tomas. For emergencies requiring immediate assistance, contact the appropriate emergency service.",
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.secondaryText,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: AppSpacing.large),

                    Text(
                      "Incident Information",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    ReportCategorySection(
                      selectedCategory: selectedCategory,
                      onChanged: (value) {
                        setState(() {
                          selectedCategory = value;
                        });
                      },
                    ),

                    const SizedBox(height: AppSpacing.standard),

                    ReportDescriptionSection(controller: descriptionController),

                    const SizedBox(height: AppSpacing.large),

                    Text(
                      "Incident Area",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    ReportPurokSubdivisionSection(
                      selectedValue: selectedPurokSubdivision,
                      onChanged: (value) {
                        setState(() {
                          selectedPurokSubdivision = value;
                        });
                      },
                    ),

                    const SizedBox(height: AppSpacing.large),

                    Text(
                      "Incident Photo",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    ReportPhotoSection(
                      onImageSelected: (image) {
                        setState(() {
                          selectedImage = image;
                        });
                      },
                    ),

                    const SizedBox(height: AppSpacing.large),

                    Text(
                      "Current Location",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(
                              Icons.location_on,
                              color: AppColors.primary,
                            ),
                            title: Text(
                              _isLocationServiceDisabled
                                  ? "Location is turned off"
                                  : "Current Location",
                            ),
                            subtitle: Text(
                              locationLoaded
                                  ? "GPS Ready"
                                  : _locationError ??
                                        (_isLoadingLocation
                                            ? "Getting GPS location..."
                                            : "Location is not available."),
                            ),
                            trailing: _isLoadingLocation
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : null,
                          ),
                          if (_locationError != null && _canRetryLocation)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.standard,
                                0,
                                AppSpacing.standard,
                                AppSpacing.medium,
                              ),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: AppSpacing.small,
                                  runSpacing: AppSpacing.small,
                                  children: [
                                    TextButton(
                                      onPressed: _isLoadingLocation
                                          ? null
                                          : _retryCurrentLocation,
                                      child: const Text("Retry"),
                                    ),
                                    if (_isLocationServiceDisabled)
                                      TextButton.icon(
                                        onPressed: () async {
                                          await Geolocator.openLocationSettings();
                                        },
                                        icon: const Icon(
                                          Icons.settings_outlined,
                                        ),
                                        label: const Text(
                                          "Open Location Settings",
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.xLarge),

                    SubmitReportButton(
                      enabled: canSubmit,
                      onPressed: submitReport,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportSubmissionException implements Exception {
  final String message;

  const _ReportSubmissionException(this.message);
}

enum _SimilarityFailureDecision { retry, continueSubmission }

class _SimilarReportPreview {
  const _SimilarReportPreview({
    required this.reportId,
    required this.imageUrl,
    required this.category,
    required this.status,
    required this.purokSubdivision,
    required this.description,
    required this.createdAt,
    required this.distanceMeters,
  });

  final String reportId;
  final String imageUrl;
  final String category;
  final String status;
  final String purokSubdivision;
  final String description;
  final DateTime createdAt;
  final double distanceMeters;
}

class _SimilarReportDetail extends StatelessWidget {
  const _SimilarReportDetail({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : AppSpacing.standard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.xSmall),
          Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}
