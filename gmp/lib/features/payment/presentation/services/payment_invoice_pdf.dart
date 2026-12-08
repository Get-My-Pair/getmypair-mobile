import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../domain/entities/payment.dart';
import '../utils/payment_amount_formatter.dart';
import 'invoice_file_saver.dart';

/// Builds a one-page GetMyPair invoice from the payment as it was recorded.
class PaymentInvoicePdf {
  PaymentInvoicePdf._();

  static const _teal = PdfColor.fromInt(0xFF0F6876);
  static const _ink = PdfColor.fromInt(0xFF062F35);
  static const _muted = PdfColor.fromInt(0xFF5C7276);
  static const _line = PdfColor.fromInt(0xFFE2EEF0);

  /// Saves the PDF. On the web this starts a file download. On the phone it
  /// writes the file into Downloads. It does not open the share sheet.
  static Future<String> download(Payment payment) async {
    final bytes = await build(payment);
    final safeOrder = payment.orderId.replaceAll(RegExp(r'[^\w\-]+'), '');
    final filename = 'GetMyPair-Invoice-$safeOrder.pdf';
    return saveInvoiceFile(bytes, filename);
  }

  static Future<Uint8List> build(Payment payment) async {
    final logoBytes = await rootBundle.load(
      'assets/images/logo/gmp_app_logo_white_1.png',
    );
    final logo = pw.MemoryImage(logoBytes.buffer.asUint8List());
    final regular = await PdfGoogleFonts.montserratRegular();
    final medium = await PdfGoogleFonts.montserratMedium();
    final semi = await PdfGoogleFonts.montserratSemiBold();
    final bold = await PdfGoogleFonts.montserratBold();

    final when = payment.completedAt ??
        payment.failedAt ??
        payment.createdAt;
    final invoiceNo = payment.orderId.trim().isEmpty
        ? payment.id
        : payment.orderId.trim();
    final amount = PaymentAmountFormatter.formatGrouped(
      payment.amount,
      currency: payment.currency,
    );
    final service = payment.serviceName ?? 'GetMyPair service';
    final status = _status(payment);
    final paidVia = payment.paymentViaText ?? 'Online payment';

    final doc = pw.Document(
      title: 'GetMyPair invoice $invoiceNo',
      author: 'GetMyPair',
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        build: (context) {
          return pw.Column(
            children: [
              pw.Container(height: 8, color: _teal),
              pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(32, 22, 32, 12),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      _header(logo, invoiceNo, status, semi, bold),
                      pw.SizedBox(height: 18),
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _party(semi, medium),
                          pw.Spacer(),
                          _billMeta(
                            when: PaymentAmountFormatter.formatFriendly(when),
                            status: status,
                            paidVia: paidVia,
                            medium: medium,
                            semi: semi,
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 22),
                      _table(service, amount, medium, semi, bold),
                      pw.SizedBox(height: 12),
                      pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Container(
                          width: 240,
                          padding: const pw.EdgeInsets.fromLTRB(14, 10, 14, 12),
                          decoration: pw.BoxDecoration(
                            color: const PdfColor.fromInt(0xFFE7F5F7),
                            borderRadius: pw.BorderRadius.circular(8),
                          ),
                          child: _totalRow('Total', amount, bold, emphasize: true),
                        ),
                      ),
                      pw.SizedBox(height: 22),
                      _sectionLabel('Payment references', semi),
                      pw.SizedBox(height: 8),
                      _refs(payment, invoiceNo, medium, semi),
                      pw.Spacer(),
                      pw.Text(
                        'This bill shows the payment exactly as it was recorded at the date and time above.',
                        style: pw.TextStyle(
                          font: regular,
                          fontSize: 8.5,
                          color: _muted,
                          lineSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _footer(medium, semi),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _header(
    pw.MemoryImage logo,
    String invoiceNo,
    String status,
    pw.Font semi,
    pw.Font bold,
  ) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Container(
          width: 48,
          height: 48,
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: _teal,
            borderRadius: pw.BorderRadius.circular(12),
          ),
          child: pw.Image(logo, fit: pw.BoxFit.contain),
        ),
        pw.SizedBox(width: 12),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'GetMyPair',
              style: pw.TextStyle(font: bold, fontSize: 18, color: _ink),
            ),
            pw.Text(
              'Footwear care',
              style: pw.TextStyle(font: semi, fontSize: 9, color: _muted),
            ),
          ],
        ),
        pw.Spacer(),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              'INVOICE',
              style: pw.TextStyle(
                font: bold,
                fontSize: 20,
                color: _teal,
                letterSpacing: 1.4,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              invoiceNo,
              style: pw.TextStyle(font: semi, fontSize: 9, color: _ink),
            ),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFE7F5F7),
                borderRadius: pw.BorderRadius.circular(20),
              ),
              child: pw.Text(
                status.toUpperCase(),
                style: pw.TextStyle(font: bold, fontSize: 8, color: _teal),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _party(pw.Font semi, pw.Font medium) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _sectionLabel('From', semi),
        pw.SizedBox(height: 6),
        pw.Text('GetMyPair', style: pw.TextStyle(font: semi, fontSize: 12, color: _ink)),
        pw.SizedBox(height: 2),
        pw.Text('support@getmypair.com', style: pw.TextStyle(font: medium, fontSize: 9, color: _muted)),
        pw.Text('www.getmypair.com', style: pw.TextStyle(font: medium, fontSize: 9, color: _muted)),
      ],
    );
  }

  static pw.Widget _billMeta({
    required String when,
    required String status,
    required String paidVia,
    required pw.Font medium,
    required pw.Font semi,
  }) {
    pw.Widget line(String label, String value) {
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: [
            pw.Text(label, style: pw.TextStyle(font: medium, fontSize: 9, color: _muted)),
            pw.SizedBox(width: 10),
            pw.Text(value, style: pw.TextStyle(font: semi, fontSize: 9, color: _ink)),
          ],
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        line('Date', when),
        line('Status', status),
        line('Paid via', paidVia),
      ],
    );
  }

  static pw.Widget _sectionLabel(String text, pw.Font semi) {
    return pw.Text(
      text.toUpperCase(),
      style: pw.TextStyle(font: semi, fontSize: 9, color: _teal, letterSpacing: 0.8),
    );
  }

  static pw.Widget _table(
    String service,
    String amount,
    pw.Font medium,
    pw.Font semi,
    pw.Font bold,
  ) {
    pw.Widget cell(String text, {bool head = false, bool right = false}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: pw.Text(
          text,
          textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            font: head ? semi : medium,
            fontSize: head ? 8.5 : 11,
            color: head ? _muted : _ink,
          ),
        ),
      );
    }

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _line),
      ),
      child: pw.Column(
        children: [
          pw.Container(
            color: const PdfColor.fromInt(0xFFE7F5F7),
            child: pw.Row(
              children: [
                pw.Expanded(flex: 6, child: cell('Description', head: true)),
                pw.Expanded(flex: 2, child: cell('Qty', head: true, right: true)),
                pw.Expanded(flex: 3, child: cell('Amount', head: true, right: true)),
              ],
            ),
          ),
          pw.Row(
            children: [
              pw.Expanded(flex: 6, child: cell(service)),
              pw.Expanded(flex: 2, child: cell('1', right: true)),
              pw.Expanded(
                flex: 3,
                child: pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: pw.Text(
                    amount,
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(font: bold, fontSize: 11, color: _ink),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _totalRow(
    String label,
    String value,
    pw.Font font, {
    bool emphasize = false,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            font: font,
            fontSize: emphasize ? 12 : 10,
            color: emphasize ? _teal : _muted,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            font: font,
            fontSize: emphasize ? 13 : 10,
            color: emphasize ? _ink : _ink,
          ),
        ),
      ],
    );
  }

  static pw.Widget _refs(
    Payment payment,
    String invoiceNo,
    pw.Font medium,
    pw.Font semi,
  ) {
    final rows = <MapEntry<String, String>>[
      MapEntry('Invoice number', invoiceNo),
      MapEntry('Order ID', payment.orderId),
      if ((payment.zohoPaymentId ?? '').trim().isNotEmpty)
        MapEntry('Transaction ID', payment.zohoPaymentId!.trim()),
      MapEntry('Payment ID', payment.id),
    ];

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _line),
      ),
      child: pw.Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) pw.Divider(color: _line, height: 1),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 7),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 130,
                    child: pw.Text(
                      rows[i].key,
                      style: pw.TextStyle(font: medium, fontSize: 9, color: _muted),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      rows[i].value,
                      style: pw.TextStyle(font: semi, fontSize: 10, color: _ink),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static pw.Widget _footer(pw.Font medium, pw.Font semi) {
    return pw.Container(
      color: _ink,
      padding: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 14),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Thank you for choosing GetMyPair',
            style: pw.TextStyle(font: semi, fontSize: 9, color: PdfColors.white),
          ),
          pw.Text(
            'support@getmypair.com   ·   www.getmypair.com',
            style: pw.TextStyle(font: medium, fontSize: 8, color: const PdfColor.fromInt(0xFFD7F3F6)),
          ),
        ],
      ),
    );
  }

  static String _status(Payment payment) {
    if (payment.isRefunded) return 'Refunded';
    if (payment.isSuccess) return 'Paid';
    if (payment.isFailed) return 'Failed';
    return 'Pending';
  }
}
