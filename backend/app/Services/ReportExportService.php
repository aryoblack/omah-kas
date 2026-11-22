<?php

declare(strict_types=1);

namespace App\Services;

use App\Models\Family;
use App\Models\FamilyMember;

class ReportExportService
{
    public function __construct(
        private readonly ReportService $reportService
    ) {}

    /**
     * Generate a clean CSV / Excel-compatible tabular export containing financial summary,
     * category breakdown, and member breakdown for the selected period.
     *
     * @param  array<string, mixed>  $filters
     */
    public function generateExcelCsvContent(
        Family $family,
        FamilyMember $member,
        array $filters = []
    ): string {
        $summary = $this->reportService->getFinancialSummary($family, $member, $filters);
        $expenseCategories = $this->reportService->getCategoryBreakdown(
            $family,
            $member,
            array_merge($filters, ['type' => 'expense'])
        );
        $memberReport = $this->reportService->getMemberBreakdown($family, $member, $filters);

        $handle = fopen('php://temp', 'r+');
        // UTF-8 BOM for Excel compatibility
        fwrite($handle, "\xEF\xBB\xBF");

        fputcsv($handle, ['LAPORAN KEUANGAN KELUARGA - '.strtoupper($family->name)]);
        fputcsv($handle, ['Mata Uang', $family->currency_code]);
        fputcsv($handle, ['Periode Mulai', $summary['period']['date_from']]);
        fputcsv($handle, ['Periode Selesai', $summary['period']['date_to']]);
        fputcsv($handle, []);

        fputcsv($handle, ['RINGKASAN ARUS KAS']);
        fputcsv($handle, ['Metrik', 'Nominal ('.$family->currency_code.')']);
        fputcsv($handle, ['Total Saldo Rekening Aktif', $summary['total_balance']]);
        fputcsv($handle, ['Total Pemasukan', $summary['total_income']]);
        fputcsv($handle, ['Total Pengeluaran', $summary['total_expense']]);
        fputcsv($handle, ['Arus Kas Bersih (Net Cashflow)', $summary['net_cashflow']]);
        fputcsv($handle, ['Volume Transfer Internal', $summary['transfer_volume']]);
        fputcsv($handle, ['Rasio Tabungan (%)', $summary['savings_rate_percent'].'%']);
        fputcsv($handle, []);

        fputcsv($handle, ['RINCIAN PENGELUARAN PER KATEGORI']);
        fputcsv($handle, ['Kategori', 'Nominal', 'Persentase (%)', 'Jumlah Transaksi']);
        foreach ($expenseCategories['categories'] as $cat) {
            fputcsv($handle, [
                $cat['name'],
                $cat['total_amount'],
                $cat['percentage'].'%',
                $cat['transactions_count'],
            ]);
        }
        fputcsv($handle, []);

        fputcsv($handle, ['LAPORAN PER ANGGOTA KELUARGA']);
        fputcsv($handle, ['Nama Anggota', 'Peran', 'Total Pemasukan', 'Total Pengeluaran', 'Arus Kas Bersih']);
        foreach ($memberReport['members'] as $m) {
            fputcsv($handle, [
                $m['name'],
                $m['role_slug'],
                $m['total_income'],
                $m['total_expense'],
                $m['net_cashflow'],
            ]);
        }

        rewind($handle);
        $content = (string) stream_get_contents($handle);
        fclose($handle);

        return $content;
    }

    /**
     * Generate a standards-compliant PDF 1.4 binary document summarizing the family financial report.
     *
     * @param  array<string, mixed>  $filters
     */
    public function generatePdfContent(
        Family $family,
        FamilyMember $member,
        array $filters = []
    ): string {
        $summary = $this->reportService->getFinancialSummary($family, $member, $filters);
        $expenseCategories = $this->reportService->getCategoryBreakdown(
            $family,
            $member,
            array_merge($filters, ['type' => 'expense'])
        );

        $lines = [
            'FAMILY FINANCE - LAPORAN KEUANGAN KELUARGA',
            'Keluarga: '.$family->name.' ('.$family->currency_code.')',
            'Periode: '.$summary['period']['date_from'].' s/d '.$summary['period']['date_to'],
            '------------------------------------------------------------',
            'Total Saldo Rekening : '.$family->currency_code.' '.$summary['total_balance'],
            'Total Pemasukan      : '.$family->currency_code.' '.$summary['total_income'],
            'Total Pengeluaran    : '.$family->currency_code.' '.$summary['total_expense'],
            'Arus Kas Bersih      : '.$family->currency_code.' '.$summary['net_cashflow'],
            'Transfer Internal    : '.$family->currency_code.' '.$summary['transfer_volume'],
            '------------------------------------------------------------',
            'RINCIAN PENGELUARAN PER KATEGORI:',
        ];

        foreach ($expenseCategories['categories'] as $cat) {
            $lines[] = sprintf(
                '- %s: %s %s (%s%%)',
                $cat['name'],
                $family->currency_code,
                $cat['total_amount'],
                $cat['percentage']
            );
        }

        return $this->buildMinimalPdfDocument($lines);
    }

    /**
     * @param  array<int, string>  $lines
     */
    private function buildMinimalPdfDocument(array $lines): string
    {
        $streamLines = ['BT', '/F1 11 Tf', '50 780 Td', '16 TL'];
        foreach ($lines as $line) {
            $escaped = str_replace(['\\', '(', ')'], ['\\\\', '\\(', '\\)'], $line);
            $streamLines[] = "({$escaped}) Tj T*";
        }
        $streamLines[] = 'ET';
        $streamData = implode("\n", $streamLines);
        $streamLength = strlen($streamData);

        $objects = [
            "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj",
            "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj",
            "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj",
            "4 0 obj\n<< /Length {$streamLength} >>\nstream\n{$streamData}\nendstream\nendobj",
            "5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj",
        ];

        $pdf = "%PDF-1.4\n";
        $offsets = [0];

        foreach ($objects as $obj) {
            $offsets[] = strlen($pdf);
            $pdf .= $obj."\n";
        }

        $xrefOffset = strlen($pdf);
        $count = count($objects) + 1;
        $pdf .= "xref\n0 {$count}\n";
        $pdf .= "0000000000 65535 f \n";

        for ($i = 1; $i < $count; $i++) {
            $pdf .= sprintf("%010d 00000 n \n", $offsets[$i]);
        }

        $pdf .= "trailer\n<< /Size {$count} /Root 1 0 R >>\n";
        $pdf .= "startxref\n{$xrefOffset}\n%%EOF";

        return $pdf;
    }
}
