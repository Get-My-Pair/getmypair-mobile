import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';

/// Result of checking whether an image likely shows footwear.
class FootwearImageValidationResult {
  const FootwearImageValidationResult._({
    required this.isFootwear,
    this.message,
    this.detectedItem,
  });

  final bool isFootwear;
  final String? message;

  /// Friendly name of what ML Kit detected (e.g. "tea cap", "coffee cup").
  final String? detectedItem;

  factory FootwearImageValidationResult.accepted() {
    return const FootwearImageValidationResult._(isFootwear: true);
  }

  factory FootwearImageValidationResult.rejected({
    String? message,
    String? detectedItem,
  }) {
    return FootwearImageValidationResult._(
      isFootwear: false,
      message: message,
      detectedItem: detectedItem,
    );
  }

  /// Used when on-device ML Kit cannot run. Fail closed so non-footwear
  /// photos are not accepted when verification is unavailable.
  factory FootwearImageValidationResult.unavailable({String? message}) {
    return FootwearImageValidationResult._(
      isFootwear: false,
      message: message ??
          'Could not verify this photo. Please try again with a clear footwear image.',
    );
  }
}

/// On-device ML check: accept images labeled as shoes/footwear; reject others.
class FootwearImageValidator {
  FootwearImageValidator._();

  /// Require a clear footwear signal — weak / incidental labels are rejected.
  static const double _minShoeConfidence = 0.40;
  static const double _weakShoeConfidence = 0.30;
  static const double _labelThreshold = 0.28;
  static const double _dominantNonShoeConfidence = 0.55;

  /// Exposed for live camera scanning (same threshold as file validation).
  static double get labelThreshold => _labelThreshold;

  /// Footwear-related ML Kit labels, spellings, and material hints (e.g. rubber).
  static const List<String> _shoeTerms = [
    'shoe',
    'shoes',
    'footwear',
    'foot wear',
    'footware',
    'foot-wear',
    'sneaker',
    'sneakers',
    'trainer',
    'trainers',
    'running shoe',
    'running shoes',
    'tennis shoe',
    'tennis shoes',
    'athletic shoe',
    'athletic shoes',
    'basketball shoe',
    'basketball shoes',
    'sport shoe',
    'sports shoe',
    'sports shoes',
    'gym shoe',
    'gym shoes',
    'cross trainer',
    'cross-trainer',
    'boot',
    'boots',
    'hiking boot',
    'hiking boots',
    'work boot',
    'work boots',
    'ankle boot',
    'ankle boots',
    'combat boot',
    'combat boots',
    'wellington',
    'wellington boot',
    'wellingtons',
    'wellies',
    'gumboot',
    'gumboots',
    'galosh',
    'galoshes',
    'duck boot',
    'rain boot',
    'rain boots',
    'sandal',
    'sandals',
    'flip-flop',
    'flip flop',
    'flipflop',
    'flipflops',
    'flip-flops',
    'slide',
    'slides',
    'thong sandal',
    'slipper',
    'slippers',
    'house shoe',
    'house shoes',
    'bedroom slipper',
    'loafer',
    'loafers',
    'oxford',
    'oxfords',
    'derby',
    'brogue',
    'brogues',
    'moccasin',
    'moccasins',
    'monk shoe',
    'dress shoe',
    'dress shoes',
    'ballet flat',
    'ballet flats',
    'flat shoe',
    'flats',
    'heel',
    'heels',
    'high heel',
    'high heels',
    'high-heeled',
    'high-heeled shoe',
    'pump',
    'pumps',
    'stiletto',
    'stilettos',
    'wedge',
    'wedges',
    'platform shoe',
    'clog',
    'clogs',
    'espadrille',
    'espadrilles',
    'boat shoe',
    'boat shoes',
    'deck shoe',
    'cleat',
    'cleats',
    'football boot',
    'football boots',
    'soccer shoe',
    'soccer shoes',
    'golf shoe',
    'golf shoes',
    'skate shoe',
    'skate shoes',
    'crocs',
    'croc',
    'rubber shoe',
    'rubber shoes',
    'rubber boot',
    'rubber boots',
    'rubber sandal',
    'rubber sandals',
    'rubber slipper',
    'rubber slippers',
    'rubber sole',
    'gumshoe',
    'chappal',
    'chappals',
    'kolhapuri',
    'jutti',
    'mule',
    'mules',
    'canvas shoe',
    'leather shoe',
    'leather boot',
    'formal shoe',
    'casual shoe',
  ];

  static bool _isShoeLabel(String text) {
    final lower = text.toLowerCase();
    return _shoeTerms.any((term) => lower.contains(term));
  }

  /// Maps ML Kit labels to user-friendly phrases in error copy.
  static String friendlyItemName(String rawLabel) {
    final key = rawLabel.trim().toLowerCase();
    const aliases = <String, String>{
      'coffee cup': 'coffee cup',
      'tea': 'cup of tea',
      'cup': 'cup',
      'mug': 'mug',
      'bottle': 'bottle',
      'hat': 'hat',
      'cap': 'cap',
      'baseball cap': 'baseball cap',
      'sun hat': 'hat',
      'mobile phone': 'phone',
      'cell phone': 'phone',
      'smartphone': 'phone',
      'computer': 'computer',
      'laptop': 'laptop',
      'dog': 'dog',
      'cat': 'cat',
      'person': 'person',
      'human face': 'face',
      'face': 'face',
      'selfie': 'selfie',
      'pizza': 'pizza',
      'food': 'food',
      'meal': 'meal',
      'car': 'car',
      'automobile': 'car',
      'tree': 'tree',
      'flower': 'flower',
      'book': 'book',
      'document': 'document',
      'chair': 'chair',
      'table': 'table',
      'watch': 'watch',
      'glasses': 'glasses',
      'sunglasses': 'sunglasses',
      'backpack': 'backpack',
      'handbag': 'handbag',
      'purse': 'purse',
      'toy': 'toy',
      'plant': 'plant',
      'fruit': 'fruit',
      'vegetable': 'vegetable',
      'plate': 'plate',
      'bowl': 'bowl',
      'remote': 'remote control',
      'keyboard': 'keyboard',
      'pen': 'pen',
      'scissors': 'scissors',
      'key': 'key',
      'wallet': 'wallet',
    };

    if (aliases.containsKey(key)) return aliases[key]!;
    if (key.contains('cap') && !key.contains('landscape')) return 'cap';
    if (key.contains('hat')) return 'hat';
    if (key.contains('shoe')) return 'shoe';

    return key;
  }

  /// Shown when the image is not accepted as footwear (no ML label in copy).
  static const String rejectionMessage =
      'Only footwear photos are accepted. Show the whole shoe from the side, '
      'toe pointing right, like the sample. Every type of footwear is supported.';

  static String buildRejectedMessage({
    String? detectedItem,
    bool weakShoe = false,
  }) {
    final item = detectedItem?.trim();
    if (item != null &&
        item.isNotEmpty &&
        item.toLowerCase() != 'shoe' &&
        item.toLowerCase() != 'footwear') {
      return 'That looks like a $item, not footwear. Only footwear photos are accepted.';
    }
    if (weakShoe) {
      return 'Footwear was not clear enough. Move closer, use better light, '
          'and show the whole shoe from the side.';
    }
    return rejectionMessage;
  }

  /// Title for the error popup (fixed; no detected-item label).
  static String dialogTitle(FootwearImageValidationResult result) {
    if (result.isFootwear) return 'Accepted';
    return 'Image not accepted';
  }

  /// Shared footwear accept/reject logic for file and live camera scans.
  static FootwearImageValidationResult classifyLabels(List<ImageLabel> labels) {
    if (labels.isEmpty) {
      return FootwearImageValidationResult.rejected(
        message: buildRejectedMessage(detectedItem: null),
      );
    }

    ImageLabel? bestShoe;
    ImageLabel? bestNonShoe;

    for (final label in labels) {
      if (_isShoeLabel(label.label)) {
        if (bestShoe == null || label.confidence > bestShoe.confidence) {
          bestShoe = label;
        }
      } else {
        if (bestNonShoe == null || label.confidence > bestNonShoe.confidence) {
          bestNonShoe = label;
        }
      }
    }

    final shoeScore = bestShoe?.confidence ?? 0.0;
    final nonShoeScore = bestNonShoe?.confidence ?? 0.0;
    final detectedRaw = bestNonShoe?.label;
    final detectedItem =
        detectedRaw != null ? friendlyItemName(detectedRaw) : null;

    final sorted = List<ImageLabel>.from(labels)
      ..sort((a, b) => b.confidence.compareTo(a.confidence));

    // Another object clearly dominates — reject even if a weak shoe tag exists.
    if (nonShoeScore >= _dominantNonShoeConfidence &&
        nonShoeScore > shoeScore * 1.15) {
      return FootwearImageValidationResult.rejected(
        detectedItem: detectedItem,
        message: buildRejectedMessage(detectedItem: detectedItem),
      );
    }

    // Clear footwear signal. A strong shoe label is enough even when the
    // model also sees clothing, leather, or a person wearing the shoe.
    if (shoeScore >= _minShoeConfidence) {
      return FootwearImageValidationResult.accepted();
    }

    // Weaker footwear hits only when they compete with the other labels.
    // A tiny shoe score on a photo of something else is not accepted.
    if (shoeScore >= _weakShoeConfidence &&
        (nonShoeScore <= 0 || shoeScore >= nonShoeScore * 0.85)) {
      return FootwearImageValidationResult.accepted();
    }

    if (shoeScore > 0 && shoeScore < _weakShoeConfidence) {
      return FootwearImageValidationResult.rejected(
        detectedItem: detectedItem,
        message: buildRejectedMessage(
          detectedItem: detectedItem,
          weakShoe: true,
        ),
      );
    }

    final topOverall = sorted.first;
    final dynamicItem = _isShoeLabel(topOverall.label)
        ? detectedItem
        : friendlyItemName(topOverall.label);

    return FootwearImageValidationResult.rejected(
      detectedItem: dynamicItem,
      message: buildRejectedMessage(detectedItem: dynamicItem),
    );
  }

  static Future<FootwearImageValidationResult> validate(File file) async {
    if (!file.existsSync()) {
      return FootwearImageValidationResult.rejected(
        message: 'Image file not found. Please try again.',
      );
    }

    // ML Kit image labeling is unavailable on web — fail closed.
    if (kIsWeb) {
      return FootwearImageValidationResult.unavailable(
        message:
            'Footwear photo checks need the mobile app. Please capture on your phone.',
      );
    }

    // One retry: live-scanner teardown can briefly leave the native detector busy.
    Object? lastError;
    StackTrace? lastStack;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      final labeler = ImageLabeler(
        options: ImageLabelerOptions(confidenceThreshold: _labelThreshold),
      );
      try {
        final labels = await labeler.processImage(
          InputImage.fromFilePath(file.path),
        );
        return classifyLabels(labels);
      } catch (e, st) {
        lastError = e;
        lastStack = st;
        debugPrint('FootwearImageValidator (attempt ${attempt + 1}): $e\n$st');
      } finally {
        try {
          await labeler.close();
        } catch (e) {
          debugPrint('FootwearImageValidator: labeler.close failed: $e');
        }
      }
    }

    // MissingPluginException / model failures: fail closed (do not accept
    // non-footwear). User can retry after the detector is ready.
    debugPrint(
      'FootwearImageValidator: giving up after retries: $lastError\n$lastStack',
    );
    return FootwearImageValidationResult.unavailable(
      message:
          'Could not verify this photo right now. Please try again with a clear footwear image.',
    );
  }
}
