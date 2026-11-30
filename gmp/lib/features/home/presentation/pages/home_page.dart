import 'dart:math' as math;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../auth/presentation/pages/mobile_otp_page.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/constants/figma_home_assets.dart';
import '../../../../core/navigation/customer_dashboard_tab_index.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/floating_gradient_bottom_nav.dart';
import '../../../auth/domain/usecases/get_valid_access_token.dart';
import '../../../profile/domain/entities/user_profile.dart';
import '../../../profile/presentation/bloc/profile_bloc.dart';
import '../../../profile/presentation/bloc/profile_event.dart';
import '../../../profile/presentation/bloc/profile_state.dart';
import '../../../profile/presentation/pages/notifications_page.dart';
import '../../../profile/presentation/pages/profile_page.dart';
import '../../../profile/presentation/utils/user_notifications.dart';
import '../../../profile/presentation/utils/saved_location_sync.dart';
import '../../../profile/presentation/pages/saved_addresses_page.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../../../articles/domain/entities/article.dart';
import '../../../articles/domain/usecases/get_my_articles.dart';
import '../../../articles/presentation/pages/article_details_page.dart';
import '../../../service/presentation/pages/care_my_pair_page.dart';
import '../../../service/presentation/pages/maintain_my_pair_page.dart';
import '../../../service/presentation/pages/rehome_my_pair_page.dart';
import '../../../service/presentation/pages/repair_my_pair_page.dart';
import '../../../service/presentation/pages/save_my_pair_page.dart';
import '../../../service/presentation/pages/wash_my_pair_page.dart';
import '../../../sell/presentation/pages/sell_my_pair_page.dart';
import '../../../rent/presentation/pages/rent_my_pair_page.dart';
import '../../../donate/presentation/pages/donate_request_page.dart';
import '../../../recycle/presentation/pages/recycle_slideshow_page.dart';
import '../../../thrift/presentation/pages/thrift_store_page.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../injection_container.dart';

/// Header copy on teal gradient — white for legibility (avoid washed-out light gray).
const Color _kOnHeaderText = Color(0xFFFFFFFF);
const Color _kOnHeaderTextMuted = Color(0xFFE8F4F6);
const Color _kQuickActionMutedBg = Color(0xFFDFE7E9);
const Color _kQuickActionMutedText = Color(0xFF062F35);
const Color _kRackCardBorderStart = Color(0xFF0F6876);
const Color _kRackCardEdgeLight = _kRackCardBorderStart;
const double _kRackCardRadius = 10;
/// My Rack top corners only — fill/clip, no accent line.
const BorderRadius _kRackCardTopRadius = BorderRadius.only(
  topLeft: Radius.circular(_kRackCardRadius),
  topRight: Radius.circular(_kRackCardRadius),
);
/// My Rack bottom corners — teal accent border follows this curve.
const BorderRadius _kRackCardBottomRadius = BorderRadius.only(
  bottomLeft: Radius.circular(_kRackCardRadius),
  bottomRight: Radius.circular(_kRackCardRadius),
);
/// Bottom edge only — avoids a teal hairline when top corners are rounded.
const Border _kRackCardBottomAccentBorder = Border(
  top: BorderSide.none,
  left: BorderSide.none,
  right: BorderSide.none,
  bottom: BorderSide(
    color: _kRackCardEdgeLight,
    width: 3,
  ),
);

BorderRadius _rackCardClipRadius() => BorderRadius.only(
      topLeft: _kRackCardTopRadius.topLeft,
      topRight: _kRackCardTopRadius.topRight,
      bottomLeft: _kRackCardBottomRadius.bottomLeft,
      bottomRight: _kRackCardBottomRadius.bottomRight,
    );
/// My Rack panel fill — design `#F0F0F0`.
const Color _kRackCardBg = Color(0xFFE6E6E6);
/// Secondary copy on light rack panel — darker than [AppColors.textTertiary].
const Color _kRackMutedText = Color(0xFF4E7F8A);
const Color _kHeaderIconTint = Color(0xFFFFFFFF);
const String _kNotificationBellSvgAsset =
    'assets/images/allicons/bell icon.svg';
const String _kHomeMapPinSvgAsset = 'assets/images/allicons/map-pin.svg';
const String _kCareMyPairIconAsset = 'assets/images/icons/home/caremypair.svg';
const String _kRentMyPairIconAsset = 'assets/images/icons/home/rentmypair.svg';
const String _kRehomeMyPairIconAsset =
    'assets/images/icons/home/rehomemypair.svg';
const String _kThriftStoreIconAsset =
    'assets/images/icons/home/thriftstore.png';
const String _kCarbonCreditsLeafAsset = 'assets/images/Vector.svg';
const String _kMyRackMaximizeSvgAsset = 'assets/images/allicons/maximize.svg';
const String _kHomeHeaderBgAsset = 'assets/images/bg/home.png';

enum _HomeServiceKind {
  careHub,
  rehomeHub,
  saveHub,
  thriftHub,
  wash,
  maintain,
  repair,
  sell,
  rent,
  donate,
  recycle,
}

class _HomeServiceItem {
  final String label;
  final List<String> keywords;
  final String iconAsset;
  final _HomeServiceKind kind;
  final bool highlight;
  final bool hubOnly;
  final bool disabled;

  const _HomeServiceItem({
    required this.label,
    required this.keywords,
    required this.iconAsset,
    required this.kind,
    this.highlight = false,
    this.hubOnly = false,
    this.disabled = false,
  });
}

const List<_HomeServiceItem> _kHomeServiceCatalog = [
  _HomeServiceItem(
    label: 'Care\nMyPair',
    keywords: ['care', 'caremypair', 'service'],
    iconAsset: _kCareMyPairIconAsset,
    kind: _HomeServiceKind.careHub,
    highlight: true,
    hubOnly: true,
  ),
  _HomeServiceItem(
    label: 'Rehome\nMyPair',
    keywords: ['rehome', 'rehomemypair'],
    iconAsset: _kRehomeMyPairIconAsset,
    kind: _HomeServiceKind.rehomeHub,
    hubOnly: true,
  ),
  _HomeServiceItem(
    label: 'Save\nMyPair',
    keywords: ['save', 'savemypair', 'storage'],
    iconAsset: _kRentMyPairIconAsset,
    kind: _HomeServiceKind.saveHub,
    hubOnly: true,
  ),
  _HomeServiceItem(
    label: 'Thrift\nStore',
    keywords: ['thrift', 'thriftstore', 'store', 'shop', 'marketplace'],
    iconAsset: _kThriftStoreIconAsset,
    kind: _HomeServiceKind.thriftHub,
    hubOnly: true,
  ),
  _HomeServiceItem(
    label: 'Wash\nMyPair',
    keywords: ['wash', 'washmypair', 'clean', 'cleaning', 'care'],
    iconAsset: 'assets/images/icons/caremypair/wmp.svg',
    kind: _HomeServiceKind.wash,
  ),
  _HomeServiceItem(
    label: 'Maintain\nMyPair',
    keywords: ['maintain', 'maintainmypair', 'maintenance', 'care'],
    iconAsset: 'assets/images/icons/caremypair/mmp.svg',
    kind: _HomeServiceKind.maintain,
  ),
  _HomeServiceItem(
    label: 'Repair\nMyPair',
    keywords: ['repair', 'repairmypair', 'fix', 'cobbler', 'care'],
    iconAsset: 'assets/images/icons/caremypair/rmp.svg',
    kind: _HomeServiceKind.repair,
  ),
  _HomeServiceItem(
    label: 'Sell\nMyPair',
    keywords: ['sell', 'sellmypair', 'listing', 'marketplace', 'rehome'],
    iconAsset: 'assets/images/icons/rehomemypair/sellmypair.png',
    kind: _HomeServiceKind.sell,
  ),
  _HomeServiceItem(
    label: 'Rent\nMyPair',
    keywords: ['rent', 'rentmypair', 'rental', 'rehome'],
    iconAsset: 'assets/images/icons/rehomemypair/rent.svg',
    kind: _HomeServiceKind.rent,
  ),
  _HomeServiceItem(
    label: 'Donate\nMyPair',
    keywords: ['donate', 'donatemypair', 'charity', 'save'],
    iconAsset: _kRentMyPairIconAsset,
    kind: _HomeServiceKind.donate,
  ),
  _HomeServiceItem(
    label: 'Recycle\nMyPair',
    keywords: ['recycle', 'recyclemypair', 'save'],
    iconAsset: _kRentMyPairIconAsset,
    kind: _HomeServiceKind.recycle,
  ),
];

/// Vertical gaps inside the hero (location → search → stats → bottom).
const double _kHomeHeaderSearchToStats = 30;
const double _kHomeHeaderStatsToBottom = 14;
/// Bottom corner radius on the hero card.
const double _kHomeHeaderBottomRadius = 20;
/// Visible gap between the hero bottom curve and the My Rack card.
const double _kHomeHeaderToRackGap = 14;

/// Tile height for quick actions (tuned on Edge 60 Pro @ 412×915).
const double _kQuickActionCellHeight = 78;

/// Motorola Edge 60 Pro — home dashboard reference frame (logical px).
const double _kHomeDesignWidth = 412;
const double _kHomeDesignHeight = 915;

/// Width scale from reference device; never larger than Edge layout on big phones.
double _homeWidthScale(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return (w / _kHomeDesignWidth).clamp(0.72, 1.0);
}

/// Height scale from reference device (slightly >1 on tall phones).
double _homeHeightScale(BuildContext context) {
  final h = MediaQuery.sizeOf(context).height;
  return (h / _kHomeDesignHeight).clamp(0.55, 1.18);
}

/// Unified scale: Edge 60 Pro proportions; can grow a bit on taller phones.
double _homeLayoutScale(BuildContext context) {
  final w = _homeWidthScale(context);
  final h = _homeHeightScale(context);
  // Prefer width for horizontal density, but let tall devices scale up via height.
  if (h > 1.0 && w >= 0.95) return h.clamp(1.0, 1.12);
  return math.min(w, h);
}

/// Design px at Edge 60 Pro → scaled for current screen.
double _homeScaled(double designPx, double layoutScale) =>
    designPx * layoutScale;

const double _kHomeDesignRackContentH = 128.0;

/// Vertical gap between the location row and the search field: design scale plus a
/// fraction of screen height so tall/narrow devices keep similar visual balance.
double _homeLocationToSearchGap(BuildContext context, double s) {
  final h = MediaQuery.sizeOf(context).height;
  // Base + small % of height; kept tight; scales down on narrow phones via [s].
  return ((16 * s) + (h * 0.01)).clamp(16.0, 28.0);
}

/// Search bar height — matches CareMyPair `_SearchBar` (42) with light scale.
double _homeSearchBarHeight(BuildContext context, double s) {
  return (42 * s).clamp(36.0, 48.0);
}

/// Responsive horizontal crop for header image to avoid side seams/gaps.
/// Tuned for common mobile widths (10+ buckets).
double _homeHeaderScaleXForWidth(double width) {
  if (width <= 320) return 1.16;
  if (width <= 340) return 1.14;
  if (width <= 360) return 1.13;
  if (width <= 375) return 1.12;
  if (width <= 390) return 1.11;
  if (width <= 400) return 1.10;
  if (width <= 412) return 1.095;
  if (width <= 430) return 1.09;
  if (width <= 480) return 1.08;
  if (width <= 520) return 1.07;
  return 1.06;
}

/// Space above the floating bottom nav so action cards are not covered.
/// Tall phones get a little extra air so the walking shoe keeps full size.
double _homeViewportBottomReserve(BuildContext context) {
  final full = dashboardLinkedBottomNavStackHeight(
    context,
    showWalkingShoe: true,
  );
  final h = MediaQuery.sizeOf(context).height;
  // Extra clearance above shoe on taller viewports (iPhone 16 Pro / Edge 60+).
  final tallBreath = ((h - 850) / 200).clamp(0.0, 1.0) * 18.0;
  return full + 6 + tallBreath;
}

/// Horizontal gap between the two cards in each action row.
double _homeSectionGap(double layoutScale) =>
    (14 * layoutScale).clamp(10.0, 16.0);

/// Scales My Rack inner content (title, thumbs, icons) vs Edge reference.
double _homeRackContentScale(double rackHeight, double layoutScale) =>
    (rackHeight / (_kHomeDesignRackContentH * layoutScale)).clamp(0.72, 1.72);

/// Home Page — Figma `335:1687`; icons from [FigmaHomeAssets].
/// This is the landing tab shown to authenticated users on the main dashboard.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _currentAddress = '📍 Fetching location...';
  List<Article>? _rackArticles;
  bool _rackLoading = true;
  String? _rackError;
  AddressParts? _detectedLocationParts;
  bool _locationSavePromptHandled = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';

  /// Home header stats — filled only from API (articles + service requests).
  bool _statsLoading = true;
  int _pairsDonated = 0;
  int _pairsSold = 0;
  int _pairsInCare = 0;
  String? _lastActiveProfileId;
  int _switchLoadGen = 0;

  /// True from the moment a profile switch starts until rack and stats
  /// for that profile have both finished loading.
  bool _profileDataLoading = false;

  /// Tracks leaving Home so returning from My Rack can refresh preview/stats.
  bool _leftHomeTab = false;

  /// Short place label for the home header (one row). Prefer area / city.
  static String _formatPlacemarkForHomeHeader(Placemark p) {
    final area = [
      p.subLocality,
      p.locality,
      p.subAdministrativeArea,
      p.administrativeArea,
    ]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .map((e) => e!.trim())
        .toList();
    if (area.isEmpty) {
      final street = [
        p.thoroughfare,
        p.locality,
      ]
          .where((e) => e != null && e.toString().trim().isNotEmpty)
          .map((e) => e!.trim())
          .toList();
      if (street.isEmpty) return _fallbackAddress;
      return '📍 ${street.take(2).join(', ')}';
    }
    return '📍 ${area.take(2).join(', ')}';
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onHomeSearchChanged);
    customerDashboardTabIndex.addListener(_onDashboardTabChanged);
    _loadRackPreview();
    _loadHomeStats();
    _getCurrentLocation();
    // If we ever show coords (e.g. from map), convert to address on load
    if (_looksLikeLatLong(_currentAddress)) {
      _latLongToAddress(_currentAddress).then((address) {
        if (mounted && address != _currentAddress) {
          setState(() => _currentAddress = address);
        }
      });
    }
  }

  @override
  void dispose() {
    customerDashboardTabIndex.removeListener(_onDashboardTabChanged);
    _searchController.removeListener(_onHomeSearchChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onDashboardTabChanged() {
    final onHome = customerDashboardTabIndex.value == 0;
    if (!onHome) {
      _leftHomeTab = true;
      return;
    }
    if (!_leftHomeTab || !mounted) return;
    _leftHomeTab = false;
    _loadRackPreview();
    _loadHomeStats();
  }

  void _dismissHomeSearchKeyboard() {
    if (!_searchFocusNode.hasFocus) return;
    _searchFocusNode.unfocus();
  }

  void _onHomeSearchChanged() {
    final next = _searchController.text.trim();
    if (next == _searchQuery) return;
    setState(() => _searchQuery = next);
  }

  List<Article> get _filteredRackArticles {
    final list = _rackArticles ?? const <Article>[];
    final q = _searchQuery.toLowerCase();
    if (q.isEmpty) return list;
    return list.where((a) {
      return a.brand.toLowerCase().contains(q) ||
          a.model.toLowerCase().contains(q) ||
          a.color.toLowerCase().contains(q) ||
          a.category.toLowerCase().contains(q);
    }).toList();
  }

  bool _serviceMatches(_HomeServiceItem item, String q) {
    if (q.isEmpty) return item.hubOnly;
    final hay = item.label.toLowerCase().replaceAll('\n', ' ');
    if (hay.contains(q)) return true;
    return item.keywords.any((k) => k.contains(q) || q.contains(k));
  }

  List<_HomeServiceItem> get _filteredHomeServices {
    final q = _searchQuery.toLowerCase();
    return _kHomeServiceCatalog.where((item) => _serviceMatches(item, q)).toList();
  }

  Future<void> _openHomeService(_HomeServiceKind kind) async {
    _dismissHomeSearchKeyboard();
    final Widget page = switch (kind) {
      _HomeServiceKind.careHub => const CareMyPairPage(),
      _HomeServiceKind.rehomeHub => const RehomeMyPairPage(),
      _HomeServiceKind.saveHub => const SaveMyPairPage(),
      _HomeServiceKind.thriftHub => const ThriftStorePage(),
      _HomeServiceKind.wash => const WashMyPairPage(),
      _HomeServiceKind.maintain => const MaintainMyPairPage(),
      _HomeServiceKind.repair => const RepairMyPairPage(),
      _HomeServiceKind.sell => const SellMyPairPage(),
      _HomeServiceKind.rent => const RentMyPairPage(),
      _HomeServiceKind.donate => const DonateRequestPage(),
      _HomeServiceKind.recycle => const RecycleSlideshowPage(),
    };

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(
          name: kind == _HomeServiceKind.thriftHub ? 'thrift_store' : null,
        ),
        builder: (_) => page,
      ),
    );
    if (mounted) _loadHomeStats();
  }

  /// Returns true if [text] looks like "lat, long" (e.g. "13.13210, 80.24567").
  bool _looksLikeLatLong(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final parts = trimmed.split(',').map((s) => s.trim()).toList();
    if (parts.length != 2) return false;
    final lat = double.tryParse(parts[0]);
    final lng = double.tryParse(parts[1]);
    return lat != null &&
        lng != null &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  /// Converts "lat, long" to a human-readable address. Never returns raw coordinates.
  static const String _fallbackAddress = '📍 Your location';

  Future<String> _latLongToAddress(String text) async {
    if (!_looksLikeLatLong(text)) return text;
    final parts = text.split(',').map((s) => s.trim()).toList();
    final lat = double.tryParse(parts[0])!;
    final lng = double.tryParse(parts[1])!;
    try {
      List<Placemark> placemarks =
          await Geocoding().placemarkFromCoordinates(lat, lng);
      if (placemarks.isEmpty) return _fallbackAddress;
      Placemark p = placemarks[0];
      return _formatPlacemarkForHomeHeader(p);
    } catch (_) {
      return _fallbackAddress;
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _currentAddress = '📍 Location services disabled');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => _currentAddress = '📍 Location permission denied');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() => _currentAddress = '📍 Location permanently denied');
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      List<Placemark> placemarks = await Geocoding().placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        _detectedLocationParts = AddressParts.fromPlacemark(place);
        setState(() {
          _currentAddress = _formatPlacemarkForHomeHeader(place);
        });
        _maybePromptSaveDetectedLocation();
      } else {
        setState(() => _currentAddress = '📍 Location unavailable');
      }
    } catch (e) {
      setState(() => _currentAddress = '📍 Location unavailable');
    }
  }

  Future<void> _maybePromptSaveDetectedLocation() async {
    if (_locationSavePromptHandled || _detectedLocationParts == null) return;

    final profile =
        userProfileFromProfileState(context.read<ProfileBloc>().state);
    if (profile == null) return;

    // Keep showing live GPS on home; saved addresses are edited via tap → page.
    if (profile.addresses.isNotEmpty) {
      _locationSavePromptHandled = true;
      return;
    }

    _locationSavePromptHandled = true;

    final tokenResult = await sl<GetValidAccessToken>().call();
    if (!mounted) return;
    await tokenResult.fold(
      (_) async {},
      (token) => SavedLocationSync.maybePersist(
        context: context,
        profileBloc: context.read<ProfileBloc>(),
        accessToken: token,
        parts: _detectedLocationParts!,
        addresses: profile.addresses,
        promptOnlyWhenEmpty: true,
      ),
    );
  }

  static String _articleImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    final base = ApiEndpoints.baseUrl;
    if (path.startsWith('/')) return '$base$path';
    return '$base/uploads/$path';
  }

  Future<void> _loadRackPreview() async {
    if (!mounted) return;
    setState(() {
      _rackLoading = true;
      _rackError = null;
    });

    final tokenResult = await sl<GetValidAccessToken>().call();
    if (!mounted) return;
    await tokenResult.fold<Future<void>>(
      (_) async {
        if (!mounted) return;
        setState(() {
          _rackError = 'Sign in to see your rack';
          _rackArticles = null;
          _rackLoading = false;
        });
      },
      (token) async {
        try {
          final result = await sl<GetMyArticles>().call(token);
          if (!mounted) return;
          setState(() {
            _rackArticles = result;
            _rackLoading = false;
            _rackError = null;
          });
        } catch (_) {
          if (!mounted) return;
          // Keep shoes already on screen. A 429 after upload must not blank the rack.
          setState(() {
            _rackArticles ??= const <Article>[];
            _rackError = null;
            _rackLoading = false;
          });
        }
      },
    );
  }

  Widget _articleThumb(String url) {
    if (url.isEmpty) {
      return ColoredBox(
        color: _kRackCardBg,
        child: const Center(
          child: Icon(
            Icons.checkroom_outlined,
            color: _kRackMutedText,
            size: 28,
          ),
        ),
      );
    }
    return Image.network(
      url,
      width: double.infinity,
      height: double.infinity,
      // Rack thumbs are at most ~120 logical px wide.
      cacheWidth: 400,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const Center(
        child: Icon(
          Icons.checkroom_outlined,
          color: _kRackMutedText,
          size: 28,
        ),
      ),
      fit: BoxFit.contain,
      alignment: Alignment.center,
    );
  }

  String get _pairsInRackDisplay {
    final n = _rackArticles?.length ?? 0;
    return n.toString().padLeft(2, '0');
  }

  bool get _pairsInRackLoading => _rackLoading && _rackArticles == null;

  String get _pairsDonatedDisplay {
    return _pairsDonated.toString().padLeft(2, '0');
  }

  String get _pairsSoldDisplay {
    return _pairsSold.toString().padLeft(2, '0');
  }

  String get _pairsInCareDisplay {
    return _pairsInCare.toString().padLeft(2, '0');
  }

  Future<void> _openSavedLocationPage() async {
    final profile =
        userProfileFromProfileState(context.read<ProfileBloc>().state);
    if (profile == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loading profile… try again in a moment.')),
      );
      return;
    }
    final tokenResult = await sl<GetValidAccessToken>().call();
    if (!mounted) return;
    await tokenResult.fold(
      (_) async {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please sign in again to edit location.')),
        );
      },
      (token) async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => BlocProvider.value(
              value: context.read<ProfileBloc>(),
              child: SavedAddressesPage(
                profile: profile,
                accessToken: token,
              ),
            ),
          ),
        );
        if (!mounted) return;
        // Home always shows live GPS; refresh after returning from addresses.
        await _getCurrentLocation();
      },
    );
  }

  Future<void> _loadHomeStats() async {
    setState(() => _statsLoading = true);
    final tokenResult = await sl<GetValidAccessToken>().call();
    if (!mounted) return;
    await tokenResult.fold(
      (_) async {
        setState(() {
          _pairsDonated = 0;
          _pairsSold = 0;
          _pairsInCare = 0;
          _statsLoading = false;
        });
      },
      (token) async {
        try {
          final res = await sl<DioClient>().get(
            ApiEndpoints.serviceMy,
            accessToken: token,
          );
          final list =
              ((res['data'] as Map<String, dynamic>?)?['requests'] as List?) ??
                  const [];
          var donated = 0;
          var sold = 0;
          var inCare = 0;
          for (final raw in list) {
            if (raw is! Map) continue;
            final type =
                (raw['serviceType'] ?? '').toString().trim().toLowerCase();
            final status =
                (raw['status'] ?? '').toString().trim().toLowerCase();
            final cancelled = status == 'cancelled' || status == 'canceled';
            if (cancelled) continue;

            if (type == 'donate') {
              donated++;
            } else if (type == 'sell' ||
                type == 'sold' ||
                type == 'rehome' ||
                type == 'dispose') {
              // Dispose / sell / rehome requests count toward "Pairs Sold".
              sold++;
            } else if (type == 'repair' ||
                type == 'wash' ||
                type == 'maintenance' ||
                type == 'maintain') {
              if (status != 'completed') {
                inCare++;
              }
            }
          }
          if (!mounted) return;
          setState(() {
            _pairsDonated = donated;
            _pairsSold = sold;
            _pairsInCare = inCare;
            _statsLoading = false;
          });
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _pairsDonated = 0;
            _pairsSold = 0;
            _pairsInCare = 0;
            _statsLoading = false;
          });
        }
      },
    );
  }

  void _openArticleList() {
    _dismissHomeSearchKeyboard();
    // Dashboard PageView animates Home → My Rack (Reels-style slide).
    if (customerDashboardTabIndex.value != 1) {
      customerDashboardTabIndex.value = 1;
    }
  }

  void _openArticleDetails(Article article) {
    _dismissHomeSearchKeyboard();
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ArticleDetailsPage(
              articleId: article.id,
              initialArticle: article,
            ),
          ),
        )
        .then((_) {
          if (mounted) {
            _loadRackPreview();
            _loadHomeStats();
          }
        });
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
        }
      },
      child: BlocListener<ProfileBloc, ProfileState>(
        listener: (context, state) {
          if (state is ProfileSwitching) {
            if (!_profileDataLoading && mounted) {
              setState(() => _profileDataLoading = true);
            }
            return;
          }
          if (state is ProfileError && _profileDataLoading) {
            if (mounted) setState(() => _profileDataLoading = false);
          }
          if (state is ProfileLoaded || state is AddressActionLoading) {
            _maybePromptSaveDetectedLocation();
          }
          if (state is ProfileLoaded) {
            final activeId = state.profile.isSelfActive
                ? kSelfProfileId
                : state.profile.activeProfileId;
            final changed = _lastActiveProfileId != null &&
                _lastActiveProfileId != activeId;
            _lastActiveProfileId = activeId;
            if (!changed && !_profileDataLoading) return;
            final gen = ++_switchLoadGen;
            if (!_profileDataLoading && mounted) {
              setState(() => _profileDataLoading = true);
            }
            () async {
              try {
                await Future.wait<void>([
                  _loadRackPreview(),
                  _loadHomeStats(),
                ]);
              } finally {
                if (mounted && gen == _switchLoadGen) {
                  setState(() => _profileDataLoading = false);
                }
              }
            }();
          }
        },
        child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          final authName = state is AuthAuthenticated
              ? state.user.name
              : state is AuthProfileCompleted
              ? state.user.name
              : '';
          final profile =
              userProfileFromProfileState(context.read<ProfileBloc>().state);
          final userName = profile?.activeDisplayName ?? authName;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.light,
            ),
            child: Scaffold(
              // Dashboard locks viewport height; don't resize again here or a
              // light slab covers My Rack / tips when search focuses.
              resizeToAvoidBottomInset: false,
              backgroundColor: Colors.transparent,
              body: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _dismissHomeSearchKeyboard,
                child: Stack(
                fit: StackFit.expand,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final w = constraints.maxWidth;
                      final layoutScale = _homeLayoutScale(context);
                      final bottomNavPad = _homeViewportBottomReserve(context);

                      return SizedBox(
                        width: w,
                        height: constraints.maxHeight,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            BlocBuilder<ProfileBloc, ProfileState>(
                              buildWhen: (prev, curr) =>
                                  curr is ProfileLoaded ||
                                  curr is ProfileUpdating ||
                                  curr is ProfileImageUploading ||
                                  curr is AddressActionLoading,
                              builder: (context, profileState) {
                                final liveProfile =
                                    userProfileFromProfileState(profileState);
                                return _HomeTopCard(
                                  userName:
                                      liveProfile?.activeDisplayName ?? userName,
                                  currentAddress: _currentAddress,
                                  pairsInRackDisplay: _pairsInRackDisplay,
                                  pairsDonatedDisplay: _pairsDonatedDisplay,
                                  pairsSoldDisplay: _pairsSoldDisplay,
                                  pairsInCareDisplay: _pairsInCareDisplay,
                                  statsLoading:
                                      _statsLoading || _profileDataLoading,
                                  pairsInRackLoading: _pairsInRackLoading ||
                                      _profileDataLoading,
                                  contentLoading: _profileDataLoading,
                                  layoutScale: layoutScale,
                                  onLocationTap: () async {
                                    _dismissHomeSearchKeyboard();
                                    await _openSavedLocationPage();
                                  },
                                  searchController: _searchController,
                                  searchFocusNode: _searchFocusNode,
                                  onSearchDismissKeyboard:
                                      _dismissHomeSearchKeyboard,
                                );
                              },
                            ),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal:
                                        (Responsive.horizontalPaddingOf(context) -
                                                4)
                                            .clamp(10.0, 20.0),
                                  ),
                                  child: LayoutBuilder(
                                    builder: (context, bodyConstraints) {
                                      final bodyH = bodyConstraints.maxHeight;
                                      final headerToRackGap =
                                          (_kHomeHeaderToRackGap * layoutScale)
                                              .clamp(6.0, 10.0);
                                      final rackCardTopPadding =
                                          (16 * layoutScale).clamp(12.0, 18.0);
                                      final rackCardBottomPadding =
                                          (8 * layoutScale).clamp(6.0, 10.0);
                                      final showRackThumbs = !_rackLoading &&
                                          _rackError == null &&
                                          _rackArticles != null &&
                                          _rackArticles!.isNotEmpty;
                                      final sectionGap =
                                          _homeSectionGap(layoutScale);
                                      final gridGap = (8 * layoutScale).clamp(
                                        6.0,
                                        10.0,
                                      );
                                      // Must match the SizedBox heights below —
                                      // packing used plain gridGap before and
                                      // short phones overflowed (~17px).
                                      final rackToGridGap = gridGap + 6;
                                      final actionRowGap = gridGap + 12;
                                      final rackThumbGap = showRackThumbs
                                          ? (10 * layoutScale).clamp(8.0, 12.0)
                                          : (8 * layoutScale).clamp(6.0, 10.0);
                                      final availableBody = math.max(
                                        0.0,
                                        bodyH -
                                            headerToRackGap -
                                            rackToGridGap -
                                            actionRowGap -
                                            2,
                                      );
                                      final cardWidth =
                                          (bodyConstraints.maxWidth -
                                              sectionGap) /
                                          2;
                                      // Wide rectangle: about 2.25× as wide as tall.
                                      final rectangleH =
                                          (cardWidth / 2.25).clamp(
                                        _homeScaled(68, layoutScale),
                                        _homeScaled(84, layoutScale),
                                      );
                                      final minEqualBlockH =
                                          _homeScaled(56, layoutScale);
                                      // Tall phones may grow cards past the
                                      // width-based rectangle so empty space
                                      // above the nav is covered.
                                      final maxEqualBlockH = math.min(
                                        availableBody * 0.38,
                                        _homeScaled(128, layoutScale),
                                      );
                                      var equalBlockH = math.min(
                                        rectangleH,
                                        availableBody * 0.275,
                                      ).clamp(minEqualBlockH, maxEqualBlockH).toDouble();
                                      final rackHeaderH =
                                          _homeScaled(22, layoutScale).clamp(
                                        20.0,
                                        24.0,
                                      );
                                      final rackThumbRowH =
                                          _homeScaled(60, layoutScale).clamp(
                                        52.0,
                                        68.0,
                                      );
                                      final rackContentH = rackCardTopPadding +
                                          rackHeaderH +
                                          rackThumbGap +
                                          rackThumbRowH +
                                          rackCardBottomPadding;
                                      final minRackH = math.max(
                                        48.0,
                                        rackHeaderH +
                                            rackCardTopPadding +
                                            rackCardBottomPadding,
                                      );
                                      final maxRackH = math.min(
                                        availableBody * 0.55,
                                        rackContentH + _homeScaled(96, layoutScale),
                                      );
                                      final rackMaxFit = math.max(
                                        0.0,
                                        availableBody - equalBlockH * 2,
                                      );
                                      var rackHeight = math.min(
                                        rackContentH,
                                        rackMaxFit,
                                      ).clamp(minRackH, maxRackH).toDouble();
                                      // Slightly stretch gaps on tall bodies so
                                      // spacing grows with the phone, not a void.
                                      var liveHeaderToRack = headerToRackGap;
                                      var liveRackToGrid = rackToGridGap;
                                      var liveActionRowGap = actionRowGap;
                                      double packedHeight() =>
                                          liveHeaderToRack +
                                          rackHeight +
                                          liveRackToGrid +
                                          liveActionRowGap +
                                          equalBlockH * 2;
                                      var packedH = packedHeight();
                                      // Short phones: shrink so content fits
                                      // without vertical scroll.
                                      var overflow = packedH - bodyH;
                                      if (overflow > 0) {
                                        final shrinkBlocks = math.min(
                                          overflow,
                                          math.max(
                                            0.0,
                                            (equalBlockH - minEqualBlockH) * 2,
                                          ),
                                        );
                                        equalBlockH -= shrinkBlocks / 2;
                                        overflow -= shrinkBlocks;
                                        if (overflow > 0) {
                                          rackHeight = math.max(
                                            minRackH,
                                            rackHeight - overflow,
                                          );
                                        }
                                        packedH = packedHeight();
                                      }
                                      // Tall phones: grow cards/rack/gaps, but
                                      // leave a small bottom breath so the nav
                                      // walking shoe is not crowded / shrunk.
                                      final bottomBreath =
                                          (bodyH * 0.018).clamp(10.0, 20.0);
                                      var leftover = math.max(
                                        0.0,
                                        bodyH - packedH - bottomBreath,
                                      );
                                      if (leftover > 6) {
                                        final grow = leftover;
                                        final roomBlocks = math.max(
                                          0.0,
                                          (maxEqualBlockH - equalBlockH) * 2,
                                        );
                                        final roomRack = math.max(
                                          0.0,
                                          maxRackH - rackHeight,
                                        );
                                        // Prefer content growth (same UI, bigger).
                                        final toBlocks = math.min(
                                          grow * 0.52,
                                          roomBlocks,
                                        );
                                        equalBlockH += toBlocks / 2;
                                        final toRack = math.min(
                                          grow * 0.38,
                                          roomRack,
                                        );
                                        rackHeight += toRack;
                                        var rem = grow - toBlocks - toRack;
                                        // Leftover after size caps → section gaps.
                                        if (rem > 0) {
                                          liveHeaderToRack += rem * 0.22;
                                          liveRackToGrid += rem * 0.28;
                                          liveActionRowGap += rem * 0.50;
                                          rem = 0;
                                        }
                                        packedH = packedHeight();
                                        leftover = math.max(
                                          0.0,
                                          bodyH - packedH - bottomBreath,
                                        );
                                        // Fill most remaining space, keep breath.
                                        if (leftover > 4) {
                                          equalBlockH += leftover * 0.30;
                                          rackHeight += leftover * 0.40;
                                          liveActionRowGap += leftover * 0.30;
                                          packedH = packedHeight();
                                        }
                                      }
                                      final rackContentScale =
                                          _homeRackContentScale(
                                        rackHeight,
                                        layoutScale,
                                      );
                                      final rackTitleSize = (16 * rackContentScale)
                                          .clamp(
                                        _homeScaled(12, layoutScale),
                                        _homeScaled(20, layoutScale),
                                      );
                                      final rackMaximizeSize = (24 * rackContentScale)
                                          .clamp(
                                        _homeScaled(18, layoutScale),
                                        _homeScaled(30, layoutScale),
                                      );
                                      final rackMutedFontSize = (12 * rackContentScale)
                                          .clamp(
                                        _homeScaled(9, layoutScale),
                                        _homeScaled(15, layoutScale),
                                      );
                                      final rackHorizontalPad =
                                          _homeScaled(14, layoutScale);
                                      final rackThumbStripGap =
                                          _homeScaled(10, layoutScale);
                                      final rackClipRadius = _rackCardClipRadius();
                                      // When search returns many service rows the
                                      // fixed pack can exceed the viewport — scroll
                                      // instead of BOTTOM OVERFLOWED.
                                      final searching =
                                          _searchQuery.trim().isNotEmpty;
                                      final bodyColumn = Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        mainAxisAlignment: MainAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          SizedBox(height: liveHeaderToRack),
                                          SizedBox(
                                            height: rackHeight,
                                            width: double.infinity,
                                            child: ClipRRect(
                                              borderRadius: rackClipRadius,
                                              clipBehavior: Clip.hardEdge,
                                              child: Container(
                                                width: double.infinity,
                                                decoration: const BoxDecoration(
                                                  color: _kRackCardBg,
                                                  border:
                                                      _kRackCardBottomAccentBorder,
                                                  // Bottom radius only — top stays clean.
                                                  borderRadius:
                                                      _kRackCardBottomRadius,
                                                ),
                                                child: Stack(
                                                  children: [
                                                    Positioned.fill(
                                                      child: Padding(
                                                        padding:
                                                            EdgeInsets.fromLTRB(
                                                          rackHorizontalPad,
                                                          rackCardTopPadding,
                                                          rackHorizontalPad,
                                                          rackCardBottomPadding,
                                                        ),
                                                        child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .stretch,
                                                        children: [
                                                          SizedBox(
                                                            height: rackHeaderH,
                                                            child: Row(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .center,
                                                              children: [
                                                                Expanded(
                                                                  child: Text(
                                                                    'My Rack',
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: GoogleFonts
                                                                        .boldonse(
                                                                      fontSize:
                                                                          rackTitleSize,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w400,
                                                                      height: 1.1,
                                                                      color: const Color(
                                                                        0xFF062F35,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                                SizedBox(
                                                                  width:
                                                                      rackMaximizeSize,
                                                                  height:
                                                                      rackMaximizeSize,
                                                                  child: IconButton(
                                                                    onPressed:
                                                                        _openArticleList,
                                                                    tooltip:
                                                                        'Digital Shoes Rack',
                                                                    padding:
                                                                        EdgeInsets
                                                                            .zero,
                                                                    constraints:
                                                                        BoxConstraints(
                                                                      minWidth:
                                                                          rackMaximizeSize,
                                                                      minHeight:
                                                                          rackMaximizeSize,
                                                                    ),
                                                                    icon:
                                                                        SvgPicture
                                                                            .asset(
                                                                      _kMyRackMaximizeSvgAsset,
                                                                      fit: BoxFit
                                                                          .contain,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                          SizedBox(
                                                              height: rackThumbGap),
                                                          Expanded(
                                                            child: _profileDataLoading ||
                                                                    (_rackLoading &&
                                                                        _rackArticles ==
                                                                            null)
                                                              ? const _RackThumbSkeleton()
                                                              : _rackError !=
                                                                      null
                                                                  ? Center(
                                                                      child: Text(
                                                                        _rackError!,
                                                                        textAlign:
                                                                            TextAlign
                                                                                .center,
                                                                        maxLines: 2,
                                                                        overflow:
                                                                            TextOverflow
                                                                                .ellipsis,
                                                                        style:
                                                                            TextStyle(
                                                                          fontSize:
                                                                              rackMutedFontSize,
                                                                          fontWeight:
                                                                              FontWeight.w500,
                                                                          color:
                                                                              _kRackMutedText,
                                                                        ),
                                                                      ),
                                                                    )
                                                                  : () {
                                                                      final filtered =
                                                                          _filteredRackArticles;
                                                                      if ((_rackArticles ==
                                                  null ||
                                              _rackArticles!.isEmpty) &&
                                          _searchQuery.isEmpty) {
                                                                        return Center(
                                                                          child:
                                                                              Text(
                                                                            'Add your first pair to get started!',
                                                                            textAlign:
                                                                                TextAlign.center,
                                                                            style:
                                                                                TextStyle(
                                                                              fontSize:
                                                                                  rackMutedFontSize,
                                                                              fontWeight:
                                                                                  FontWeight.w500,
                                                                              color:
                                                                                  _kRackMutedText,
                                                                            ),
                                                                          ),
                                                                        );
                                                                      }
                                                                      if (filtered
                                                                          .isEmpty) {
                                                                        return Center(
                                                                          child:
                                                                              Text(
                                                                            'No pairs match "$_searchQuery"',
                                                                            textAlign:
                                                                                TextAlign.center,
                                                                            style:
                                                                                TextStyle(
                                                                              fontSize:
                                                                                  rackMutedFontSize,
                                                                              fontWeight:
                                                                                  FontWeight.w500,
                                                                              color:
                                                                                  _kRackMutedText,
                                                                            ),
                                                                          ),
                                                                        );
                                                                      }
                                                                      return Center(
                                                                        child:
                                                                            _RackThumbStrip(
                                                                          articles: filtered
                                                                              .take(3)
                                                                              .toList(),
                                                                          gap: rackThumbStripGap,
                                                                          onOpen:
                                                                              _openArticleDetails,
                                                                          articleImageUrl:
                                                                              _articleImageUrl,
                                                                          articleThumb:
                                                                              _articleThumb,
                                                                        ),
                                                                      );
                                                                    }(),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          SizedBox(height: liveRackToGrid),
                                          Builder(
                                            builder: (context) {
                                              final matched =
                                                  _filteredHomeServices;
                                              final actionCards = matched
                                                  .map(
                                                    (item) => _QuickActionCard(
                                                      label: item.label,
                                                      highlight: item.highlight,
                                                      disabled: item.disabled,
                                                      iconAssetUrl:
                                                          item.iconAsset,
                                                      layoutScale: layoutScale,
                                                      cellHeight: equalBlockH,
                                                      onTap: item.disabled
                                                          ? null
                                                          : () =>
                                                              _openHomeService(
                                                            item.kind,
                                                          ),
                                                    ),
                                                  )
                                                  .toList();

                                              if (actionCards.isEmpty) {
                                                return Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    vertical:
                                                        (12 * layoutScale)
                                                            .clamp(8.0, 16.0),
                                                  ),
                                                  child: Text(
                                                    'No services match "$_searchQuery"',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      fontSize:
                                                          rackMutedFontSize,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: _kRackMutedText,
                                                    ),
                                                  ),
                                                );
                                              }

                                              final rows = <Widget>[];
                                              for (var i = 0;
                                                  i < actionCards.length;
                                                  i += 2) {
                                                if (rows.isNotEmpty) {
                                                  rows.add(
                                                    SizedBox(
                                                      height: liveActionRowGap,
                                                    ),
                                                  );
                                                }
                                                final left = actionCards[i];
                                                final right =
                                                    i + 1 < actionCards.length
                                                        ? actionCards[i + 1]
                                                        : const SizedBox
                                                            .shrink();
                                                rows.add(
                                                  SizedBox(
                                                    height: equalBlockH,
                                                    width: double.infinity,
                                                    child: _HomeActionPairRow(
                                                      gap: sectionGap,
                                                      left: left,
                                                      right: right,
                                                    ),
                                                  ),
                                                );
                                              }
                                              return Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: rows,
                                              );
                                            },
                                          ),
                                        ],
                                      );
                                      if (!searching) {
                                        // Short: scale down if still slightly over.
                                        // Tall: packed heights already ate leftover.
                                        final stillOver = packedHeight() > bodyH + 0.5;
                                        if (stillOver) {
                                          return FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.topCenter,
                                            child: SizedBox(
                                              width: bodyConstraints.maxWidth,
                                              height: packedHeight(),
                                              child: bodyColumn,
                                            ),
                                          );
                                        }
                                        return SizedBox(
                                          height: bodyH,
                                          width: double.infinity,
                                          child: bodyColumn,
                                        );
                                      }
                                      return SingleChildScrollView(
                                        physics: const ClampingScrollPhysics(),
                                        child: bodyColumn,
                                      );
                                    },
                                  ),
                                ),
                              ),
                            SizedBox(height: bottomNavPad),
                          ],
                        ),
                      );
                    },
                  ),
                  // // Floating chatbot entry — pushes [ChatbotPage] for in-app support chat.
                  // Positioned(
                  //   right: isCompact ? 10 : 14,
                  //   bottom: isCompact ? 90 : 60,
                  //   child: Material(
                  //     color: Colors.transparent,
                  //     child: InkWell(
                  //       borderRadius: BorderRadius.circular(40),
                  //       onTap: () {
                  //         Navigator.of(context).push(
                  //           MaterialPageRoute(
                  //             builder: (_) => const ChatbotPage(),
                  //           ),
                  //         );
                  //       },
                  //       child: Container(
                  //         width: fabSize,
                  //         height: fabSize,
                  //         decoration: BoxDecoration(
                  //           shape: BoxShape.circle,
                  //           gradient: LinearGradient(
                  //             begin: const Alignment(1, 0.2),
                  //             end: const Alignment(-0.4, 1),
                  //             colors: [
                  //               AppColors.primary,
                  //               AppColors.footwearHeroEnd,
                  //             ],
                  //           ),
                  //           boxShadow: [
                  //             BoxShadow(
                  //               color: Color(0x1A000000),
                  //               blurRadius: 4,
                  //               offset: Offset(0, 4),
                  //             ),
                  //           ],
                  //         ),
                  //         child: Center(
                  //           child: Padding(
                  //             padding: const EdgeInsets.all(12),
                  //             child: Image.asset(
                  //               'assets/images/allicons/chat.png',
                  //               fit: BoxFit.contain,
                  //             ),
                  //           ),
                  //         ),
                  //       ),
                  //     ),
                  //   ),
                  // ),
                ],
              ),
              ),
            ),
          );
        },
        ),
      ),
    );
  }
}

double _homeHeaderChromeScale(BuildContext context) {
  return _homeWidthScale(context);
}

/// Loads profile + API notification counts for the home header bell.
class _HomeNotificationBellSection extends StatefulWidget {
  const _HomeNotificationBellSection();

  @override
  State<_HomeNotificationBellSection> createState() =>
      _HomeNotificationBellSectionState();
}

class _HomeNotificationBellSectionState
    extends State<_HomeNotificationBellSection> with WidgetsBindingObserver {
  UserNotificationsResult _apiResult = const UserNotificationsResult(items: []);
  Timer? _pollTimer;
  int _lastUnreadCount = 0;
  DateTime? _lastSeenCostUpdateAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadApiNotifications(showNewAlert: false);
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _loadApiNotifications(showNewAlert: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadApiNotifications(showNewAlert: true);
    }
  }

  Future<void> _loadApiNotifications({required bool showNewAlert}) async {
    final result = await fetchUserNotifications();
    if (!mounted) return;

    final hadUnreadIncrease =
        showNewAlert && result.unreadCount > _lastUnreadCount;

    final latestCostUpdate = result.items
        .where((n) => n.isCostApproval && !n.isRead)
        .map((n) => n.updatedAt ?? n.createdAt)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (prev, dt) {
      if (prev == null || dt.isAfter(prev)) return dt;
      return prev;
    });

    final costUpdatedAgain = showNewAlert &&
        latestCostUpdate != null &&
        _lastSeenCostUpdateAt != null &&
        latestCostUpdate.isAfter(_lastSeenCostUpdateAt!);

    setState(() {
      _apiResult = result;
      _lastUnreadCount = result.unreadCount;
      _lastSeenCostUpdateAt = latestCostUpdate ?? _lastSeenCostUpdateAt;
    });

    if ((hadUnreadIncrease || costUpdatedAgain) && mounted) {
      final hasCostAlert =
          result.items.any((n) => n.isCostApproval && !n.isRead);
      if (hasCostAlert) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Darkworkstore updated your service cost. Tap the bell to review.',
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.primaryDark,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } else if (_lastSeenCostUpdateAt == null && latestCostUpdate != null) {
      _lastSeenCostUpdateAt = latestCostUpdate;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileBloc, ProfileState>(
      buildWhen: (prev, curr) =>
          curr is ProfileLoaded ||
          curr is ProfileUpdating ||
          curr is ProfileImageUploading ||
          curr is AddressActionLoading,
      builder: (context, profileState) {
        final profile = profileState is ProfileLoaded
            ? profileState.profile
            : profileState is ProfileUpdating
                ? profileState.profile
                : profileState is ProfileImageUploading
                    ? profileState.profile
                    : profileState is AddressActionLoading
                        ? profileState.profile
                        : null;
        final notificationCount = countAllNotifications(
          profile: profile,
          apiResult: _apiResult,
        );
        return _HomeHeaderBell(
          notificationCount: notificationCount,
          onTap: () async {
            final profileBloc = context.read<ProfileBloc>();
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => BlocProvider.value(
                  value: profileBloc,
                  child: const NotificationsPage(selectedTabIndex: 0),
                ),
              ),
            );
            if (mounted) await _loadApiNotifications(showNewAlert: false);
          },
        );
      },
    );
  }
}

/// Notification bell — top row with greeting (Figma row 1).
class _HomeHeaderBell extends StatelessWidget {
  final VoidCallback onTap;
  final int notificationCount;

  const _HomeHeaderBell({
    required this.onTap,
    this.notificationCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final s = _homeHeaderChromeScale(context);
    final bellSize = (32.0 * s).clamp(28.0, 38.0);
    final bellPadH = (4.0 * s).clamp(3.0, 5.5);
    final bellPadV = (4.0 * s).clamp(3.0, 5.5);
    final bellIconW = (18.0 * s).clamp(16.0, 22.0);
    final bellIconH = bellIconW * (16 / 14);

    final rimW = (1.0 * s).clamp(0.85, 1.25);
    final liftY = (3.0 * s).clamp(2.5, 4.5);

    return GestureDetector(
      onTap: onTap,
      child: RepaintBoundary(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: bellSize,
              height: bellSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.34),
                    Colors.white.withValues(alpha: 0.12),
                  ],
                ),
                border: Border.all(
                  width: rimW,
                  color: Colors.white.withValues(alpha: 0.40),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0A2540).withValues(alpha: 0.18),
                    blurRadius: 8,
                    offset: Offset(0, liftY),
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: bellPadH,
                  vertical: bellPadV,
                ),
                child: Center(
                  child: SvgPicture.asset(
                    _kNotificationBellSvgAsset,
                    width: bellIconW,
                    height: bellIconH,
                    fit: BoxFit.contain,
                    colorFilter: const ColorFilter.mode(
                      _kHeaderIconTint,
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),
            ),
            if (notificationCount > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53935),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1.3),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    notificationCount > 99 ? '99+' : '$notificationCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Figma Frame 241 (2559:289) — profile picker when 3+ switchable profiles.
class _HomeProfileSelectMenu extends StatelessWidget {
  static const double menuWidth = 108;
  static const Color borderTeal = Color(0xFF0F6876);
  static const Color divider = Color.fromRGBO(0, 0, 0, 0.5);

  final List<SwitchableAppProfile> profiles;
  final ValueChanged<String> onSelect;

  const _HomeProfileSelectMenu({
    required this.profiles,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: menuWidth,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderTeal, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < profiles.length; i++) ...[
              _HomeProfileSelectRow(
                profile: profiles[i],
                showDivider: i < profiles.length - 1,
                onTap: () => onSelect(profiles[i].id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HomeProfileSelectRow extends StatelessWidget {
  final SwitchableAppProfile profile;
  final bool showDivider;
  final VoidCallback onTap;

  const _HomeProfileSelectRow({
    required this.profile,
    required this.showDivider,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage =
        profile.imageUrl != null && profile.imageUrl!.isNotEmpty;
    final letter =
        profile.name.isNotEmpty ? profile.name[0].toUpperCase() : 'U';
    // Figma: 24px avatars on first rows, 26px on later — use 24 for consistency.
    const avatarSize = 24.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: showDivider
                ? const Border(
                    bottom: BorderSide(
                      color: _HomeProfileSelectMenu.divider,
                      width: 1,
                    ),
                  )
                : null,
          ),
          child: Row(
            children: [
              SizedBox(
                width: avatarSize,
                height: avatarSize,
                child: CircleAvatar(
                  radius: avatarSize / 2,
                  backgroundColor: const Color(0xFFE8F4F6),
                  backgroundImage:
                      hasImage ? NetworkImage(profile.imageUrl!) : null,
                  child: hasImage
                      ? null
                      : Text(
                          letter,
                          style: GoogleFonts.montserrat(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _HomeProfileSelectMenu.borderTeal,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: Colors.black,
                    height: 1.0,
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

/// Profile avatar beside location — current large, up to 2 others small.
/// With 3+ profiles, tapping the cluster opens Figma Frame 241 picker.
class _HomeProfileAvatarStack extends StatefulWidget {
  final UserProfile? profile;
  final bool loading;
  final VoidCallback onTapCurrent;
  final void Function(String profileId)? onTapOther;

  const _HomeProfileAvatarStack({
    required this.profile,
    required this.onTapCurrent,
    this.loading = false,
    this.onTapOther,
  });

  @override
  State<_HomeProfileAvatarStack> createState() =>
      _HomeProfileAvatarStackState();
}

class _HomeProfileAvatarStackState extends State<_HomeProfileAvatarStack> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _menuEntry;

  bool get _menuOpen => _menuEntry != null;

  @override
  void didUpdateWidget(covariant _HomeProfileAvatarStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading && _menuOpen) _removeMenu();
  }

  @override
  void dispose() {
    _removeMenu();
    super.dispose();
  }

  void _removeMenu() {
    _menuEntry?.remove();
    _menuEntry = null;
  }

  void _closeMenu() {
    if (!_menuOpen) return;
    _removeMenu();
    if (mounted) setState(() {});
  }

  void _openMenu({
    required List<SwitchableAppProfile> profiles,
    required String activeId,
  }) {
    _removeMenu();
    final overlay = Overlay.of(context);
    _menuEntry = OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeMenu,
                child: const ColoredBox(color: Colors.transparent),
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(4, 8),
              child: _HomeProfileSelectMenu(
                profiles: profiles,
                onSelect: (profileId) {
                  _closeMenu();
                  if (profileId == activeId) {
                    widget.onTapCurrent();
                    return;
                  }
                  widget.onTapOther?.call(profileId);
                },
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_menuEntry!);
    setState(() {});
  }

  void _toggleMenu({
    required List<SwitchableAppProfile> profiles,
    required String activeId,
  }) {
    if (_menuOpen) {
      _closeMenu();
    } else {
      _openMenu(profiles: profiles, activeId: activeId);
    }
  }

  Widget _avatarRing({
    required double radius,
    required String? imageUrl,
    required String name,
  }) {
    final url = imageUrl;
    final hasImage = url != null && url.isNotEmpty;
    final letter = name.isNotEmpty ? name[0].toUpperCase() : 'U';
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white24,
        backgroundImage: hasImage ? NetworkImage(url) : null,
        child: hasImage
            ? null
            : Text(
                letter,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: (radius * 0.85).clamp(10.0, 18.0),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _homeHeaderChromeScale(context);
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final rLarge = ((narrow ? 22.0 : 24.0) * s).clamp(20.0, 26.0);
    final rSmall = ((narrow ? 10.0 : 11.0) * s).clamp(9.0, 13.0);

    if (widget.loading) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _HomeSkeletonBone(
            width: rLarge * 2,
            height: rLarge * 2,
            radius: rLarge,
            color: Colors.white.withValues(alpha: 0.28),
          ),
          const SizedBox(width: 6),
          _HomeSkeletonBone(
            width: rSmall * 2,
            height: rSmall * 2,
            radius: rSmall,
            color: Colors.white.withValues(alpha: 0.28),
          ),
        ],
      );
    }

    if (widget.profile == null) {
      return GestureDetector(
        onTap: widget.onTapCurrent,
        behavior: HitTestBehavior.opaque,
        child: _avatarRing(radius: rLarge, imageUrl: null, name: ''),
      );
    }

    final all = switchableProfilesOf(widget.profile!);
    final activeId = widget.profile!.isSelfActive
        ? kSelfProfileId
        : widget.profile!.activeProfileId;
    final current = all.firstWhere(
      (p) => p.id == activeId,
      orElse: () => all.first,
    );
    final others = all.where((p) => p.id != current.id).take(2).toList();
    final useSelectMenu = all.length >= 3;

    void onClusterTap() {
      if (useSelectMenu) {
        _toggleMenu(profiles: all, activeId: current.id);
      } else {
        widget.onTapCurrent();
      }
    }

    void onOtherTap(String id) {
      if (useSelectMenu) {
        _toggleMenu(profiles: all, activeId: current.id);
      } else {
        widget.onTapOther?.call(id);
      }
    }

    if (others.isEmpty) {
      return CompositedTransformTarget(
        link: _layerLink,
        child: GestureDetector(
          onTap: onClusterTap,
          behavior: HitTestBehavior.opaque,
          child: _avatarRing(
            radius: rLarge,
            imageUrl: current.imageUrl,
            name: current.name,
          ),
        ),
      );
    }

    final width = rLarge * 2 + rSmall * 1.15;
    final height = rLarge * 2 + 6;

    return CompositedTransformTarget(
      link: _layerLink,
      child: Transform.translate(
        offset: const Offset(-8, 6),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: -10,
                top: 2,
                child: GestureDetector(
                  onTap: () => onOtherTap(others[0].id),
                  child: _avatarRing(
                    radius: rSmall,
                    imageUrl: others[0].imageUrl,
                    name: others[0].name,
                  ),
                ),
              ),
              if (others.length > 1)
                Positioned(
                  right: -12,
                  bottom: -2,
                  child: GestureDetector(
                    onTap: () => onOtherTap(others[1].id),
                    child: _avatarRing(
                      radius: rSmall,
                      imageUrl: others[1].imageUrl,
                      name: others[1].name,
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                bottom: 0,
                child: GestureDetector(
                  onTap: onClusterTap,
                  child: _avatarRing(
                    radius: rLarge,
                    imageUrl: current.imageUrl,
                    name: current.name,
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

class _HomeTopCard extends StatelessWidget {
  final String userName;
  final String currentAddress;
  final String pairsInRackDisplay;
  final String pairsDonatedDisplay;
  final String pairsSoldDisplay;
  final String pairsInCareDisplay;
  final bool statsLoading;
  final bool pairsInRackLoading;
  final bool contentLoading;
  final Future<void> Function() onLocationTap;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final VoidCallback onSearchDismissKeyboard;
  final double layoutScale;

  const _HomeTopCard({
    required this.userName,
    required this.currentAddress,
    required this.pairsInRackDisplay,
    required this.pairsDonatedDisplay,
    required this.pairsSoldDisplay,
    required this.pairsInCareDisplay,
    required this.statsLoading,
    required this.pairsInRackLoading,
    required this.contentLoading,
    required this.onLocationTap,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchDismissKeyboard,
    this.layoutScale = 1.0,
  });

  /// Single-line location for the home header (extra address parts hidden).
  static String _addressLineForHome(String raw) {
    final s = raw.replaceFirst(RegExp(r'^📍\s*'), '').trim();
    final cleanedSegments = s
        .split(',')
        .map((e) => e.trim())
        .where(
          (e) =>
              e.isNotEmpty &&
              e.toLowerCase() != 'null' &&
              e.toLowerCase() != 'undefined',
        )
        .toList();
    if (cleanedSegments.isEmpty) return 'Fetching location…';
    // One row: show at most the first two short parts; rest stay hidden.
    return cleanedSegments.take(2).join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;
    final compact = width < 360;
    final headerScaleX = _homeHeaderScaleXForWidth(width);
    final s = layoutScale;
    final deviceIconScale =
        (shortestSide / _kHomeDesignWidth).clamp(0.82, 1.0).toDouble();
    final locationIconSize = (20 * s * deviceIconScale).clamp(15.0, 28.0);
    // No placeholder name: until the real name is known, show the skeleton.
    final greetingName = userName.trim();
    final greetingLoading = contentLoading || greetingName.isEmpty;
    final horizontal = Responsive.horizontalPaddingOf(context);
    final headerHorizontal = (horizontal - 2).clamp(14.0, horizontal);
    final addressLine = _addressLineForHome(currentAddress);
    // home.png is a rounded card with drop-shadow on black. Bleed past that
    // inset so teal fills the header edge-to-edge (no dark top/corner gaps).
    final imageBleed = (width * 0.055).clamp(18.0, 36.0);
    final statusTop = MediaQuery.paddingOf(context).top;
    // Keep content clear of the status bar; on web (padding ≈ 0) use a tight inset.
    final topPad = statusTop + (20 * layoutScale).clamp(14.0, 24.0);
    final bottomPad = (26 * layoutScale).clamp(16.0, 32.0);
    final searchBarH = _homeSearchBarHeight(context, s);
    const headerRadius = BorderRadius.only(
      bottomLeft: Radius.circular(_kHomeHeaderBottomRadius),
      bottomRight: Radius.circular(_kHomeHeaderBottomRadius),
    );
    return ClipRRect(
      borderRadius: headerRadius,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: headerRadius,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.footwearHeroMid,
                    AppColors.footwearHeroStart,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -imageBleed,
            left: -imageBleed * 0.65,
            right: -imageBleed * 0.65,
            bottom: -imageBleed * 0.4,
            child: Transform.scale(
              // Crop transparent side pixels / card corners from the header asset.
              scaleX: headerScaleX,
              scaleY: 1.12,
              alignment: Alignment.center,
              child: Image.asset(
                _kHomeHeaderBgAsset,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                // Source is 1816px wide; decode near screen width instead.
                cacheWidth: (MediaQuery.sizeOf(context).width *
                        MediaQuery.devicePixelRatioOf(context) *
                        1.3)
                    .clamp(400.0, 1816.0)
                    .round(),
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => Image.asset(
                  'assets/images/bg.png',
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                ),
              ),
            ),
          ),
            Padding(
              padding: EdgeInsets.fromLTRB(0, topPad, 0, bottomPad),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: headerHorizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: greetingLoading
                              ? Align(
                                  alignment: Alignment.centerLeft,
                                  child: _HomeSkeletonBone(
                                    width: 168,
                                    height: ((compact ? 46.0 : 48.0) * s)
                                        .clamp(13.0, 23.0),
                                    radius: 8,
                                    color: Colors.white.withValues(alpha: 0.28),
                                  ),
                                )
                              : Text(
                                  'Hello, $greetingName!',
                                  textAlign: TextAlign.left,
                                  style: GoogleFonts.boldonse(
                                    fontSize: ((compact ? 46.0 : 48.0) * s)
                                        .clamp(13.0, 23.0),
                                    fontWeight: FontWeight.w400,
                                    color: _kOnHeaderText,
                                    height: 1.1,
                                  ),
                                ),
                        ),
                        const _HomeNotificationBellSection(),
                      ],
                    ),
                    SizedBox(height: (8 * s).clamp(4.0, 14.0)),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: onLocationTap,
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: EdgeInsets.only(
                                    top: (1.5 * s).clamp(1.0, 3.0),
                                  ),
                                  child: SizedBox(
                                    width: locationIconSize,
                                    height: locationIconSize,
                                    child: SvgPicture.asset(
                                      _kHomeMapPinSvgAsset,
                                      fit: BoxFit.contain,
                                      colorFilter: const ColorFilter.mode(
                                        _kHeaderIconTint,
                                        BlendMode.srcIn,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: (12 * s).clamp(8.0, 14.0)),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Line 1: Home + arrow
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Text(
                                            'Home',
                                            style: GoogleFonts.montserrat(
                                              fontSize: (14 * s).clamp(
                                                10.0,
                                                14.0,
                                              ),
                                              fontWeight: FontWeight.w600,
                                              color: _kOnHeaderText,
                                              height: 1.15,
                                            ),
                                          ),
                                          SizedBox(
                                            width: (4 * s).clamp(2.0, 4.0),
                                          ),
                                          SizedBox(
                                            width: (14 * s).clamp(10.0, 14.0),
                                            height: (14 * s).clamp(10.0, 14.0),
                                            child: Image.network(
                                              FigmaHomeAssets.chevronRight,
                                              fit: BoxFit.contain,
                                              color: _kHeaderIconTint,
                                              colorBlendMode: BlendMode.srcIn,
                                              errorBuilder: (_, _, _) => Icon(
                                                Icons.chevron_right_rounded,
                                                size: (16 * s).clamp(
                                                  11.0,
                                                  16.0,
                                                ),
                                                color: _kOnHeaderText,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: (3 * s).clamp(2.0, 5.0)),
                                      // Line 2: location only (single row)
                                      contentLoading
                                          ? _HomeSkeletonBone(
                                              width: 140,
                                              height: ((compact ? 13.0 : 14.0) *
                                                      s)
                                                  .clamp(10.0, 15.0),
                                              radius: 6,
                                              color: Colors.white
                                                  .withValues(alpha: 0.28),
                                            )
                                          : Text(
                                              addressLine,
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.left,
                                              style: GoogleFonts.montserrat(
                                                fontSize:
                                                    ((compact ? 13.0 : 14.0) *
                                                            s)
                                                        .clamp(10.0, 15.0),
                                                fontWeight: FontWeight.w400,
                                                color: _kOnHeaderTextMuted,
                                                height: 1.2,
                                              ),
                                            ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: (4 * s).clamp(3.0, 8.0)),
                            BlocBuilder<ProfileBloc, ProfileState>(
                              buildWhen: (prev, curr) =>
                                  curr is ProfileLoaded ||
                                  curr is ProfileUpdating ||
                                  curr is ProfileImageUploading ||
                                  curr is AddressActionLoading,
                          builder: (context, profileState) {
                            final profile = profileState is ProfileLoaded
                                ? profileState.profile
                                : profileState is ProfileUpdating
                                ? profileState.profile
                                : profileState is ProfileImageUploading
                                ? profileState.profile
                                : profileState is AddressActionLoading
                                ? profileState.profile
                                : null;
                            return _HomeProfileAvatarStack(
                              profile: profile,
                              loading: contentLoading,
                              onTapCurrent: () {
                                final profileBloc = context.read<ProfileBloc>();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider.value(
                                      value: profileBloc,
                                      child: const ProfilePage(),
                                    ),
                                  ),
                                );
                              },
                              onTapOther: (profileId) async {
                                final tokenResult =
                                    await sl<GetValidAccessToken>().call();
                                if (!context.mounted) return;
                                tokenResult.fold(
                                  (_) {},
                                  (token) {
                                    context.read<ProfileBloc>().add(
                                          ActiveProfileSwitchRequested(
                                            accessToken: token,
                                            profileId: profileId,
                                          ),
                                        );
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),
                    SizedBox(height: _homeLocationToSearchGap(context, s)),
                    // Same chrome as CareMyPair `_SearchBar` (gradient ring +
                    // soft shadow + white pill) — home keeps clear + filter only.
                    Container(
                      height: searchBarH,
                      padding: const EdgeInsets.all(1.2),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Color(0xFF0F6876), Color(0xFF09E0FF)],
                        ),
                        borderRadius: BorderRadius.circular(100),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x22000000),
                            blurRadius: 6,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Row(
                            children: [
                              SvgPicture.asset(
                                'assets/images/search.svg',
                                width: 22,
                                height: 22,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: searchController,
                                  focusNode: searchFocusNode,
                                  autofocus: false,
                                  textInputAction: TextInputAction.search,
                                  textAlignVertical: TextAlignVertical.center,
                                  // Don't scroll the hero away when IME opens.
                                  scrollPadding: EdgeInsets.zero,
                                  // Keyboard only while this field is focused;
                                  // Enter / outside tap closes it.
                                  onSubmitted: (_) => onSearchDismissKeyboard(),
                                  onTapOutside: (_) =>
                                      onSearchDismissKeyboard(),
                                  style: GoogleFonts.montserrat(
                                    fontSize: (16.0 * s).clamp(13.0, 17.0),
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w400,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    isCollapsed: false,
                                    filled: false,
                                    fillColor: Colors.transparent,
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                    ),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    errorBorder: InputBorder.none,
                                    focusedErrorBorder: InputBorder.none,
                                    hintText: 'Search',
                                    hintStyle: GoogleFonts.montserrat(
                                      color: Colors.black.withValues(
                                        alpha: 0.34,
                                      ),
                                      fontSize: (16.0 * s).clamp(13.0, 17.0),
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: searchController,
                                builder: (_, value, _) {
                                  if (value.text.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return GestureDetector(
                                    onTap: () {
                                      searchController.clear();
                                      onSearchDismissKeyboard();
                                    },
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: Colors.black.withValues(
                                        alpha: 0.34,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: (_kHomeHeaderSearchToStats * s).clamp(22.0, 40.0),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: (5 * s).clamp(3.0, 8.0),
                            ),
                            child: _StatItem(
                              value: pairsInRackDisplay,
                              labelLine1: 'Pairs in',
                              labelLine2: 'your rack',
                              loading: pairsInRackLoading,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: (5 * s).clamp(3.0, 8.0),
                            ),
                            child: _StatItem(
                              value: pairsDonatedDisplay,
                              labelLine1: 'Pairs',
                              labelLine2: 'Donated',
                              loading: statsLoading,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: (5 * s).clamp(3.0, 8.0),
                            ),
                            child: _StatItem(
                              value: pairsSoldDisplay,
                              labelLine1: 'Pairs',
                              labelLine2: 'Sold',
                              loading: statsLoading,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: (5 * s).clamp(3.0, 8.0),
                            ),
                            child: _StatItem(
                              value: pairsInCareDisplay,
                              labelLine1: 'Pairs in',
                              labelLine2: 'Care',
                              loading: statsLoading,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      height: (_kHomeHeaderStatsToBottom * s).clamp(10.0, 18.0),
                    ),
                    const Center(child: _CarbonCreditsChip()),
                  ],
                ),
              ),
            ),
          ],
        ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String value;
  final String labelLine1;
  final String labelLine2;
  final bool loading;

  const _StatItem({
    required this.value,
    required this.labelLine1,
    required this.labelLine2,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = _homeLayoutScale(context);
    final narrow = MediaQuery.sizeOf(context).width < _kHomeDesignWidth * 0.88;
    final valueSize = ((narrow ? 22.0 : 26.0) * s).clamp(18.0, 28.0);
    final labelSize = (11.5 * s).clamp(9.0, 12.0);
    final labelStyle = GoogleFonts.montserrat(
      fontSize: labelSize,
      fontWeight: FontWeight.w500,
      color: _kOnHeaderTextMuted,
      height: 1.15,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  _HomeSkeletonBone(
                    width: (valueSize * 1.35).clamp(28.0, 40.0),
                    height: valueSize * 0.85,
                    radius: 6,
                    color: Colors.white.withValues(alpha: 0.28),
                  )
                else
                  Text(
                    value,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.boldonse(
                      fontSize: valueSize,
                      fontWeight: FontWeight.w400,
                      color: _kOnHeaderText,
                      height: 1,
                    ),
                  ),
                SizedBox(height: (7 * s).clamp(4.0, 10.0)),
                Text(
                  labelLine1,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: labelStyle,
                ),
                Text(
                  labelLine2,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: labelStyle,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Soft pulsing placeholder used instead of circular loaders while API data loads.
class _HomeSkeletonBone extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  final Color color;

  const _HomeSkeletonBone({
    required this.width,
    required this.height,
    this.radius = 8,
    this.color = const Color(0xFFB7C9CE),
  });

  @override
  State<_HomeSkeletonBone> createState() => _HomeSkeletonBoneState();
}

class _HomeSkeletonBoneState extends State<_HomeSkeletonBone>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 0.85).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// My Rack preview skeleton — matches thumb strip layout (no spinner).
class _RackThumbSkeleton extends StatelessWidget {
  const _RackThumbSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.hasBoundedWidth
            ? math.max(0.0, constraints.maxWidth)
            : 0.0;
        final maxH = constraints.hasBoundedHeight
            ? math.max(0.0, constraints.maxHeight)
            : 0.0;
        if (maxW <= 0 || maxH <= 0) return const SizedBox.shrink();

        final gap = math.min((maxW * 0.04).clamp(4.0, 14.0).toDouble(), maxW / 4);
        final thumbW =
            math.max(0.0, (maxW - (gap * 2)) / 3).clamp(0.0, 120.0).toDouble();
        final thumbH = math.min(maxH, 96.0);
        return Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) SizedBox(width: gap),
                _HomeSkeletonBone(
                  width: thumbW,
                  height: thumbH,
                  radius: 10,
                  color: const Color(0xFFB7C9CE),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Horizontal rack preview: small logical thumb size + [BoxFit.contain] so
/// varied aspect ratios and future uploads are not cropped at the sides.
class _RackThumbStrip extends StatelessWidget {
  const _RackThumbStrip({
    required this.articles,
    required this.gap,
    required this.onOpen,
    required this.articleImageUrl,
    required this.articleThumb,
  });

  final List<Article> articles;
  final double gap;
  final void Function(Article article) onOpen;
  final String Function(String?) articleImageUrl;
  final Widget Function(String url) articleThumb;

  @override
  Widget build(BuildContext context) {
    if (articles.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final fitCount = articles.length <= 3 ? articles.length : 3;
        final visible = articles.take(fitCount).toList();
        final maxW = constraints.hasBoundedWidth
            ? math.max(0.0, constraints.maxWidth)
            : 0.0;
        final maxH = constraints.hasBoundedHeight
            ? math.max(0.0, constraints.maxHeight)
            : 0.0;
        if (maxW <= 0 || maxH <= 0 || visible.isEmpty) {
          return const SizedBox.shrink();
        }

        final gapSlots = math.max(0, visible.length - 1);
        final safeGap = gapSlots == 0
            ? 0.0
            : math.min(gap.clamp(4.0, 14.0).toDouble(), maxW / gapSlots);
        final radius = BorderRadius.circular(
          (12 * (gap / 10)).clamp(8.0, 12.0).toDouble(),
        );
        final cellW = gapSlots == 0
            ? maxW
            : math.max(0.0, (maxW - safeGap * gapSlots) / visible.length);
        // Keep thumbs shorter than the strip so they don’t fill the card edge-to-edge.
        // Floor at 40 only when the slot is at least that tall — clamp throws if
        // the lower bound is above the available height (short Chrome windows).
        final preferred = math.min(maxH * 0.82, cellW * 0.78);
        final cellH = preferred.clamp(math.min(40.0, maxH), maxH).toDouble();

        return Align(
          alignment: Alignment.center,
          child: SizedBox(
            height: cellH,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (int i = 0; i < visible.length; i++) ...[
                  if (i > 0) SizedBox(width: safeGap),
                  SizedBox(
                    width: cellW,
                    height: cellH,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => onOpen(visible[i]),
                        borderRadius: radius,
                        child: ClipRRect(
                          borderRadius: radius,
                          child: articleThumb(
                            articleImageUrl(visible[i].thumbnailImage),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Rent / Rehome labels: two lines that scale down instead of overflowing.
class _PairActionLabel extends StatelessWidget {
  const _PairActionLabel({
    required this.label,
    required this.fontSize,
    required this.color,
    this.lineGap = 2,
  });

  final String label;
  final double fontSize;
  final Color color;
  final double lineGap;

  @override
  Widget build(BuildContext context) {
    final parts = label.split('\n');
    final line1 = parts.isNotEmpty ? parts.first : label;
    final line2 = parts.length > 1 ? parts[1] : '';
    final style = GoogleFonts.boldonse(
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      color: color,
      height: 1.28,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          line1,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
        if (line2.isNotEmpty) ...[
          SizedBox(height: lineGap),
          Text(
            line2,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ],
      ],
    );
  }
}

class _HomeActionPairRow extends StatelessWidget {
  const _HomeActionPairRow({
    required this.gap,
    required this.left,
    required this.right,
  });

  final double gap;
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        SizedBox(width: gap.clamp(8.0, 16.0)),
        Expanded(child: right),
      ],
    );
  }
}

class _CarbonCreditsChip extends StatelessWidget {
  const _CarbonCreditsChip();

  Future<void> _openCarbonCreditsPopup(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const _CarbonCreditsPopup(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _homeLayoutScale(context);
    final labelSize = (14 * s).clamp(11.0, 15.0);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openCarbonCreditsPopup(context),
        borderRadius: BorderRadius.circular(100),
        child: Ink(
          padding: EdgeInsets.fromLTRB(
            (12 * s).clamp(10.0, 16.0),
            (4 * s).clamp(3.0, 6.0),
            (16 * s).clamp(12.0, 20.0),
            (4 * s).clamp(3.0, 6.0),
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            gradient: const LinearGradient(
              begin: Alignment(0.85, 0.41),
              end: Alignment(-0.30, 1.29),
              colors: [Color(0xFFAFEDD6), Color(0xFF09DFFF)],
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: (16 * s).clamp(14.0, 20.0),
                height: (20 * s).clamp(16.0, 24.0),
                child: SvgPicture.asset(
                  _kCarbonCreditsLeafAsset,
                  fit: BoxFit.contain,
                  colorFilter: const ColorFilter.mode(
                    Colors.black,
                    BlendMode.srcIn,
                  ),
                ),
              ),
              SizedBox(width: (8 * s).clamp(6.0, 10.0)),
              Text(
                'Eco credit',
                style: GoogleFonts.montserrat(
                  color: Colors.black,
                  fontSize: labelSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CarbonCreditsPopup extends StatelessWidget {
  const _CarbonCreditsPopup();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment(0.85, 0.41),
                  end: Alignment(-0.30, 1.29),
                  colors: [Color(0xFFAFEDD6), Color(0xFF09DFFF)],
                ),
              ),
              alignment: Alignment.center,
              child: SvgPicture.asset(
                _kCarbonCreditsLeafAsset,
                width: 28,
                height: 32,
                colorFilter: const ColorFilter.mode(
                  Color(0xFF062F35),
                  BlendMode.srcIn,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Eco credit',
              textAlign: TextAlign.center,
              style: GoogleFonts.boldonse(
                color: const Color(0xFF062F35),
                fontSize: 20,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Earn eco credits by caring for, repairing, and giving your footwear a second life with GetMyPair.',
              textAlign: TextAlign.center,
              style: GoogleFonts.montserrat(
                color: const Color(0xFF5C6E73),
                fontSize: 14,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(100),
                  gradient: const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xFF063239), Color(0xFF0CADC5)],
                  ),
                ),
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                  child: Text(
                    'Got it',
                    style: GoogleFonts.boldonse(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Original thrift artwork peaks around alpha 64. Scale it to solid so the
/// same icon paints in the tile color instead of looking faded.
List<double> _solidIconTint(Color color) {
  const alphaScale = 255 / 64;
  // Translation column is 0–255, not 0–1.
  final r = color.r * 255.0;
  final g = color.g * 255.0;
  final b = color.b * 255.0;
  return <double>[
    0, 0, 0, 0, r,
    0, 0, 0, 0, g,
    0, 0, 0, 0, b,
    0, 0, 0, alphaScale, 0,
  ];
}

class _QuickActionCard extends StatelessWidget {
  final String label;
  final String? iconAssetUrl;
  final double? cellHeight;
  final double layoutScale;
  final bool highlight;
  final bool disabled;
  final VoidCallback? onTap;

  const _QuickActionCard({
    required this.label,
    this.iconAssetUrl,
    this.cellHeight,
    this.layoutScale = 1.0,
    this.highlight = false,
    this.disabled = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isTwoLine = label.contains('\n');
    final textColor = disabled
        ? const Color(0xFF9AABB0)
        : highlight
            ? Colors.white
            : _kQuickActionMutedText;
    final cardRadius = _homeScaled(12, layoutScale);

    return Material(
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(cardRadius),
        child: Ink(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            color: _kQuickActionMutedBg,
            gradient: highlight
                ? const LinearGradient(
                    begin: Alignment(1, 0.5),
                    end: Alignment(0, 0.5),
                    colors: [
                      Color(0xFF0CADC5),
                      Color(0xFF063239),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(cardRadius),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final h = constraints.maxHeight > 0
                  ? constraints.maxHeight
                  : (cellHeight ?? 0);
              final w = constraints.maxWidth;
              if (h <= 0 || w <= 0) return const SizedBox.shrink();

              // Responsive to card/screen: icon & type scale with available space.
              final padH = (w * 0.10).clamp(10.0, 20.0);
              final padV = (h * 0.12).clamp(6.0, 14.0);
              final innerH = math.max(18.0, h - padV * 2);
              final innerW = math.max(18.0, w - padH * 2);
              final iconMin = _homeScaled(28, layoutScale).clamp(26.0, 34.0);
              final iconMax = _homeScaled(56, layoutScale).clamp(48.0, 64.0);
              final iconSize = math
                  .min(innerH * 0.82, innerW * 0.42)
                  .clamp(iconMin, iconMax)
                  .toDouble();
              final gap = (innerW * 0.06).clamp(6.0, 14.0);
              final fontMin = _homeScaled(11, layoutScale).clamp(10.0, 13.0);
              final fontMax = _homeScaled(17, layoutScale).clamp(15.0, 18.0);
              final fontSize =
                  (innerH * 0.30).clamp(fontMin, fontMax).toDouble();
              final lineGap = (innerH * 0.08).clamp(4.0, 12.0);

              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: padH,
                  vertical: padV,
                ),
                child: Align(
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: iconSize,
                        height: iconSize,
                        child: _buildActionIcon(textColor, iconSize),
                      ),
                      SizedBox(width: gap),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.max(48.0, innerW - iconSize - gap),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: isTwoLine
                              ? _PairActionLabel(
                                  label: label,
                                  fontSize: fontSize,
                                  color: textColor,
                                  lineGap: lineGap,
                                )
                              : Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.boldonse(
                                    fontSize: fontSize,
                                    fontWeight: FontWeight.w400,
                                    color: textColor,
                                    height: 1.08,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildActionIcon(Color textColor, double size) {
    final source = iconAssetUrl;
    if (source == null || source.isEmpty) {
      return Icon(
        Icons.widgets_outlined,
        size: size * 0.85,
        color: textColor,
      );
    }

    if (source.startsWith('http://') || source.startsWith('https://')) {
      return Image.network(
        source,
        width: size,
        height: size,
        fit: BoxFit.contain,
        color: textColor,
        colorBlendMode: BlendMode.srcIn,
        errorBuilder: (_, _, _) =>
            Icon(Icons.widgets_outlined, size: size * 0.85, color: textColor),
      );
    }

    final lower = source.toLowerCase();
    if (lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp')) {
      final image = Image.asset(
        source,
        width: size,
        height: size,
        fit: BoxFit.contain,
        color: source == _kThriftStoreIconAsset ? null : textColor,
        colorBlendMode:
            source == _kThriftStoreIconAsset ? null : BlendMode.srcIn,
        errorBuilder: (_, _, _) =>
            Icon(Icons.widgets_outlined, size: size * 0.85, color: textColor),
      );
      // Keep the original artwork. Its pixels are only ~25% opaque, so a
      // normal tint stays pale. Scale that alpha up and paint the tile color.
      if (source == _kThriftStoreIconAsset) {
        return ColorFiltered(
          colorFilter: ColorFilter.matrix(_solidIconTint(textColor)),
          child: image,
        );
      }
      return image;
    }

    return SvgPicture.asset(
      source,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(textColor, BlendMode.srcIn),
    );
  }
}
