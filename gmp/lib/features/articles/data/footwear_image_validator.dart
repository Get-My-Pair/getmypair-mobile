import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';

/// Result of checking whether an image likely shows footwear.
class FootwearImageValidationResult {
  const FootwearImageValidationResult._({
    required this.isFootwear,
    this.message,
    this.detectedItem,
    this.verificationUnavailable = false,
  });

  final bool isFootwear;
  final String? message;

  /// Friendly name of what ML Kit detected (e.g. "tea cap", "coffee cup").
  final String? detectedItem;

  /// True when the on-device checker could not run (busy / plugin / model).
  /// Distinct from a real "not footwear" reject.
  final bool verificationUnavailable;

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

  /// Used when on-device ML Kit cannot run (detector busy after live camera
  /// teardown, MissingPluginException, etc.).
  factory FootwearImageValidationResult.unavailable({String? message}) {
    return FootwearImageValidationResult._(
      isFootwear: false,
      verificationUnavailable: true,
      message: message ??
          'Could not verify this photo right now. Please try again with a clear footwear image.',
    );
  }
}

/// On-device ML check: accept images labeled as shoes/footwear; reject others.
class FootwearImageValidator {
  FootwearImageValidator._();

  /// Low bar so side-on shoe photos (all styles) clear reliably.
  /// Competing leather/clothing/person labels must not block a real shoe.
  static const double _minShoeConfidence = 0.22;
  static const double _weakShoeConfidence = 0.15;
  static const double _labelThreshold = 0.18;
  static const double _softFootwearAcceptConfidence = 0.42;
  static const double _dominantNonShoeConfidence = 0.70;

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
    'outdoor shoe',
    'outdoor shoes',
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
    'cowboy boot',
    'cowboy boots',
    'winter boot',
    'winter boots',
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
    'slide sandal',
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
    'derby shoe',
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
    'shoe flat',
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
    'wedge heel',
    'wedge shoe',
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
    'plimsoll',
    'plimsolls',
    'shoelace',
    'shoe lace',
    'shoe-lace',
    'insole',
    'outsole',
    'footwear fashion',
  ];

  /// Labels that often appear on real footwear photos but are not shoe names.
  /// Used as supporting evidence when a direct shoe tag is weak/missing.
  static const List<String> _softFootwearTerms = [
    'fashion accessory',
    'leather',
    'suede',
    'canvas',
    'rubber sole',
    'sports equipment',
    'sports gear',
    'hiking equipment',
    'outdoor recreation',
  ];

  /// Background / co-occurring labels that must not count as "not footwear".
  static const List<String> _ambientTerms = [
    'person',
    'people',
    'human',
    'man',
    'woman',
    'boy',
    'girl',
    'face',
    'skin',
    'hand',
    'arm',
    'leg',
    'foot',
    'feet',
    'toe',
    'toes',
    'clothing',
    'apparel',
    'costume',
    'trousers',
    'pants',
    'jeans',
    'shorts',
    'skirt',
    'dress',
    'sock',
    'socks',
    'floor',
    'flooring',
    'carpet',
    'rug',
    'tile',
    'wood',
    'wooden',
    'furniture',
    'table',
    'chair',
    'room',
    'indoor',
    'outdoor',
    'ground',
    'grass',
    'asphalt',
    'concrete',
    'product',
    'photography',
    'selfie',
    'brown',
    'black',
    'white',
    'grey',
    'gray',
    'beige',
    'tan',
    'red',
    'blue',
    'green',
    'yellow',
    'pink',
    'orange',
    'purple',
    'navy',
    'silver',
    'gold',
  ];

  /// Clearly non-footwear objects — only these can force a hard reject.
  static const List<String> _hardNonShoeTerms = [
    'coffee',
    'cup',
    'mug',
    'bottle',
    'glass',
    'phone',
    'smartphone',
    'mobile',
    'laptop',
    'computer',
    'keyboard',
    'remote',
    'food',
    'meal',
    'pizza',
    'fruit',
    'vegetable',
    'plate',
    'bowl',
    'dog',
    'cat',
    'animal',
    'car',
    'automobile',
    'vehicle',
    'bicycle',
    'tree',
    'flower',
    'plant',
    'book',
    'document',
    'pen',
    'scissors',
    'key',
    'wallet',
    'watch',
    'glasses',
    'sunglasses',
    'backpack',
    'handbag',
    'purse',
    'bag',
    'hat',
    'cap',
    'helmet',
    'toy',
    'ball',
  ];

  static bool _containsAny(String text, List<String> terms) {
    final lower = text.toLowerCase();
    return terms.any((term) => lower.contains(term));
  }

  static bool _isShoeLabel(String text) => _containsAny(text, _shoeTerms);

  static bool _isSoftFootwearLabel(String text) =>
      _containsAny(text, _softFootwearTerms);

  static bool _isAmbientLabel(String text) =>
      _containsAny(text, _ambientTerms);

  static bool _isHardNonShoeLabel(String text) {
    final lower = text.toLowerCase();
    // Avoid treating "football" / "shoe bag" style noise as hard rejects.
    if (_isShoeLabel(lower) || _isSoftFootwearLabel(lower)) return false;
    return _hardNonShoeTerms.any((term) => lower.contains(term));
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
    ImageLabel? bestSoft;
    ImageLabel? bestHardNonShoe;
    ImageLabel? bestOther;

    for (final label in labels) {
      final text = label.label;
      if (_isShoeLabel(text)) {
        if (bestShoe == null || label.confidence > bestShoe.confidence) {
          bestShoe = label;
        }
      } else if (_isSoftFootwearLabel(text)) {
        if (bestSoft == null || label.confidence > bestSoft.confidence) {
          bestSoft = label;
        }
      } else if (_isAmbientLabel(text)) {
        // Ignore person/floor/colour/clothing — common on real shoe photos.
        continue;
      } else if (_isHardNonShoeLabel(text)) {
        if (bestHardNonShoe == null ||
            label.confidence > bestHardNonShoe.confidence) {
          bestHardNonShoe = label;
        }
      } else {
        if (bestOther == null || label.confidence > bestOther.confidence) {
          bestOther = label;
        }
      }
    }

    final shoeScore = bestShoe?.confidence ?? 0.0;
    final softScore = bestSoft?.confidence ?? 0.0;
    final hardNonShoeScore = bestHardNonShoe?.confidence ?? 0.0;
    final detectedRaw = bestHardNonShoe?.label ?? bestOther?.label;
    final detectedItem =
        detectedRaw != null ? friendlyItemName(detectedRaw) : null;

    // Any direct footwear label is enough — do not let leather/clothing/person
    // outrank a real shoe (that was rejecting valid captures).
    if (shoeScore >= _weakShoeConfidence) {
      return FootwearImageValidationResult.accepted();
    }

    if (shoeScore >= _minShoeConfidence * 0.5 &&
        softScore >= _softFootwearAcceptConfidence * 0.7) {
      return FootwearImageValidationResult.accepted();
    }

    // Soft footwear context alone (fashion accessory + leather/rubber, etc.).
    if (softScore >= _softFootwearAcceptConfidence &&
        hardNonShoeScore < _dominantNonShoeConfidence) {
      return FootwearImageValidationResult.accepted();
    }

    // Strong cup/phone/food/etc. with no footwear signal.
    if (hardNonShoeScore >= _dominantNonShoeConfidence && shoeScore <= 0) {
      return FootwearImageValidationResult.rejected(
        detectedItem: detectedItem,
        message: buildRejectedMessage(detectedItem: detectedItem),
      );
    }

    if (shoeScore > 0 && shoeScore < _weakShoeConfidence) {
      // Tiny incidental shoe tag — only reject if a hard non-shoe dominates.
      if (hardNonShoeScore >= _dominantNonShoeConfidence) {
        return FootwearImageValidationResult.rejected(
          detectedItem: detectedItem,
          message: buildRejectedMessage(detectedItem: detectedItem),
        );
      }
      return FootwearImageValidationResult.accepted();
    }

    final sorted = List<ImageLabel>.from(labels)
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    final topOverall = sorted.first;
    final dynamicItem = _isShoeLabel(topOverall.label) ||
            _isSoftFootwearLabel(topOverall.label) ||
            _isAmbientLabel(topOverall.label)
        ? null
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

    // Live-scanner teardown often leaves the native detector busy briefly —
    // retry with backoff before reporting unavailable.
    const backoffMs = <int>[0, 350, 700, 1200];
    Object? lastError;
    StackTrace? lastStack;
    for (var attempt = 0; attempt < backoffMs.length; attempt++) {
      final wait = backoffMs[attempt];
      if (wait > 0) {
        await Future<void>.delayed(Duration(milliseconds: wait));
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

    debugPrint(
      'FootwearImageValidator: giving up after retries: $lastError\n$lastStack',
    );
    return FootwearImageValidationResult.unavailable(
      message:
          'Could not verify this photo right now. Please try again with a clear footwear image.',
    );
  }
}
