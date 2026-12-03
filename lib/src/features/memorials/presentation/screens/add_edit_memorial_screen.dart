import 'dart:async';
import 'dart:io';
import 'package:uuid/uuid.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';
import 'package:memorialkeeper/src/features/auth/presentation/providers/session_bloc.dart';
import 'package:memorialkeeper/src/services/memorial_photo_service.dart';
import '../../domain/entities/memorial.dart';
import '../providers/memorial_bloc.dart';
import '../widgets/widgets.dart';
import '../l10n/memorial_l10n.dart';

/// Screen for creating or updating a Memorial record.
class AddEditMemorialScreen extends StatefulWidget {
  const AddEditMemorialScreen({
    super.key,
    this.existingMemorial,
  });

  final Memorial? existingMemorial;

  @override
  State<AddEditMemorialScreen> createState() => _AddEditMemorialScreenState();
}

class _AddEditMemorialScreenState extends State<AddEditMemorialScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;

  late TextEditingController _nameController;
  late TextEditingController _arabicNameController;
  late TextEditingController _customRelationController;
  late TextEditingController _birthYearController;
  late TextEditingController _passingYearController;
  late TextEditingController _ageController;
  late TextEditingController _cemeteryNameController;
  late TextEditingController _cemeteryAreaController;
  late TextEditingController _gravePlotController;
  late TextEditingController _notesController;

  String _gender = 'male';
  String _category = 'family';
  String _relationship = 'father';
  bool _isYearOnly = true;

  DateTime? _dateOfBirth;
  DateTime? _dateOfDeath;

  String? _profilePhotoPath;
  String? _gravePhotoPath;
  double? _latitude;
  double? _longitude;
  String _mapStyle = 'streets';

  bool get _isEditing => widget.existingMemorial != null;

  static List<RelationshipOption> get _familyRelationships => [
    (key: 'father', label: relationshipLabel('father')),
    (key: 'mother', label: relationshipLabel('mother')),
    (key: 'grandfather_paternal', label: relationshipLabel('grandfather_paternal')),
    (key: 'grandmother_paternal', label: relationshipLabel('grandmother_paternal')),
    (key: 'grandfather_maternal', label: relationshipLabel('grandfather_maternal')),
    (key: 'grandmother_maternal', label: relationshipLabel('grandmother_maternal')),
    (key: 'spouse', label: relationshipLabel('spouse')),
    (key: 'brother', label: relationshipLabel('brother')),
    (key: 'sister', label: relationshipLabel('sister')),
    (key: 'son', label: relationshipLabel('son')),
    (key: 'daughter', label: relationshipLabel('daughter')),
    (key: 'uncle', label: relationshipLabel('uncle')),
    (key: 'aunt', label: relationshipLabel('aunt')),
  ];

  static List<RelationshipOption> get _othersRelationships => [
    (key: 'friends', label: relationshipLabel('friends')),
    (key: 'teachers', label: relationshipLabel('teachers')),
    (key: 'elders', label: relationshipLabel('elders')),
    (key: 'neighbors', label: relationshipLabel('neighbors')),
    (key: 'colleagues', label: relationshipLabel('colleagues')),
    (key: 'other', label: relationshipLabel('other')),
  ];

  @override
  void initState() {
    super.initState();
    final m = widget.existingMemorial;

    _nameController = TextEditingController(text: m?.fullName ?? '');
    _arabicNameController = TextEditingController(text: m?.arabicName ?? '');
    _customRelationController =
        TextEditingController(text: m?.customRelation ?? '');
    _birthYearController =
        TextEditingController(text: m?.birthYear?.toString() ?? '');
    _passingYearController =
        TextEditingController(text: m?.passingYear?.toString() ?? '');
    _ageController = TextEditingController(text: m?.age?.toString() ?? '');
    _cemeteryNameController =
        TextEditingController(text: m?.cemeteryName ?? '');
    _cemeteryAreaController =
        TextEditingController(text: m?.cemeteryArea ?? '');
    _gravePlotController = TextEditingController(text: m?.gravePlot ?? '');
    _notesController = TextEditingController(text: m?.notesOrDua ?? '');

    if (m != null) {
      _gender = m.gender;
      _category = m.category;
      _relationship = m.relationship;
      _dateOfBirth = m.dateOfBirth;
      _dateOfDeath = m.dateOfDeath;
      _profilePhotoPath = m.profilePhotoPath;
      _gravePhotoPath = m.gravePhotoPath;
      _latitude = m.latitude;
      _longitude = m.longitude;
      _mapStyle = m.mapStyle;
      _isYearOnly = m.dateOfBirth == null && m.dateOfDeath == null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _arabicNameController.dispose();
    _customRelationController.dispose();
    _birthYearController.dispose();
    _passingYearController.dispose();
    _ageController.dispose();
    _cemeteryNameController.dispose();
    _cemeteryAreaController.dispose();
    _gravePlotController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _calculateAge() {
    if (!_isYearOnly) {
      if (_dateOfBirth != null && _dateOfDeath != null) {
        int calculated = _dateOfDeath!.year - _dateOfBirth!.year;
        if (_dateOfDeath!.month < _dateOfBirth!.month ||
            (_dateOfDeath!.month == _dateOfBirth!.month &&
                _dateOfDeath!.day < _dateOfBirth!.day)) {
          calculated--;
        }
        if (calculated >= 0) {
          _ageController.text = calculated.toString();
        }
      }
    }
  }

  Future<void> _pickLocationOnMap() async {
    final result = await showGraveMapPickerSheet(
      context,
      initialLat: _latitude,
      initialLng: _longitude,
      initialQuery: _cemeteryNameController.text.trim().isNotEmpty
          ? _cemeteryNameController.text.trim()
          : _cemeteryAreaController.text.trim(),
      initialLayer: _mapStyle == 'satellite'
          ? MapLayerType.satellite
          : MapLayerType.streets,
    );

    if (result != null && mounted) {
      setState(() {
        _latitude = result.latitude;
        _longitude = result.longitude;
        _mapStyle = result.mapStyle;
        if (_cemeteryNameController.text.trim().isEmpty &&
            result.placeName != null) {
          _cemeteryNameController.text = result.placeName!;
        }
      });
    }
  }

  Future<void> _locateCurrentPosition() async {
    final pos = await LocationService.instance.getCurrentLocation();
    if (pos != null && mounted) {
      setState(() {
        _latitude = pos.latitude;
        _longitude = pos.longitude;
      });
      showGlobalToast(
        message: 'memorial.gps_recorded'.tr(),
        status: 'success',
      );
    }
  }

  Future<void> _pickImage({required bool isGravePhoto}) async {
    final picker = ImagePicker();
    final hasExistingPhoto =
        isGravePhoto ? _gravePhotoPath != null : _profilePhotoPath != null;

    final action = await showPhotoPickerSheet(
      context,
      isGravePhoto: isGravePhoto,
      hasExistingPhoto: hasExistingPhoto,
    );

    if (action == 'remove') {
      setState(() {
        if (isGravePhoto) {
          _gravePhotoPath = null;
        } else {
          _profilePhotoPath = null;
        }
      });
      return;
    }

    if (action == 'camera' || action == 'gallery') {
      final source =
          action == 'camera' ? ImageSource.camera : ImageSource.gallery;
      try {
        final picked = await picker.pickImage(source: source);
        if (picked != null && mounted) {
          final processed = await AppImageCropperScreen.cropAndCompress(
            context,
            imageFile: File(picked.path),
            isCircle: !isGravePhoto,
            title: isGravePhoto
                ? 'memorial.crop_grave_photo'.tr()
                : 'memorial.crop_profile_photo'.tr(),
            aspectRatio: !isGravePhoto ? 1 : null,
          );

          if (processed != null && mounted) {
            setState(() {
              if (isGravePhoto) {
                _gravePhotoPath = processed.path;
              } else {
                _profilePhotoPath = processed.path;
              }
            });
          }
        }
      } catch (e, stack) {
        AppLogger.error('Photo pick failed', error: e, stackTrace: stack);
        showGlobalToast(
          message: 'memorial.photo_pick_failed'.tr(),
          status: 'error',
        );
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);

    try {
      final now = DateTime.now();
      final id = widget.existingMemorial?.id ?? const Uuid().v4();
      final userId = context.read<SessionBloc>().state.userOrNull?.id ??
          FirebaseAuth.instance.currentUser?.uid ??
          'anonymous';

      String? finalProfilePhotoPath = _profilePhotoPath;
      if (finalProfilePhotoPath != null &&
          finalProfilePhotoPath != widget.existingMemorial?.profilePhotoPath &&
          !finalProfilePhotoPath.startsWith('http') &&
          File(finalProfilePhotoPath).existsSync()) {
        final compressedProfile =
            await ImageCompressionService.instance.compressImage(
          File(finalProfilePhotoPath),
          quality: 85,
        );
        final res = await R2StorageService.instance.uploadMemorialPhoto(
          userId: userId,
          memorialId: id,
          file: compressedProfile,
          isGrave: false,
        );
        res.fold(
          (failure) {
            AppLogger.warning(
              'Profile photo R2 upload failed: ${failure.message}',
            );
          },
          (uploaded) {
            if (widget.existingMemorial?.profilePhotoPath != null &&
                widget.existingMemorial!.profilePhotoPath!.startsWith('http') &&
                widget.existingMemorial!.profilePhotoPath !=
                    uploaded.publicUrl) {
              unawaited(
                R2StorageService.instance.deleteObject(
                  widget.existingMemorial!.profilePhotoPath!,
                ),
              );
            }
            finalProfilePhotoPath = uploaded.publicUrl;
          },
        );
        // Not uploaded (signed out or offline): keep a copy in the app's own
        // folder (the temp file may be cleared); sync uploads it later.
        if (MemorialPhotoService.isOnDevice(finalProfilePhotoPath)) {
          finalProfilePhotoPath = await MemorialPhotoService.instance
              .keepOnDevice(compressedProfile);
        }
      } else if (finalProfilePhotoPath == null &&
          widget.existingMemorial?.profilePhotoPath != null &&
          widget.existingMemorial!.profilePhotoPath!.startsWith('http')) {
        unawaited(
          R2StorageService.instance.deleteObject(
            widget.existingMemorial!.profilePhotoPath!,
          ),
        );
      }

      String? finalGravePhotoPath = _gravePhotoPath;
      if (finalGravePhotoPath != null &&
          finalGravePhotoPath != widget.existingMemorial?.gravePhotoPath &&
          !finalGravePhotoPath.startsWith('http') &&
          File(finalGravePhotoPath).existsSync()) {
        final compressedGrave =
            await ImageCompressionService.instance.compressImage(
          File(finalGravePhotoPath),
          quality: 85,
        );
        final res = await R2StorageService.instance.uploadMemorialPhoto(
          userId: userId,
          memorialId: id,
          file: compressedGrave,
          isGrave: true,
        );
        res.fold(
          (failure) {
            AppLogger.warning(
              'Grave photo R2 upload failed: ${failure.message}',
            );
          },
          (uploaded) {
            if (widget.existingMemorial?.gravePhotoPath != null &&
                widget.existingMemorial!.gravePhotoPath!.startsWith('http') &&
                widget.existingMemorial!.gravePhotoPath != uploaded.publicUrl) {
              unawaited(
                R2StorageService.instance.deleteObject(
                  widget.existingMemorial!.gravePhotoPath!,
                ),
              );
            }
            finalGravePhotoPath = uploaded.publicUrl;
          },
        );
        if (MemorialPhotoService.isOnDevice(finalGravePhotoPath)) {
          finalGravePhotoPath = await MemorialPhotoService.instance
              .keepOnDevice(compressedGrave);
        }
      } else if (finalGravePhotoPath == null &&
          widget.existingMemorial?.gravePhotoPath != null &&
          widget.existingMemorial!.gravePhotoPath!.startsWith('http')) {
        unawaited(
          R2StorageService.instance.deleteObject(
            widget.existingMemorial!.gravePhotoPath!,
          ),
        );
      }

      int? bYear = int.tryParse(_birthYearController.text);
      int? pYear = int.tryParse(_passingYearController.text);
      int? ageVal;

      if (!_isYearOnly) {
        if (_dateOfBirth != null) bYear = _dateOfBirth!.year;
        if (_dateOfDeath != null) pYear = _dateOfDeath!.year;
        ageVal = int.tryParse(_ageController.text);
      } else {
        if (bYear != null && pYear != null && pYear >= bYear) {
          ageVal = pYear - bYear;
        }
      }

      final memorial = Memorial(
        id: id,
        fullName: _nameController.text.trim(),
        arabicName: _arabicNameController.text.trim().isEmpty
            ? null
            : _arabicNameController.text.trim(),
        gender: _gender,
        category: _category,
        relationship: _relationship,
        customRelation: _customRelationController.text.trim().isEmpty
            ? null
            : _customRelationController.text.trim(),
        dateOfBirth: _isYearOnly ? null : _dateOfBirth,
        birthYear: bYear,
        dateOfDeath: _isYearOnly ? null : _dateOfDeath,
        passingYear: pYear,
        age: ageVal,
        cemeteryName: _cemeteryNameController.text.trim().isEmpty
            ? null
            : _cemeteryNameController.text.trim(),
        cemeteryArea: _cemeteryAreaController.text.trim().isEmpty
            ? null
            : _cemeteryAreaController.text.trim(),
        gravePlot: _gravePlotController.text.trim().isEmpty
            ? null
            : _gravePlotController.text.trim(),
        latitude: _latitude,
        longitude: _longitude,
        mapStyle: _mapStyle,
        profilePhotoPath: finalProfilePhotoPath,
        gravePhotoPath: finalGravePhotoPath,
        notesOrDua: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        isFavorite: widget.existingMemorial?.isFavorite ?? false,
        syncStatus: widget.existingMemorial != null
            ? 'pending_update'
            : 'pending_create',
        createdAt: widget.existingMemorial?.createdAt ?? now,
        updatedAt: now,
      );

      if (!mounted) return;

      if (_isEditing) {
        context.read<MemorialBloc>().add(UpdateMemorialEvent(memorial));
      } else {
        context.read<MemorialBloc>().add(AddMemorialEvent(memorial));
      }

      showGlobalToast(
        message: _isEditing ? 'memorial.record_updated'.tr() : 'memorial.record_added'.tr(),
        status: 'success',
      );

      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _onDelete() async {
    final confirmed = await showDeleteMemorialSheet(
      context,
      fullName: widget.existingMemorial!.fullName,
    );

    if (confirmed && mounted) {
      final m = widget.existingMemorial!;
      if (m.profilePhotoPath != null) {
        unawaited(R2StorageService.instance.deleteObject(m.profilePhotoPath!));
      }
      if (m.gravePhotoPath != null) {
        unawaited(R2StorageService.instance.deleteObject(m.gravePhotoPath!));
      }
      for (final p in m.memoryPhotoPaths) {
        unawaited(R2StorageService.instance.deleteObject(p));
      }

      context
          .read<MemorialBloc>()
          .add(DeleteMemorialEvent(widget.existingMemorial!.id));
      showGlobalToast(
        message: 'memorial.record_deleted'.tr(namedArgs: {'name': widget.existingMemorial!.fullName}),
        status: 'info',
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final cs = theme.colorScheme;
    final tt = theme.textTheme;

    final currentList =
        _category == 'family' ? _familyRelationships : _othersRelationships;
    final selectedRelationItem = currentList.firstWhere(
      (r) => r.key == _relationship,
      orElse: () => currentList.first,
    );

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Text(
          _isEditing ? 'memorial.edit_title'.tr() : 'memorial.add_title'.tr(),
          style: tt.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: cs.onSurface,
          ),
        ),
        elevation: 0,
        backgroundColor: cs.surface,
        leading: const AppBackButton(),
        actions: [
          if (_isEditing)
            IconButton(
              icon: AppIcon(
                icon: HugeIcons.strokeRoundedDelete02,
                color: cs.error,
              ),
              onPressed: _onDelete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
          children: [
            // 1. Profile Avatar Picker
            MemorialAvatarPicker(
              photoPath: _profilePhotoPath,
              gender: _gender,
              onTap: () => _pickImage(isGravePhoto: false),
            ),
            SizedBox(height: 24.h),

            // 2. Gender Segmented Selector
            Text(
              'memorial.gender'.tr(),
              style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8.h),
            Row(
              children: [
                Expanded(
                  child: _buildChoiceChip(
                    label: 'memorial.male'.tr(),
                    isSelected: _gender == 'male',
                    onTap: () => setState(() => _gender = 'male'),
                    cs: cs,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: _buildChoiceChip(
                    label: 'memorial.female'.tr(),
                    isSelected: _gender == 'female',
                    onTap: () => setState(() => _gender = 'female'),
                    cs: cs,
                  ),
                ),
              ],
            ),
            SizedBox(height: 20.h),

            // 3. Name Fields
            Text(
              'memorial.full_name'.tr(),
              style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8.h),
            TextFormField(
              controller: _nameController,
              decoration: _inputDecoration(
                hint: 'memorial.full_name_hint'.tr(),
                prefixIcon: HugeIcons.strokeRoundedUser,
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'memorial.full_name_required'.tr();
                }
                return null;
              },
            ),
            SizedBox(height: 16.h),

            Text(
              'memorial.alt_name'.tr(),
              style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8.h),
            TextFormField(
              controller: _arabicNameController,
              decoration: _inputDecoration(
                hint: 'memorial.alt_name_hint'.tr(),
                prefixIcon: HugeIcons.strokeRoundedEdit02,
              ),
            ),
            SizedBox(height: 24.h),

            // 4. Category & Relationship
            Text(
              'memorial.category'.tr(),
              style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8.h),
            Row(
              children: [
                Expanded(
                  child: _buildChoiceChip(
                    label: 'memorial.category_family'.tr(),
                    isSelected: _category == 'family',
                    onTap: () {
                      setState(() {
                        _category = 'family';
                        _relationship = 'father';
                      });
                    },
                    cs: cs,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: _buildChoiceChip(
                    label: 'memorial.category_others'.tr(),
                    isSelected: _category == 'others',
                    onTap: () {
                      setState(() {
                        _category = 'others';
                        _relationship = 'friends';
                      });
                    },
                    cs: cs,
                  ),
                ),
              ],
            ),
            SizedBox(height: 16.h),

            Text(
              'memorial.relationship'.tr(),
              style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8.h),
            InkWell(
              onTap: () async {
                final selected = await showRelationshipPickerSheet(
                  context,
                  currentRelationship: _relationship,
                  relationships: currentList,
                );
                if (selected != null) {
                  setState(() => _relationship = selected);
                }
              },
              borderRadius: BorderRadius.circular(14.r),
              child: InputDecorator(
                decoration: _inputDecoration(
                  hint: 'memorial.select_relationship'.tr(),
                  prefixIcon: HugeIcons.strokeRoundedUserGroup,
                ).copyWith(
                  suffixIcon: Padding(
                    padding: EdgeInsets.only(right: 14.w),
                    child: AppIcon(
                      icon: HugeIcons.strokeRoundedArrowDown01,
                      size: 18.sp,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                child: Text(
                  selectedRelationItem.label,
                  style: tt.bodyMedium?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            SizedBox(height: 12.h),

            TextFormField(
              controller: _customRelationController,
              decoration: _inputDecoration(
                hint: _category == 'family'
                    ? 'memorial.custom_title_family_hint'.tr()
                    : 'memorial.custom_title_others_hint'.tr(),
                prefixIcon: HugeIcons.strokeRoundedBookmark01,
              ),
            ),
            SizedBox(height: 24.h),

            // 5. Lifespan & Dates Section (Separated component)
            LifespanDatesSection(
              isYearOnly: _isYearOnly,
              birthYearController: _birthYearController,
              passingYearController: _passingYearController,
              ageController: _ageController,
              dateOfBirth: _dateOfBirth,
              dateOfDeath: _dateOfDeath,
              onToggleYearOnly: (val) => setState(() => _isYearOnly = val),
              onYearChanged: _calculateAge,
              onPickBirthDate: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dateOfBirth ?? DateTime(1950),
                  firstDate: DateTime(1800),
                  lastDate: DateTime.now(),
                );
                if (picked != null) {
                  setState(() {
                    _dateOfBirth = picked;
                    _birthYearController.text = picked.year.toString();
                  });
                  _calculateAge();
                }
              },
              onPickDeathDate: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dateOfDeath ?? DateTime.now(),
                  firstDate: DateTime(1800),
                  lastDate: DateTime.now(),
                );
                if (picked != null) {
                  setState(() {
                    _dateOfDeath = picked;
                    _passingYearController.text = picked.year.toString();
                  });
                  _calculateAge();
                }
              },
              inputDecoration: ({required String hint, dynamic prefixIcon}) =>
                  _inputDecoration(hint: hint, prefixIcon: prefixIcon),
            ),
            SizedBox(height: 24.h),

            // 6. Resting Place & Cemetery Section (Separated component)
            RestingPlaceSection(
              cemeteryNameController: _cemeteryNameController,
              cemeteryAreaController: _cemeteryAreaController,
              gravePlotController: _gravePlotController,
              gravePhotoPath: _gravePhotoPath,
              latitude: _latitude,
              longitude: _longitude,
              onTapPickOnMap: _pickLocationOnMap,
              onTapLocateMe: _locateCurrentPosition,
              onClearLocation: () {
                setState(() {
                  _latitude = null;
                  _longitude = null;
                });
              },
              onTapGravePhoto: () => _pickImage(isGravePhoto: true),
              inputDecoration: ({required String hint, dynamic prefixIcon}) =>
                  _inputDecoration(hint: hint, prefixIcon: prefixIcon),
            ),
            SizedBox(height: 24.h),

            // 7. Special Notes / Dua / Epitaph
            Text(
              'memorial.memory_note'.tr(),
              style: tt.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8.h),
            TextFormField(
              controller: _notesController,
              maxLines: 3,
              decoration: _inputDecoration(
                hint:
                    'memorial.memory_note_hint'.tr(),
              ),
            ),
            SizedBox(height: 32.h),

            // 8. Save Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: cs.primary,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 16.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16.r),
                ),
                elevation: 2,
              ),
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? SizedBox(
                      width: 22.r,
                      height: 22.r,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      _isEditing ? 'memorial.save_changes'.tr() : 'memorial.preserve_record'.tr(),
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
            ),
            SizedBox(height: 40.h),
          ],
        ),
      ),
    );
  }

  Widget _buildChoiceChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required ColorScheme cs,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 12.h),
        decoration: BoxDecoration(
          color: isSelected ? cs.primary : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isSelected
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : cs.onSurface,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              fontSize: 13.sp,
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    dynamic prefixIcon,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        fontSize: 13.sp,
        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
      ),
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
      prefixIcon: prefixIcon != null
          ? Padding(
              padding: EdgeInsets.only(left: 14.w, right: 10.w),
              child: AppIcon(
                icon: prefixIcon,
                size: 20.sp,
                color: cs.onSurfaceVariant,
              ),
            )
          : null,
      prefixIconConstraints: BoxConstraints(minWidth: 44.w, minHeight: 44.h),
      filled: true,
      fillColor: cs.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: cs.primary, width: 1.5),
      ),
    );
  }
}
