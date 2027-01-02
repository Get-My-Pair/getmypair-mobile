import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/bgtheme.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/chevron_screen_back_button.dart';
import '../../../../core/widgets/app_feedback_alert.dart';
import '../../../../core/widgets/floating_gradient_bottom_nav.dart';
import '../../../../injection_container.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../auth/presentation/pages/mobile_otp_page.dart';
import '../../domain/entities/user_profile.dart';
import '../bloc/profile_bloc.dart';
import '../bloc/profile_event.dart';
import '../bloc/profile_state.dart';
import '../profile_screen_system_ui.dart';

class EditProfilePage extends StatefulWidget {
  final UserProfile profile;
  final String accessToken;

  const EditProfilePage({
    super.key,
    required this.profile,
    required this.accessToken,
  });

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final TextEditingController _nameController;
  late final TextEditingController _nickNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _usSizeController;
  late final TextEditingController _ukSizeController;
  late final TextEditingController _euroSizeController;
  late final TextEditingController _abnormalityController;
  bool _isPickingImage = false;
  bool _pendingFamilyDelete = false;

  static String _prefsKey(String userId, String field) =>
      'profile_extra_${userId}_$field';

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _nameController = TextEditingController(text: profile.activeDisplayName);
    _nickNameController = TextEditingController(
      text: _deriveNickname(profile.activeDisplayName),
    );
    _phoneController = TextEditingController(
      text: profile.isSelfActive ? profile.phone : '',
    );
    _usSizeController = TextEditingController(text: '10');
    _ukSizeController = TextEditingController(text: '09');
    _euroSizeController = TextEditingController(text: '41');
    _abnormalityController = TextEditingController(text: 'Wide Foot');
    _loadLocalExtras();
  }

  Future<void> _loadLocalExtras() async {
    final prefs = sl.isRegistered<SharedPreferences>()
        ? sl<SharedPreferences>()
        : await SharedPreferences.getInstance();
    final id = _extrasId(widget.profile);
    if (!mounted) return;
    setState(() {
      _nickNameController.text =
          prefs.getString(_prefsKey(id, 'nickname')) ??
              _nickNameController.text;
      _usSizeController.text =
          prefs.getString(_prefsKey(id, 'us')) ?? _usSizeController.text;
      _ukSizeController.text =
          prefs.getString(_prefsKey(id, 'uk')) ?? _ukSizeController.text;
      _euroSizeController.text =
          prefs.getString(_prefsKey(id, 'euro')) ?? _euroSizeController.text;
      _abnormalityController.text =
          prefs.getString(_prefsKey(id, 'abnormality')) ??
              _abnormalityController.text;
    });
  }

  Future<void> _persistLocalExtras() async {
    final prefs = sl.isRegistered<SharedPreferences>()
        ? sl<SharedPreferences>()
        : await SharedPreferences.getInstance();
    final id = _extrasId(widget.profile);
    await prefs.setString(
      _prefsKey(id, 'nickname'),
      _nickNameController.text.trim(),
    );
    await prefs.setString(_prefsKey(id, 'us'), _usSizeController.text.trim());
    await prefs.setString(_prefsKey(id, 'uk'), _ukSizeController.text.trim());
    await prefs.setString(
      _prefsKey(id, 'euro'),
      _euroSizeController.text.trim(),
    );
    await prefs.setString(
      _prefsKey(id, 'abnormality'),
      _abnormalityController.text.trim(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nickNameController.dispose();
    _phoneController.dispose();
    _usSizeController.dispose();
    _ukSizeController.dispose();
    _euroSizeController.dispose();
    _abnormalityController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadImage() async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _handleImagePick(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(ctx);
                _handleImagePick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Cancel'),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleImagePick(ImageSource source) async {
    try {
      setState(() => _isPickingImage = true);
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 90,
      );
      if (picked == null) return;

      final file = File(picked.path);
      final originalBytes = await file.readAsBytes();
      if (!mounted) return;

      Uint8List? croppedBytes;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final controller = CropController();
          final cropHeight = (MediaQuery.sizeOf(ctx).height * 0.5).clamp(
            280.0,
            400.0,
          );
          return AlertDialog(
            title: const Text('Crop image'),
            content: SizedBox(
              width: double.maxFinite,
              height: cropHeight,
              child: Crop(
                image: originalBytes,
                controller: controller,
                onCropped: (result) {
                  if (result is CropSuccess) {
                    croppedBytes = result.croppedImage;
                    Navigator.of(ctx).pop();
                  }
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => controller.crop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                ),
                child: const Text('Crop'),
              ),
            ],
          );
        },
      );

      final bytes = croppedBytes ?? originalBytes;
      final fileName = file.path.split('/').last;

      if (!mounted) return;
      context.read<ProfileBloc>().add(
        ProfileImageUploadRequested(
          accessToken: widget.accessToken,
          imageBytes: bytes,
          fileName: fileName,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  String _extrasId(UserProfile profile) =>
      profile.isSelfActive ? profile.id : profile.activeProfileId;

  void _bindFieldsFrom(UserProfile profile) {
    _nameController.text = profile.activeDisplayName;
    if (_nickNameController.text.trim().isEmpty) {
      _nickNameController.text = _deriveNickname(profile.activeDisplayName);
    }
    if (profile.isSelfActive) {
      _phoneController.text = profile.phone;
    } else {
      _phoneController.text = '';
    }
  }

  UserProfile _liveProfile() {
    final state = context.read<ProfileBloc>().state;
    if (state is ProfileLoaded) return state.profile;
    if (state is ProfileUpdating) return state.profile;
    if (state is ProfileImageUploading) return state.profile;
    if (state is AddressActionLoading) return state.profile;
    if (state is ProfileSwitching) return state.profile;
    if (state is ProfileError && state.profile != null) return state.profile!;
    return widget.profile;
  }

  String _deriveNickname(String fullName) {
    final cleaned = fullName.trim();
    if (cleaned.isEmpty) return '';
    final parts = cleaned.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first;
    return parts.first;
  }

  /// Vertical space needed by the form at [scale], mirroring clamps in [build].
  /// Kept slightly conservative vs strict math so web / platform font metrics do not overflow.
  double _estimateEditProfileColumnHeight(double scale) {
    double sx(double v, double lo, double hi) => (v * scale).clamp(lo, hi);

    // Matches [_buildLabel] (Montserrat) — use >1.2 so estimate ≥ rendered line height on web.
    double labelLineHeight() => sx(16, 12, 16) * 1.34;

    // Matches [_profileField] fixed glass shell height.
    double fieldBlockHeight(int index) => sx(48, 40, 48);

    var h = 0.0;
    h += sx(100, 72, 100);
    h += sx(20, 10, 22);

    final labelToField = sx(6, 3, 6);
    final betweenGroups = sx(20, 10, 20);
    final afterPassword = sx(18, 10, 20);

    for (var i = 0; i < 3; i++) {
      h += labelLineHeight();
      h += labelToField;
      h += fieldBlockHeight(i);
      h += i < 2 ? betweenGroups : afterPassword;
    }

    h += labelLineHeight();
    h += sx(8, 4, 8);
    h += sx(12, 10, 12) * 1.3;
    h += sx(20, 8, 16);
    h += labelLineHeight();
    h += sx(6, 3, 6);
    h += sx(14, 11, 14) * 1.34;
    h += sx(12, 8, 16);
    h += sx(50, 44, 52);

    return h;
  }

  Future<void> _saveChanges() async {
    FocusScope.of(context).unfocus();
    final name = _nameController.text.trim();
    final nick = _nickNameController.text.trim();
    final phone = _phoneController.text.trim();
    if (name.isEmpty) {
      await showAppFeedbackAlert(
        context,
        message: 'Please enter your full name.',
        type: AppFeedbackType.warning,
      );
      return;
    }
    if (!RegExp(r'^[a-zA-Z\s]+$').hasMatch(name)) {
      await showAppFeedbackAlert(
        context,
        message: 'Name can contain only letters and spaces.',
        type: AppFeedbackType.warning,
      );
      return;
    }
    if (nick.isNotEmpty && !RegExp(r'^[a-zA-Z\s]+$').hasMatch(nick)) {
      await showAppFeedbackAlert(
        context,
        message: 'Nick name can contain only letters and spaces.',
        type: AppFeedbackType.warning,
      );
      return;
    }
    if (phone.isNotEmpty && phone.replaceAll(RegExp(r'[^0-9]'), '').length < 10) {
      await showAppFeedbackAlert(
        context,
        message: 'Please enter a valid phone number.',
        type: AppFeedbackType.warning,
      );
      return;
    }

    final profile = _liveProfile();
    final member = profile.activeFamilyMember;
    final currentName = member?.name.trim() ?? profile.name.trim();
    final nameChanged = name != currentName;

    await _persistLocalExtras();
    if (!mounted) return;

    if (!nameChanged) {
      await showAppFeedbackAlert(
        context,
        message: 'Profile details saved.',
        type: AppFeedbackType.success,
      );
      return;
    }

    if (member != null) {
      context.read<ProfileBloc>().add(
            FamilyMemberUpdateRequested(
              accessToken: widget.accessToken,
              memberId: member.id,
              name: name,
              relation: member.relation,
            ),
          );
      return;
    }

    context.read<ProfileBloc>().add(
          ProfileUpdateRequested(
            accessToken: widget.accessToken,
            name: nameChanged ? name : null,
          ),
        );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0B3A4A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Delete Account',
          style: GoogleFonts.boldonse(color: Colors.white, fontSize: 18),
        ),
        content: Text(
          'This permanently deletes your GetMyPair account, family profiles, '
          'and related data. This cannot be undone.',
          style: GoogleFonts.montserrat(
            color: Colors.white70,
            fontSize: 15,
            height: 1.35,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.montserrat(color: Colors.white70),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Delete',
              style: GoogleFonts.montserrat(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<AuthBloc>().add(const AuthDeleteAccount());
  }

  Future<void> _confirmDeleteFamilyProfile(UserProfile profile) async {
    final member = profile.activeFamilyMember;
    if (member == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0B3A4A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Delete profile',
          style: GoogleFonts.boldonse(color: Colors.white, fontSize: 18),
        ),
        content: Text(
          'Remove ${member.name} from your family profiles? This cannot be undone.',
          style: GoogleFonts.montserrat(
            color: Colors.white70,
            fontSize: 15,
            height: 1.35,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.montserrat(color: Colors.white70),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Delete',
              style: GoogleFonts.montserrat(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _pendingFamilyDelete = true);
    context.read<ProfileBloc>().add(
          FamilyMemberDeleteRequested(
            accessToken: widget.accessToken,
            memberId: member.id,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthUnauthenticated) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const MobileOTPPage()),
            (route) => false,
          );
        } else if (state is AuthError &&
            (ModalRoute.of(context)?.isCurrent ?? false)) {
          showAppFeedbackAlert(
            context,
            message: state.message,
            type: AppFeedbackType.failure,
          );
        }
      },
      child: BlocConsumer<ProfileBloc, ProfileState>(
      listenWhen: (previous, current) {
        if (current is ProfileError) return true;
        if (current is ProfileFamilyMemberDeleted) return true;
        if (previous is ProfileUpdating && current is ProfileLoaded) {
          return !_pendingFamilyDelete;
        }
        if (previous is ProfileImageUploading && current is ProfileLoaded) {
          return !_pendingFamilyDelete;
        }
        return false;
      },
      listener: (context, state) async {
        if (state is ProfileError) {
          _pendingFamilyDelete = false;
          await showAppFeedbackAlert(
            context,
            message: state.message,
            type: AppFeedbackType.failure,
          );
          return;
        }
        if (state is ProfileFamilyMemberDeleted) {
          _pendingFamilyDelete = false;
          await showAppFeedbackAlert(
            context,
            message:
                '${state.deletedMemberName} was removed from your family profiles.',
            type: AppFeedbackType.success,
          );
          if (!mounted) return;
          Navigator.of(context).pop();
          return;
        }
        if (state is ProfileLoaded) {
          _bindFieldsFrom(state.profile);
          await showAppFeedbackAlert(
            context,
            message: 'Your profile has been updated.',
            type: AppFeedbackType.success,
          );
        }
      },
      builder: (context, state) {
        final isLoading = state is ProfileUpdating ||
            state is ProfileImageUploading ||
            state is AddressActionLoading;
        final profile = (state is ProfileLoaded)
            ? state.profile
            : (state is ProfileFamilyMemberDeleted)
            ? state.profile
            : (state is ProfileUpdating)
            ? state.profile
            : (state is ProfileImageUploading)
            ? state.profile
            : (state is AddressActionLoading)
            ? state.profile
            : widget.profile;

        final avatarUrl = profile.activeProfileImage;
        final avatarImage =
            avatarUrl != null && avatarUrl.isNotEmpty
            ? NetworkImage(avatarUrl)
            : null;
        final editingFamily = !profile.isSelfActive;

        final statusTop = MediaQuery.paddingOf(context).top;
        final size = MediaQuery.sizeOf(context);
        final deviceTextScale = MediaQuery.textScalerOf(context).scale(1.0);
        final shortestSide = size.shortestSide;
        final widthScale = (size.width / 390.0).clamp(0.82, 1.04);
        final heightScale = (size.height / 844.0).clamp(0.54, 1.0);
        final textScaleTightness = (1.06 / deviceTextScale).clamp(0.82, 1.04);
        final deviceClassScale = shortestSide < 360
            ? 0.90
            : shortestSide > 430
            ? 1.04
            : 1.0;
        final heightComfortScale = size.height < 760
            ? 0.92
            : size.height > 900
            ? 1.05
            : 1.0;
        final layoutScale = (widthScale < heightScale ? widthScale : heightScale) *
            textScaleTightness *
            deviceClassScale *
            heightComfortScale;
        final uiScale = layoutScale.clamp(0.50, 1.08);

        final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: kProfileGradientHeaderSystemUi,
          child: Scaffold(
            extendBody: true,
            // Keep the layout geometry stable when the keyboard appears.
            // Without this, the body shrinks, LayoutBuilder re-runs with a
            // tiny maxHeight, the fit-to-screen scale collapses to its floor
            // and the form overflows / renders as a blank/white area.
            resizeToAvoidBottomInset: false,
            body: SafeArea(
              top: false,
              // Let the bottom-nav widget own the bottom inset, otherwise we can
              // end up double-padding and the header/card spacing feels off.
              bottom: false,
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(20),
                        ),
                        image: const DecorationImage(
                          image: AssetImage(BgTheme.backgroundImageAsset),
                          fit: BoxFit.cover,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFABABAB),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                            spreadRadius: 0,
                          ),
                        ],
                      ),
                      // Shrink spacing and control sizes until the column fits (see
                      // [_estimateEditProfileColumnHeight]). Wrapped in a
                      // SingleChildScrollView so the focused field auto-scrolls
                      // above the keyboard (and very short devices can scroll).
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          var contentScale = uiScale.clamp(0.48, 1.08);
                          for (var i = 0; i < 22; i++) {
                            final padTop =
                                statusTop + (30 * contentScale).clamp(14.0, 30.0);
                            final padBottom =
                                (6 * contentScale).clamp(0.0, 6.0);
                            final innerH =
                                constraints.maxHeight - padTop - padBottom;
                            if (innerH <= 80) break;
                            final need =
                                _estimateEditProfileColumnHeight(contentScale);
                            if (need <= innerH - 4) break;
                            contentScale *= (innerH / need) * 0.994;
                            if (contentScale < 0.40) {
                              contentScale = 0.40;
                              break;
                            }
                          }
                          contentScale = contentScale.clamp(0.40, uiScale);

                          final padTop =
                              statusTop + (30 * contentScale).clamp(14.0, 30.0);
                          const padBottom = 0.0;
                          final labelToFieldSpace =
                              (6 * contentScale).clamp(3.0, 6.0);
                          final fieldGroupSpace =
                              (20 * contentScale).clamp(10.0, 20.0);

                          return SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: EdgeInsets.fromLTRB(
                              (18 * contentScale).clamp(12.0, 18.0),
                              padTop,
                              (18 * contentScale).clamp(12.0, 18.0),
                              padBottom + keyboardInset,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildHeader(
                                  profile,
                                  avatarImage,
                                  isLoading,
                                  state,
                                  contentScale,
                                ),
                                SizedBox(
                                  height: (20 * contentScale).clamp(10.0, 22.0),
                                ),
                                _buildLabel('Full Name', contentScale),
                                SizedBox(
                                  height: labelToFieldSpace,
                                ),
                                _profileField(
                                  controller: _nameController,
                                  scale: contentScale,
                                ),
                                SizedBox(
                                  height: fieldGroupSpace,
                                ),
                                _buildLabel('Nick Name', contentScale),
                                SizedBox(
                                  height: labelToFieldSpace,
                                ),
                                _profileField(
                                  controller: _nickNameController,
                                  scale: contentScale,
                                ),
                                SizedBox(
                                  height: fieldGroupSpace,
                                ),
                                _buildLabel('Phone Number', contentScale),
                                SizedBox(
                                  height: labelToFieldSpace,
                                ),
                                _profileField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  scale: contentScale,
                                  readOnly: editingFamily,
                                  hint: editingFamily
                                      ? 'Saved on My Profile'
                                      : null,
                                ),
                                SizedBox(
                                  height:
                                      (18 * contentScale).clamp(12.0, 20.0),
                                ),
                                _buildLabel('Foot Size Chart', contentScale),
                                SizedBox(
                                  height: (8 * contentScale).clamp(6.0, 8.0),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _profileField(
                                        controller: _usSizeController,
                                        keyboardType: TextInputType.text,
                                        scale: contentScale,
                                        hint: 'US',
                                      ),
                                    ),
                                    SizedBox(
                                      width: (10 * contentScale).clamp(8.0, 12.0),
                                    ),
                                    Expanded(
                                      child: _profileField(
                                        controller: _ukSizeController,
                                        keyboardType: TextInputType.text,
                                        scale: contentScale,
                                        hint: 'UK',
                                      ),
                                    ),
                                    SizedBox(
                                      width: (10 * contentScale).clamp(8.0, 12.0),
                                    ),
                                    Expanded(
                                      child: _profileField(
                                        controller: _euroSizeController,
                                        keyboardType: TextInputType.text,
                                        scale: contentScale,
                                        hint: 'EURO',
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(
                                  height: (20 * contentScale).clamp(12.0, 16.0),
                                ),
                                _buildLabel('Foot Abnormality', contentScale),
                                SizedBox(
                                  height: (6 * contentScale).clamp(4.0, 6.0),
                                ),
                                _profileField(
                                  controller: _abnormalityController,
                                  scale: contentScale,
                                  hint: 'e.g. Wide Foot',
                                ),
                                SizedBox(
                                  height: (12 * contentScale).clamp(8.0, 16.0),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: _buildSaveChangesButton(
                                    scale: contentScale,
                                    isBusy: isLoading,
                                  ),
                                ),
                                SizedBox(
                                  height: (18 * contentScale).clamp(12.0, 22.0),
                                ),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton(
                                    onPressed: isLoading
                                        ? null
                                        : editingFamily
                                            ? () => _confirmDeleteFamilyProfile(
                                                  profile,
                                                )
                                            : _confirmDeleteAccount,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFFFF6B6B),
                                      side: const BorderSide(
                                        color: Color(0xFFFF6B6B),
                                        width: 1.2,
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        vertical: (14 * contentScale)
                                            .clamp(12.0, 16.0),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(100),
                                      ),
                                    ),
                                    child: Text(
                                      editingFamily
                                          ? 'Delete profile'
                                          : 'Delete account',
                                      style: GoogleFonts.montserrat(
                                        fontSize: (15 * contentScale)
                                            .clamp(13.0, 15.0),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const DashboardLinkedBottomNav(selectedTabIndex: 2),
                ],
              ),
            ),
          ),
        );
      },
    ),
    );
  }

  Widget _buildHeader(
    UserProfile profile,
    ImageProvider<Object>? avatarImage,
    bool isLoading,
    ProfileState state,
    double scale,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const ChevronScreenBackButton(iconColor: Color(0xFFDFE7E9)),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            profile.isSelfActive
                ? 'Edit Profile'
                : 'Edit ${familyRelationLabel(profile.activeFamilyMember?.relation ?? '')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            style: GoogleFonts.boldonse(
              color: const Color(0xFFDFE7E9),
              fontSize: (22 * scale).clamp(16.0, 22.0),
              fontWeight: FontWeight.w400,
              height: 1,
            ),
          ),
        ),
        SizedBox(
          width: (102 * scale).clamp(72.0, 102.0),
          height: (100 * scale).clamp(72.0, 100.0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: (6 * scale).clamp(3.0, 6.0),
                right: 0,
                child: CircleAvatar(
                  key: ValueKey(
                    profile.activeProfileImage ?? profile.activeProfileId,
                  ),
                  radius: (35.0 * scale).clamp(24.0, 35.0),
                  backgroundColor: const Color(0x33FFFFFF),
                  backgroundImage: avatarImage,
                  child: avatarImage == null
                      ? Text(
                          profile.activeDisplayName.isNotEmpty
                              ? profile.activeDisplayName[0].toUpperCase()
                              : 'U',
                          style: GoogleFonts.boldonse(
                            fontSize: (18 * scale).clamp(12.0, 18.0),
                            color: Colors.white,
                            fontWeight: FontWeight.w400,
                          ),
                        )
                      : null,
                ),
              ),
              if (state is ProfileImageUploading || _isPickingImage)
                const Positioned(
                  top: 8,
                  right: 0,
                  child: SizedBox(
                    width: 79,
                    height: 79,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.overlayOnGradient,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 1,
                top: 40,
                child: InkWell(
                  onTap: isLoading ? null : _pickAndUploadImage,
                  borderRadius: BorderRadius.circular(28),
                  child: Container(
                    height: (48 * scale).clamp(34.0, 48.0),
                    width: (48 * scale).clamp(34.0, 48.0),
                    decoration: const BoxDecoration(
                      color: Color(0xCC0E8EA4),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.camera_alt_outlined,
                      color: Colors.white,
                      size: (20 * scale).clamp(13.0, 20.0),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLabel(String text, double scale) {
    return Text(
      text,
      style: GoogleFonts.montserrat(
        fontSize: (16 * scale).clamp(14.0, 16.0),
        fontWeight: FontWeight.w400,
        color: Colors.white,
      ),
    );
  }

  Widget _glassFieldShell({
    required double scale,
    required bool readOnly,
    required Widget child,
  }) {
    final radius = BorderRadius.circular(100);
    final fieldHeight = (48 * scale).clamp(44.0, 48.0);
    final glassTint = readOnly
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.white.withValues(alpha: 0.08);

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          height: fieldHeight,
          decoration: BoxDecoration(
            color: glassTint,
            borderRadius: radius,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.22),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }

  InputDecoration _glassInputDecoration({
    required double scale,
    Widget? suffixIcon,
  }) {
    final radius = BorderRadius.circular(100);
    final hPad = (16 * scale).clamp(12.0, 16.0);
    final fieldHeight = (48 * scale).clamp(44.0, 48.0);
    final fontSize = (16 * scale).clamp(12.0, 16.0);
    final vPad = ((fieldHeight - fontSize) / 2).clamp(10.0, 14.0);

    return InputDecoration(
      filled: true,
      fillColor: Colors.transparent,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      suffixIcon: suffixIcon,
      suffixIconConstraints: BoxConstraints(
        minHeight: fieldHeight,
        minWidth: (44 * scale).clamp(36.0, 44.0),
      ),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: Colors.white.withValues(alpha: 0.42),
          width: 1,
        ),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _profileField({
    Key? formFieldKey,
    required TextEditingController controller,
    bool readOnly = false,
    bool obscureText = false,
    String obscuringCharacter = '•',
    Widget? suffix,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    bool enableInteractiveSelection = true,
    double scale = 1.0,
    String? hint,
  }) {
    final fontSize = (16 * scale).clamp(14.0, 16.0);

    return _glassFieldShell(
      scale: scale,
      readOnly: readOnly,
      child: TextFormField(
        key: formFieldKey,
        controller: controller,
        readOnly: readOnly,
        obscureText: obscureText,
        obscuringCharacter: obscuringCharacter,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        enableInteractiveSelection: enableInteractiveSelection,
        maxLines: 1,
        textAlignVertical: TextAlignVertical.center,
        style: GoogleFonts.montserrat(
          fontSize: fontSize,
          fontWeight: FontWeight.w400,
          color: const Color(0xF2FFFFFF),
        ),
        decoration: _glassInputDecoration(scale: scale, suffixIcon: suffix)
            .copyWith(
          hintText: hint,
          hintStyle: GoogleFonts.montserrat(
            fontSize: fontSize,
            color: Colors.white.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }

  /// Same visual language as [ArticleCreatePage] primary actions (white pill, cyan border, Boldonse).
  Widget _buildSaveChangesButton({
    required double scale,
    required bool isBusy,
  }) {
    const teal = Color(0xFF12899B);
    const cyanBorder = Color(0xFF09DFFF);
    final fontSize = (14 * scale).clamp(13.0, 14.0);
    final btnHeight = (AppSpacing.buttonHeight * scale).clamp(48.0, 52.0);
    final indicator = (22 * scale).clamp(18.0, 22.0);
    final minWidth = (210 * scale).clamp(170.0, 240.0);

    return ElevatedButton(
      onPressed: isBusy ? null : _saveChanges,
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: teal,
        disabledBackgroundColor: Colors.white,
        disabledForegroundColor: teal,
        elevation: 2,
        shadowColor: Colors.black26,
        padding: EdgeInsets.symmetric(
          horizontal: (24 * scale).clamp(18.0, 28.0),
        ),
        minimumSize: Size(minWidth, btnHeight),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(100),
          side: const BorderSide(color: cyanBorder, width: 1),
        ),
      ),
      child: isBusy
          ? SizedBox(
              width: indicator,
              height: indicator,
              child: const CircularProgressIndicator(
                color: teal,
                strokeWidth: 2,
              ),
            )
          : Text(
              'Save Changes',
              style: GoogleFonts.boldonse(
                fontSize: fontSize,
                fontWeight: FontWeight.w400,
                color: teal,
              ),
            ),
    );
  }
}
