import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gmp/core/theme/app_colors.dart';
import 'package:gmp/features/articles/data/footwear_image_validator.dart';
import 'package:gmp/features/articles/data/footwear_orientation_detector.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

/// Why a picked photo was turned away.
enum FootwearPhotoIssue { notFootwear, wrongAngle }

/// Returns why [file] cannot be used, or null when it passes.
///
/// Accepts footwear the on-device model can recognise. Non-footwear is rejected
/// with an error. When the checker cannot run, the photo is also rejected
/// (fail closed) so random objects cannot slip through.
Future<FootwearPhotoIssue?> footwearPhotoIssue(
  File file, {
  bool requireSameAngle = true,
  void Function(String message)? onRejectedMessage,
}) async {
  if (!file.existsSync()) return FootwearPhotoIssue.notFootwear;

  final result = await FootwearImageValidator.validate(file);
  if (!result.isFootwear) {
    // ML Kit busy/unavailable is not a real "not footwear" reject — allow
    // the photo through so camera/gallery uploads are not blocked.
    if (result.verificationUnavailable) {
      return null;
    }
    onRejectedMessage?.call(
      result.message ?? FootwearImageValidator.rejectionMessage,
    );
    return FootwearPhotoIssue.notFootwear;
  }

  if (!requireSameAngle) return null;

  final orientation = await FootwearOrientationDetector.detect(file);
  if (!orientation.isRightFacing) return FootwearPhotoIssue.wrongAngle;
  return null;
}

/// Checks each file, keeps the ones that pass, and shows one rules popup
/// when anything is rejected.
Future<List<File>> filterFootwearFiles(
  BuildContext context,
  List<File> files, {
  bool requireSameAngle = true,
}) async {
  if (files.isEmpty || !context.mounted) return const [];

  BuildContext? dialogContext;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (ctx) {
      dialogContext = ctx;
      return const _CheckingFootwearDialog();
    },
  );
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (dialogContext == null && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 16));
  }

  var notFootwear = false;
  var wrongAngle = false;
  String? rejectionDetail;
  final accepted = <File>[];
  try {
    for (final file in files) {
      final issue = await footwearPhotoIssue(
        file,
        requireSameAngle: requireSameAngle,
        onRejectedMessage: (msg) => rejectionDetail ??= msg,
      );
      if (issue == FootwearPhotoIssue.notFootwear) {
        notFootwear = true;
      } else if (issue == FootwearPhotoIssue.wrongAngle) {
        wrongAngle = true;
      } else {
        accepted.add(file);
      }
    }
  } finally {
    final ctx = dialogContext;
    if (ctx != null && ctx.mounted) {
      Navigator.of(ctx).pop();
    }
  }

  if (!context.mounted) return accepted;
  if (notFootwear) {
    await showFootwearPhotoRulesDialog(
      context,
      issue: FootwearPhotoIssue.notFootwear,
      detailMessage: rejectionDetail,
    );
  } else if (wrongAngle) {
    await showFootwearPhotoRulesDialog(
      context,
      issue: FootwearPhotoIssue.wrongAngle,
    );
  }
  return accepted;
}

/// Same as [filterFootwearFiles] for gallery and camera [XFile]s.
Future<List<XFile>> filterFootwearImages(
  BuildContext context,
  List<XFile> files, {
  bool requireSameAngle = true,
}) async {
  if (files.isEmpty) return const [];
  final acceptedPaths = (await filterFootwearFiles(
    context,
    files.map((file) => File(file.path)).toList(),
    requireSameAngle: requireSameAngle,
  ))
      .map((file) => file.path)
      .toSet();
  return files.where((file) => acceptedPaths.contains(file.path)).toList();
}

Future<void> showFootwearPhotoRulesDialog(
  BuildContext context, {
  required FootwearPhotoIssue issue,
  String? detailMessage,
}) {
  if (!context.mounted) return Future.value();
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _FootwearPhotoRulesDialog(
      issue: issue,
      detailMessage: detailMessage,
    ),
  );
}

class _CheckingFootwearDialog extends StatelessWidget {
  const _CheckingFootwearDialog();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
                const SizedBox(width: 14),
                Text(
                  'Checking footwear…',
                  style: GoogleFonts.montserrat(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FootwearPhotoRulesDialog extends StatelessWidget {
  const _FootwearPhotoRulesDialog({
    required this.issue,
    this.detailMessage,
  });

  final FootwearPhotoIssue issue;
  final String? detailMessage;

  static const String _sampleAsset = 'assets/images/icons/myrack/shoe.png';

  bool get _wrongAngle => issue == FootwearPhotoIssue.wrongAngle;

  String get _title =>
      _wrongAngle ? 'Use the same angle' : 'Footwear photos only';

  String get _lead {
    if (_wrongAngle) {
      return 'This looks like footwear, but it is not the angle we accept. Match the sample below.';
    }
    final detail = detailMessage?.trim();
    if (detail != null && detail.isNotEmpty) return detail;
    return 'This photo was not accepted. We only take pictures of footwear — not people, objects, screens, or documents.';
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 132,
                decoration: BoxDecoration(
                  color: const Color(0xFF062F35),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Image.asset(
                          _sampleAsset,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Sample — side view, toe to the right',
                        style: GoogleFonts.montserrat(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _title,
                textAlign: TextAlign.center,
                style: GoogleFonts.montserrat(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _lead,
                textAlign: TextAlign.center,
                style: GoogleFonts.montserrat(
                  color: AppColors.textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'What we accept',
                style: GoogleFonts.montserrat(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const _RuleRow(
                icon: Icons.checkroom_outlined,
                text:
                    'Footwear only. Sneakers, sports shoes, sandals, heels, boots, loafers, slippers, and every other type.',
              ),
              const _RuleRow(
                icon: Icons.directions_walk_outlined,
                text:
                    'Show the shoe. The whole foot of the shoe should be in the frame and easy to see.',
              ),
              const _RuleRow(
                icon: Icons.straighten,
                text:
                    'Same angle every time. A side view with the toe pointing to the right, like the sample.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.textOnPrimary,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Try again',
                  style: GoogleFonts.montserrat(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.montserrat(
                color: AppColors.textPrimary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
