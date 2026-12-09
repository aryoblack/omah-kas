import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../core/utils/money_formatter.dart';

class LocalReportExporter {
  LocalReportExporter._();

  static String periodLabel(String period) {
    return switch (period) {
      'last_month' => 'Bulan Lalu',
      'this_year' => 'Tahun Ini',
      _ => 'Bulan Ini',
    };
  }

  static String _formatDate(Object? raw) {
    final text = (raw ?? '').toString().trim();
    if (text.isEmpty) return '-';
    final parsed = DateTime.tryParse(text)?.toLocal();
    if (parsed == null) return text;
    return DateFormat('dd/MM/yyyy HH:mm').format(parsed);
  }

  static String _formatType(Object? raw) {
    return switch ((raw ?? '').toString()) {
      'income' => 'Pemasukan',
      'expense' => 'Pengeluaran',
      'transfer' => 'Transfer',
      final other => other.isEmpty ? '-' : other,
    };
  }

  static Future<Uint8List> buildPdfBytes(
    Map<String, dynamic> payload, {
    required String period,
    required String familyName,
  }) async {
    final summary =
        (payload['summary'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final categoriesData =
        (payload['categories'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final categories = (categoriesData['categories'] is List)
        ? (categoriesData['categories'] as List)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];
    final transactions = (payload['transactions'] is List)
        ? (payload['transactions'] as List)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];

    final totalIncome = (summary['total_income'] ?? '0.00').toString();
    final totalExpense = (summary['total_expense'] ?? '0.00').toString();
    final netCashflow = (summary['net_cashflow'] ?? '0.00').toString();
    final savingsRate = (summary['savings_rate_percent'] ?? '0.00').toString();

    final printedAt = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
    final doc = pw.Document(
      title: 'Laporan Keuangan OmahKas - ${periodLabel(period)}',
      author: 'OmahKas',
    );

    final primaryGreen = PdfColor.fromHex('#16A34A');
    final lightGreen = PdfColor.fromHex('#F0FDF4');
    final borderGrey = PdfColor.fromHex('#CBD5E1');
    final headerBg = PdfColor.fromHex('#F1F5F9');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Halaman ${ctx.pageNumber} dari ${ctx.pagesCount} | OmahKas Offline',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: primaryGreen,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Laporan Keuangan OmahKas',
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      '$familyName | Periode: ${periodLabel(period)}',
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'Dicetak:\n$printedAt',
                  textAlign: pw.TextAlign.right,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.white,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Ringkasan Keuangan',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: borderGrey, width: 0.5),
            headerDecoration: pw.BoxDecoration(color: lightGreen),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
            ),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            headers: const ['Indikator', 'Nilai'],
            data: [
              ['Total Pemasukan', MoneyFormatter.formatIdr(totalIncome)],
              ['Total Pengeluaran', MoneyFormatter.formatIdr(totalExpense)],
              [
                'Arus Kas Bersih',
                MoneyFormatter.formatIdr(netCashflow, showSign: true),
              ],
              ['Rasio Tabungan', '$savingsRate%'],
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Komposisi Pengeluaran per Kategori',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          if (categories.isEmpty)
            pw.Text(
              'Belum ada data pengeluaran pada periode ini.',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            )
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: borderGrey, width: 0.5),
              headerDecoration: pw.BoxDecoration(color: headerBg),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9.5,
              ),
              cellStyle: const pw.TextStyle(fontSize: 9.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              headers: const ['Kategori', 'Transaksi', 'Total', 'Persentase'],
              data: categories
                  .map(
                    (cat) => [
                      (cat['name'] ?? 'Tanpa Kategori').toString(),
                      '${cat['transactions_count'] ?? 0}',
                      MoneyFormatter.formatIdr(
                        (cat['total_amount'] ?? '0.00').toString(),
                      ),
                      '${cat['percentage'] ?? '0.00'}%',
                    ],
                  )
                  .toList(),
            ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Daftar Transaksi (${transactions.length})',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          if (transactions.isEmpty)
            pw.Text(
              'Belum ada transaksi pada periode ini.',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            )
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: borderGrey, width: 0.5),
              headerDecoration: pw.BoxDecoration(color: headerBg),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
              headers: const [
                'Tanggal',
                'Tipe',
                'Kategori',
                'Dompet',
                'Keterangan',
                'Nominal',
              ],
              data: transactions
                  .map(
                    (tx) => [
                      _formatDate(tx['transaction_date']),
                      _formatType(tx['type']),
                      (tx['category_name'] ?? '-').toString(),
                      (tx['wallet_name'] ?? '-').toString(),
                      (tx['description'] ?? '-').toString(),
                      MoneyFormatter.formatIdr(
                        (tx['amount'] ?? '0.00').toString(),
                      ),
                    ],
                  )
                  .toList(),
            ),
        ],
      ),
    );

    return doc.save();
  }

  static Uint8List buildExcelBytes(
    Map<String, dynamic> payload, {
    required String period,
    required String familyName,
  }) {
    final summary =
        (payload['summary'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final categoriesData =
        (payload['categories'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final categories = (categoriesData['categories'] is List)
        ? (categoriesData['categories'] as List)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];
    final transactions = (payload['transactions'] is List)
        ? (payload['transactions'] as List)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];

    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Ringkasan');

    final summarySheet = excel['Ringkasan'];
    summarySheet.appendRow([TextCellValue('Laporan Keuangan OmahKas (Offline)')]);
    summarySheet.appendRow([
      TextCellValue('Ruang Keuangan'),
      TextCellValue(familyName),
    ]);
    summarySheet.appendRow([
      TextCellValue('Periode'),
      TextCellValue(periodLabel(period)),
    ]);
    summarySheet.appendRow([
      TextCellValue('Tanggal Cetak'),
      TextCellValue(DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())),
    ]);
    summarySheet.appendRow([]);

    summarySheet.appendRow([
      TextCellValue('Indikator'),
      TextCellValue('Nominal'),
      TextCellValue('Format Rupiah'),
    ]);

    final totalIncome = (summary['total_income'] ?? '0.00').toString();
    final totalExpense = (summary['total_expense'] ?? '0.00').toString();
    final netCashflow = (summary['net_cashflow'] ?? '0.00').toString();
    final savingsRate = (summary['savings_rate_percent'] ?? '0.00').toString();

    summarySheet.appendRow([
      TextCellValue('Total Pemasukan'),
      DoubleCellValue(double.tryParse(totalIncome) ?? 0),
      TextCellValue(MoneyFormatter.formatIdr(totalIncome)),
    ]);
    summarySheet.appendRow([
      TextCellValue('Total Pengeluaran'),
      DoubleCellValue(double.tryParse(totalExpense) ?? 0),
      TextCellValue(MoneyFormatter.formatIdr(totalExpense)),
    ]);
    summarySheet.appendRow([
      TextCellValue('Arus Kas Bersih'),
      DoubleCellValue(double.tryParse(netCashflow) ?? 0),
      TextCellValue(MoneyFormatter.formatIdr(netCashflow, showSign: true)),
    ]);
    summarySheet.appendRow([
      TextCellValue('Rasio Tabungan (%)'),
      DoubleCellValue(double.tryParse(savingsRate) ?? 0),
      TextCellValue('$savingsRate%'),
    ]);
    summarySheet.appendRow([]);

    summarySheet.appendRow([TextCellValue('Komposisi Pengeluaran per Kategori')]);
    summarySheet.appendRow([
      TextCellValue('Kategori'),
      TextCellValue('Jumlah Transaksi'),
      TextCellValue('Total'),
      TextCellValue('Persentase (%)'),
    ]);

    for (final cat in categories) {
      final amountStr = (cat['total_amount'] ?? '0.00').toString();
      final pctStr = (cat['percentage'] ?? '0.00').toString();
      summarySheet.appendRow([
        TextCellValue((cat['name'] ?? 'Tanpa Kategori').toString()),
        IntCellValue((cat['transactions_count'] as int?) ?? 0),
        DoubleCellValue(double.tryParse(amountStr) ?? 0),
        DoubleCellValue(double.tryParse(pctStr) ?? 0),
      ]);
    }

    final txSheet = excel['Transaksi'];
    txSheet.appendRow([
      TextCellValue('Tanggal'),
      TextCellValue('Tipe'),
      TextCellValue('Kategori'),
      TextCellValue('Dompet'),
      TextCellValue('Keterangan'),
      TextCellValue('Nominal'),
    ]);

    for (final tx in transactions) {
      final amountStr = (tx['amount'] ?? '0.00').toString();
      txSheet.appendRow([
        TextCellValue(_formatDate(tx['transaction_date'])),
        TextCellValue(_formatType(tx['type'])),
        TextCellValue((tx['category_name'] ?? '-').toString()),
        TextCellValue((tx['wallet_name'] ?? '-').toString()),
        TextCellValue((tx['description'] ?? '').toString()),
        DoubleCellValue(double.tryParse(amountStr) ?? 0),
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null || encoded.isEmpty) {
      throw Exception('Gagal membuat file Excel (.xlsx).');
    }
    return Uint8List.fromList(encoded);
  }
}
