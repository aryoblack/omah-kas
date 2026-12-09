import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_finance/features/reports/data/local_report_exporter.dart';

void main() {
  final samplePayload = <String, dynamic>{
    'summary': <String, dynamic>{
      'total_income': '5000000.00',
      'total_expense': '1500000.00',
      'net_cashflow': '3500000.00',
      'savings_rate_percent': '70.00',
    },
    'categories': <String, dynamic>{
      'categories': [
        <String, dynamic>{
          'name': 'Makanan',
          'transactions_count': 3,
          'total_amount': '1000000.00',
          'percentage': '66.67',
        },
        <String, dynamic>{
          'name': 'Transportasi',
          'transactions_count': 2,
          'total_amount': '500000.00',
          'percentage': '33.33',
        },
      ],
    },
    'transactions': [
      <String, dynamic>{
        'transaction_date': '2026-12-08T10:00:00.000',
        'type': 'income',
        'category_name': 'Gaji',
        'wallet_name': 'BCA',
        'description': 'Gaji Bulanan',
        'amount': '5000000.00',
      },
      <String, dynamic>{
        'transaction_date': '2026-12-08T12:30:00.000',
        'type': 'expense',
        'category_name': 'Makanan',
        'wallet_name': 'Tunai',
        'description': 'Makan Siang',
        'amount': '1000000.00',
      },
    ],
  };

  test('buildPdfBytes generates a valid PDF binary', () async {
    final bytes = await LocalReportExporter.buildPdfBytes(
      samplePayload,
      period: 'this_month',
      familyName: 'Keluarga Utama',
    );
    expect(bytes.length, greaterThan(500));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('buildExcelBytes generates a valid XLSX zip binary', () {
    final bytes = LocalReportExporter.buildExcelBytes(
      samplePayload,
      period: 'this_month',
      familyName: 'Keluarga Utama',
    );
    expect(bytes.length, greaterThan(500));
    expect(bytes[0], 0x50); // 'P'
    expect(bytes[1], 0x4B); // 'K'
  });
}
