import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../features/auth/domain/usecases/get_valid_access_token.dart';
import '../../../../injection_container.dart';
import '../../domain/entities/payment.dart';
import '../../domain/usecases/payment_usecases.dart';
import '../bloc/payment_bloc.dart';
import '../services/payment_analytics.dart';
import '../services/payment_external_launcher.dart';
import '../utils/cart_navigation.dart';
import '../utils/payment_amount_formatter.dart';
import '../widgets/payment_loader.dart';
import '../widgets/payment_page_shell.dart';
import 'payment_failed_page.dart';
import 'payment_success_page.dart';

/// Zoho Checkout — in-app WebView on mobile, external browser on web.
///
/// Client-side URL/text signals only trigger a backend verify. The success
/// page opens only when the server reports verified/paid.
class PaymentCheckoutPage extends StatefulWidget {
  final String checkoutUrl;
  final String orderId;
  final String paymentId;
  final String serviceRequestId;
  final double amount;
  final VoidCallback? onZohoUnavailable;

  /// True when this page was pushed from the Cart — closing it then simply goes
  /// back (and the Cart refreshes) instead of opening a second Cart on top.
  final bool openedFromCart;

  const PaymentCheckoutPage({
    super.key,
    required this.checkoutUrl,
    required this.orderId,
    required this.paymentId,
    required this.serviceRequestId,
    required this.amount,
    this.onZohoUnavailable,
    this.openedFromCart = false,
  });

  @override
  State<PaymentCheckoutPage> createState() => _PaymentCheckoutPageState();
}

class _PaymentCheckoutPageState extends State<PaymentCheckoutPage>
    with WidgetsBindingObserver {
  WebViewController? _webController;
  bool _pageLoaded = false;
  bool _zohoFallbackTriggered = false;
  bool _handledSuccess = false;
  bool _handledFailure = false;
  bool _launchedExternalWallet = false;
  bool _verifyInFlight = false;

  /// Zoho reported / redirected as paid — Zoho's own page is hidden and the app
  /// confirms with the server before showing the app success screen.
  bool _confirming = false;

  /// Confirmation took long; show "don't pay again" help instead of a spinner.
  bool _confirmStalled = false;
  bool _confirmLoopRunning = false;

  /// User pressed close / back — one last status check before leaving.
  bool _closing = false;
  bool _callbackPinged = false;
  Timer? _loadTimeout;
  Timer? _statusPollTimer;
  String? _accessToken;
  late final Set<String> _allowedHosts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _allowedHosts = _buildAllowedHosts(widget.checkoutUrl);
    PaymentAnalytics.checkoutOpened(widget.orderId);
    unawaited(_prepareTokenAndPoll());
    if (kIsWeb) {
      _openExternal();
    } else {
      _initWebView();
      _startLoadTimeout();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // GPay / PhonePe / UPI: user leaves app → pays → returns here.
    if (state == AppLifecycleState.resumed &&
        !_handledSuccess &&
        !_handledFailure &&
        (_launchedExternalWallet || kIsWeb)) {
      unawaited(_onReturnedFromWallet());
    }
  }

  Future<void> _onReturnedFromWallet() async {
    if (_handledSuccess || _handledFailure || !mounted) return;

    // Zoho's "payment successful" page is only a hint: hide it right away and
    // confirm with the server before showing the app success screen.
    if (await _pageShowsZohoSuccess()) {
      _beginConfirming();
      return;
    }

    for (var i = 0; i < 5; i++) {
      if (!mounted || _handledSuccess || _handledFailure) return;
      await _verifyThenNavigate(forceVerify: true);
      if (_handledSuccess || _handledFailure) return;
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
  }

  Future<String?> _ensureToken() async {
    final existing = _accessToken;
    if (existing != null) return existing;
    final tokenResult = await sl<GetValidAccessToken>().call();
    return tokenResult.fold((_) => null, (token) {
      _accessToken = token;
      return token;
    });
  }

  Future<void> _prepareTokenAndPoll() async {
    final token = await _ensureToken();
    if (!mounted || token == null) return;
    _startStatusPoll();
  }

  void _startStatusPoll({Duration every = const Duration(seconds: 3)}) {
    _statusPollTimer?.cancel();
    _statusPollTimer = Timer.periodic(every, (_) {
      unawaited(_onPollTick());
    });
  }

  Future<void> _onPollTick() async {
    if (_handledSuccess || _handledFailure || !mounted) return;
    // Zoho's single-page checkout can flip to "Payment successful" without any
    // navigation event — catch it here so its message never stays on screen.
    if (!_confirming && await _pageShowsZohoSuccess()) {
      _beginConfirming();
      return;
    }
    await _verifyThenNavigate();
  }

  /// Navigates to success only when the backend confirms payment.
  Future<void> _verifyThenNavigate({bool forceVerify = false}) async {
    if (_handledSuccess || _handledFailure || !mounted || _verifyInFlight) {
      return;
    }
    _verifyInFlight = true;
    try {
      final token = await _ensureToken();
      if (token == null || !mounted) return;

      final result = forceVerify
          ? await sl<VerifyPayment>()(
              accessToken: token,
              orderId: widget.orderId,
            )
          : await sl<RefreshPaymentStatus>()(
              accessToken: token,
              orderId: widget.orderId,
              refreshFromZoho: true,
            );

      if (!mounted || _handledSuccess || _handledFailure) return;
      if (result.verified || result.payment.isSuccess) {
        await _goToAppSuccess(result.payment);
      } else if (result.payment.isFailed) {
        _goToFailed(result.payment.failureReason);
      }
    } catch (_) {
      // Keep polling; transient network / Zoho lag is expected.
    } finally {
      _verifyInFlight = false;
    }
  }

  /// Zoho says (or redirected as if) the payment went through. Replace Zoho's
  /// own success page with an in-app "confirming" view, make sure the server
  /// records the payment, then open the app success screen.
  void _beginConfirming({String? callbackUrl}) {
    if (_handledSuccess || _handledFailure || !mounted) return;
    if (callbackUrl != null) unawaited(_pingReturnUrl(callbackUrl));
    if (!_confirming || _confirmStalled) {
      setState(() {
        _confirming = true;
        _confirmStalled = false;
      });
    }
    unawaited(_confirmLoop());
  }

  /// Zoho's return URL is intercepted (so its web page never shows). Call it in
  /// the background so the server also records the payment from the redirect.
  Future<void> _pingReturnUrl(String url) async {
    if (_callbackPinged) return;
    if (!url.startsWith(ApiEndpoints.paymentCallback)) return;
    _callbackPinged = true;
    try {
      await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Best effort — verify below still confirms with Zoho.
    }
  }

  Future<void> _confirmLoop() async {
    if (_confirmLoopRunning) return;
    _confirmLoopRunning = true;
    try {
      const delays = <int>[
        0, 800, 1200, 1500, 2000, 2000, 3000, 3000, 4000, 4000, 5000, 5000,
        6000, 6000, 8000,
      ];
      for (final ms in delays) {
        if (ms > 0) await Future<void>.delayed(Duration(milliseconds: ms));
        if (!mounted || _handledSuccess || _handledFailure) return;
        await _verifyThenNavigate(forceVerify: true);
        if (!mounted || _handledSuccess || _handledFailure) return;
      }
      if (mounted && !_handledSuccess && !_handledFailure) {
        setState(() => _confirmStalled = true);
      }
    } finally {
      _confirmLoopRunning = false;
    }
  }

  /// Close / back: check the real payment status once more so a paid order is
  /// never left behind (which would ask the user to pay again).
  Future<void> _requestClose() async {
    if (_handledSuccess || _handledFailure || _closing || !mounted) return;
    setState(() => _closing = true);
    await _verifyThenNavigate(forceVerify: true);
    if (!mounted || _handledSuccess || _handledFailure) return;
    setState(() => _closing = false);
    _moveToCart();
  }

  void _startLoadTimeout() {
    _loadTimeout = Timer(const Duration(seconds: 12), () {
      if (!mounted ||
          _pageLoaded ||
          _zohoFallbackTriggered ||
          _handledSuccess ||
          _handledFailure) {
        return;
      }
      _triggerZohoFallback();
    });
  }

  void _triggerZohoFallback() {
    if (_zohoFallbackTriggered || _handledSuccess || _handledFailure) return;
    _zohoFallbackTriggered = true;
    _loadTimeout?.cancel();
    PaymentAnalytics.zohoConnectionFallback(widget.orderId);
    final fallback = widget.onZohoUnavailable;
    if (fallback != null) {
      fallback();
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Secure checkout could not load. Check your connection and try again.',
        ),
      ),
    );
  }

  void _initWebView() {
    _webController = WebViewController()
      // Zoho Checkout requires JS; navigation is host-allowlisted below.
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (url) {
            _loadTimeout?.cancel();
            if (mounted) setState(() => _pageLoaded = true);
            unawaited(_onWebPageFinished(url));
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url == null) return;
            _onUrlHint(url);
          },
          onWebResourceError: (error) {
            if (_pageLoaded || _handledSuccess || _handledFailure) return;
            if (error.isForMainFrame == true) _triggerZohoFallback();
          },
          onHttpError: (error) {
            if (_pageLoaded || _handledSuccess || _handledFailure) return;
            final code = error.response?.statusCode ?? 0;
            if (code >= 500) _triggerZohoFallback();
          },
          onNavigationRequest: (request) {
            final url = request.url;
            if (_isVerifyTriggerUrl(url)) {
              // gmp:// and Zoho return URLs only trigger verify — never trust alone.
              _onUrlHint(url);
              return NavigationDecision.prevent;
            }
            if (PaymentExternalLauncher.shouldLaunchExternally(url)) {
              _launchedExternalWallet = true;
              _startStatusPoll(every: const Duration(seconds: 2));
              PaymentExternalLauncher.launch(url);
              return NavigationDecision.prevent;
            }
            if (!_isAllowedNavigation(url)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.checkoutUrl));
  }

  Future<void> _onWebPageFinished(String url) async {
    if (_handledSuccess || _handledFailure || !mounted) return;

    if (_isVerifyTriggerUrl(url)) {
      _onUrlHint(url);
    } else if (await _pageShowsZohoSuccess()) {
      _beginConfirming();
    }
  }

  /// A URL that hints the payment finished. Return/callback URLs hide Zoho's
  /// page behind the in-app confirming view; other hints just trigger a verify.
  void _onUrlHint(String url) {
    if (_handledSuccess || _handledFailure) return;
    if (!_isVerifyTriggerUrl(url)) return;
    if (_isReturnUrl(url)) {
      if (_returnUrlLooksFailed(url)) {
        unawaited(_pingReturnUrl(url));
        unawaited(_verifyThenNavigate(forceVerify: true));
      } else {
        _beginConfirming(callbackUrl: url);
      }
      return;
    }
    unawaited(_verifyThenNavigate(forceVerify: true));
  }

  bool _isReturnUrl(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('gmp://payment/') ||
        lower.contains('payment/callback');
  }

  bool _returnUrlLooksFailed(String url) {
    final uri = Uri.tryParse(url);
    final status = (uri?.queryParameters['status'] ??
            uri?.queryParameters['payment_status'] ??
            '')
        .toLowerCase();
    return const {'failed', 'failure', 'declined', 'cancelled', 'canceled'}
        .contains(status);
  }

  Future<bool> _pageShowsZohoSuccess() async {
    final controller = _webController;
    if (controller == null) return false;
    try {
      final raw = await controller.runJavaScriptReturningResult(r'''
        (function () {
          var text = ((document.body && document.body.innerText) || '').toLowerCase();
          if (text.indexOf('payment successful') !== -1) return true;
          if (text.indexOf('payment success') !== -1) return true;
          if (text.indexOf('paid successfully') !== -1) return true;
          if (text.indexOf('transaction successful') !== -1) return true;
          return false;
        })();
      ''');
      return _jsTruthy(raw);
    } catch (_) {
      return false;
    }
  }

  bool _jsTruthy(Object? raw) {
    if (raw == true || raw == 1) return true;
    final s = raw?.toString().toLowerCase().trim() ?? '';
    return s == 'true' || s == '1' || s == '"true"';
  }

  /// Client-side hints that payment *may* have completed — verify required.
  bool _isVerifyTriggerUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.startsWith('gmp://payment/')) return true;
    if (lower.contains('payment/callback')) return true;
    if (lower.contains('payment-success')) return true;
    if (lower.contains('payment_link_reference=')) return true;
    if (lower.contains('payment_link_id=')) return true;
    if (lower.contains('status=success') ||
        lower.contains('payment_status=success') ||
        lower.contains('/payment/success') ||
        lower.contains('paymentsuccess') ||
        lower.contains('payment_success')) {
      return true;
    }
    if ((lower.contains('zoho') || lower.contains('zohopayments')) &&
        (lower.contains('success') || lower.contains('thank'))) {
      return true;
    }
    return false;
  }

  Set<String> _buildAllowedHosts(String checkoutUrl) {
    const known = <String>{
      'zohopayments.com',
      'payments.zoho.com',
      'payments.zoho.in',
      'paymentssandbox.zoho.in',
      'accounts.zoho.com',
      'accounts.zoho.in',
      'checkout.zoho.com',
      'checkout.zoho.in',
      'zoho.com',
      'zoho.in',
      'pay.google.com',
      'google.com',
    };
    final hosts = Set<String>.from(known);
    final uri = Uri.tryParse(checkoutUrl);
    final host = uri?.host.toLowerCase();
    if (host != null && host.isNotEmpty) hosts.add(host);
    return hosts;
  }

  bool _isAllowedNavigation(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'about' || scheme == 'data' || scheme == 'blob') return true;
    if (scheme != 'https' && scheme != 'http') return false;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    return _allowedHosts.any(
      (allowed) => host == allowed || host.endsWith('.$allowed'),
    );
  }

  Future<void> _openExternal() async {
    _launchedExternalWallet = true;
    final uri = Uri.parse(widget.checkoutUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (mounted) setState(() => _pageLoaded = true);
  }

  Future<void> _goToAppSuccess(Payment? payment) async {
    if (_handledSuccess || _handledFailure || !mounted) return;
    _handledSuccess = true;
    _loadTimeout?.cancel();
    _statusPollTimer?.cancel();
    PaymentAnalytics.checkoutCompleted(widget.orderId);
    PaymentAnalytics.paymentSuccess(widget.orderId, widget.amount);

    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentSuccessPage(
          orderId: widget.orderId,
          amount: widget.amount,
          serviceRequestId: widget.serviceRequestId,
          // The server's paid time — never the time this screen happened to open.
          paidAt: payment?.completedAt ?? DateTime.now(),
          paidVia: payment?.paymentViaText,
          transactionId: payment?.zohoPaymentId,
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  void _goToFailed(String? failureReason) {
    if (_handledSuccess || _handledFailure || !mounted) return;
    _handledFailure = true;
    _statusPollTimer?.cancel();
    PaymentAnalytics.paymentFailed(widget.orderId, failureReason);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => sl<PaymentBloc>(),
          child: PaymentFailedPage(
            orderId: widget.orderId,
            serviceRequestId: widget.serviceRequestId,
            amount: widget.amount,
            failureReason: failureReason,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadTimeout?.cancel();
    _statusPollTimer?.cancel();
    super.dispose();
  }

  void _moveToCart() {
    if (_handledSuccess || !mounted) return;
    _statusPollTimer?.cancel();
    if (widget.openedFromCart && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(false);
      return;
    }
    replaceWithCustomerCart(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back arrow / system back: confirm the real payment status first so a
      // paid order is never left behind and charged twice.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: PaymentPageShell(
        title: 'Secure checkout',
        subtitle: _confirming
            ? 'Confirming your payment…'
            : 'Pay with UPI (GPay, PhonePe, Paytm), card or net banking.',
        actions: [
          IconButton(
            tooltip: 'Close',
            onPressed: _requestClose,
            icon: const Icon(
              Icons.close_rounded,
              color: PaymentPageTheme.titleColor,
            ),
          ),
        ],
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CheckoutSummaryBar(
              orderId: widget.orderId,
              amount: widget.amount,
            ),
            Expanded(child: _checkoutBody()),
          ],
        ),
      ),
    );
  }

  Widget _checkoutBody() {
    return kIsWeb
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Checkout opened in your browser. '
                      'This screen will update automatically after payment.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.montserrat(
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: _openExternal,
                      child: const Text('Re-open checkout'),
                    ),
                  ],
                ),
              ),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _webController == null || !_pageLoaded
                      ? const PaymentLoader(
                          message: 'Loading Zoho secure checkout…',
                        )
                      : WebViewWidget(controller: _webController!),
                  // Covers Zoho's own "payment successful" page: the app shows
                  // its own success screen once the server confirms.
                  if (_confirming || _closing)
                    Positioned.fill(
                      child: _ConfirmingPaymentView(
                        stalled: _confirmStalled && !_closing,
                        message: _closing
                            ? 'Checking your payment status…'
                            : null,
                        onCheckAgain: () => _beginConfirming(),
                        onBack: _moveToCart,
                      ),
                    ),
                ],
              ),
            );
  }
}

/// Shown instead of Zoho's success page while the server confirms the payment.
class _ConfirmingPaymentView extends StatelessWidget {
  const _ConfirmingPaymentView({
    required this.stalled,
    required this.onCheckAgain,
    required this.onBack,
    this.message,
  });

  final bool stalled;
  final String? message;
  final VoidCallback onCheckAgain;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final title = stalled
        ? 'Still confirming your payment'
        : (message ?? 'Confirming your payment…');
    final body = stalled
        ? 'This is taking longer than usual. If money was deducted, please '
            'don\'t pay again — your order will update automatically in a '
            'moment.'
        : 'Please wait a moment. Don\'t close the app or pay again.';

    return Container(
      color: Colors.white,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!stalled)
            const SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                strokeWidth: 3.5,
                color: PaymentPageTheme.loaderColor,
              ),
            )
          else
            const Icon(
              Icons.hourglass_top_rounded,
              size: 44,
              color: PaymentPageTheme.accentColor,
            ),
          const SizedBox(height: 22),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              color: PaymentPageTheme.titleColor,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            body,
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          if (stalled) ...[
            const SizedBox(height: 22),
            FilledButton(
              onPressed: onCheckAgain,
              style: FilledButton.styleFrom(
                backgroundColor: PaymentPageTheme.accentColor,
              ),
              child: const Text('Check again'),
            ),
            TextButton(
              onPressed: onBack,
              child: const Text('Back to cart'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Order + amount strip above the gateway so the user always knows what they
/// are paying for (and which order to quote if something goes wrong).
class _CheckoutSummaryBar extends StatelessWidget {
  const _CheckoutSummaryBar({required this.orderId, required this.amount});

  final String orderId;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: PaymentPageTheme.heroGradient,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order ID',
                  style: GoogleFonts.montserrat(
                    color: AppColors.onGradientMuted,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  orderId.isEmpty ? '—' : orderId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'You pay',
                style: GoogleFonts.montserrat(
                  color: AppColors.onGradientMuted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                PaymentAmountFormatter.formatGrouped(amount),
                style: GoogleFonts.montserrat(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
