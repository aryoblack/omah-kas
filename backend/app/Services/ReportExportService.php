<?php

declare(strict_types=1);

namespace App\Services;

use App\Models\Family;
use App\Models\FamilyMember;
use RuntimeException;
use ZipArchive;

class ReportExportService
{
    public function __construct(
        private readonly ReportService $reportService
    ) {}

    /**
     * Generate a genuine Microsoft Excel (.xlsx / OOXML) workbook containing
     * 3 worksheets: Ringkasan, Kategori, and Anggota.
     *
     * @param  array<string, mixed>  $filters
     */
    public function generateExcelXlsxContent(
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

        $currency = $family->currency_code;

        $summaryRows = [
            [['v' => 'OMAHKAS - LAPORAN KEUANGAN KELUARGA ('.strtoupper($family->name).')', 't' => 's', 's' => 1]],
            [['v' => 'Mata Uang', 't' => 's', 's' => 0], ['v' => $currency, 't' => 's', 's' => 0]],
            [['v' => 'Periode', 't' => 's', 's' => 0], ['v' => $summary['period']['date_from'].' s/d '.$summary['period']['date_to'], 't' => 's', 's' => 0]],
            [],
            [['v' => 'Metrik', 't' => 's', 's' => 2], ['v' => 'Nominal ('.$currency.')', 't' => 's', 's' => 2]],
            [['v' => 'Total Saldo Rekening Aktif', 't' => 's', 's' => 0], ['v' => (string) $summary['total_balance'], 't' => 'n', 's' => 3]],
            [['v' => 'Total Pemasukan', 't' => 's', 's' => 0], ['v' => (string) $summary['total_income'], 't' => 'n', 's' => 3]],
            [['v' => 'Total Pengeluaran', 't' => 's', 's' => 0], ['v' => (string) $summary['total_expense'], 't' => 'n', 's' => 3]],
            [['v' => 'Arus Kas Bersih (Net Cashflow)', 't' => 's', 's' => 0], ['v' => (string) $summary['net_cashflow'], 't' => 'n', 's' => 3]],
            [['v' => 'Volume Transfer Internal', 't' => 's', 's' => 0], ['v' => (string) $summary['transfer_volume'], 't' => 'n', 's' => 3]],
            [['v' => 'Rasio Tabungan (%)', 't' => 's', 's' => 0], ['v' => $summary['savings_rate_percent'].'%', 't' => 's', 's' => 0]],
        ];

        $categoryRows = [
            [['v' => 'RINCIAN PENGELUARAN PER KATEGORI', 't' => 's', 's' => 1]],
            [
                ['v' => 'Kategori', 't' => 's', 's' => 2],
                ['v' => 'Nominal ('.$currency.')', 't' => 's', 's' => 2],
                ['v' => 'Persentase (%)', 't' => 's', 's' => 2],
                ['v' => 'Jumlah Transaksi', 't' => 's', 's' => 2],
            ],
        ];
        foreach ($expenseCategories['categories'] as $cat) {
            $categoryRows[] = [
                ['v' => (string) $cat['name'], 't' => 's', 's' => 0],
                ['v' => (string) $cat['total_amount'], 't' => 'n', 's' => 3],
                ['v' => (string) $cat['percentage'], 't' => 'n', 's' => 5],
                ['v' => (string) $cat['transactions_count'], 't' => 'n', 's' => 4],
            ];
        }

        $memberRows = [
            [['v' => 'LAPORAN PER ANGGOTA KELUARGA', 't' => 's', 's' => 1]],
            [
                ['v' => 'Nama Anggota', 't' => 's', 's' => 2],
                ['v' => 'Peran', 't' => 's', 's' => 2],
                ['v' => 'Total Pemasukan ('.$currency.')', 't' => 's', 's' => 2],
                ['v' => 'Total Pengeluaran ('.$currency.')', 't' => 's', 's' => 2],
                ['v' => 'Arus Kas Bersih ('.$currency.')', 't' => 's', 's' => 2],
            ],
        ];
        foreach ($memberReport['members'] as $m) {
            $memberRows[] = [
                ['v' => (string) $m['name'], 't' => 's', 's' => 0],
                ['v' => (string) $m['role_slug'], 't' => 's', 's' => 0],
                ['v' => (string) $m['total_income'], 't' => 'n', 's' => 3],
                ['v' => (string) $m['total_expense'], 't' => 'n', 's' => 3],
                ['v' => (string) $m['net_cashflow'], 't' => 'n', 's' => 3],
            ];
        }

        return $this->buildXlsxWorkbook([
            ['name' => 'Ringkasan', 'widths' => [34, 24], 'rows' => $summaryRows],
            ['name' => 'Kategori', 'widths' => [32, 22, 16, 18], 'rows' => $categoryRows],
            ['name' => 'Anggota', 'widths' => [26, 14, 24, 24, 24], 'rows' => $memberRows],
        ]);
    }

    /**
     * @param  array<int, array{name: string, widths: array<int, int>, rows: array<int, array<int, array{v: string, t: string, s: int}>>}>  $sheets
     */
    private function buildXlsxWorkbook(array $sheets): string
    {
        $tempPath = tempnam(sys_get_temp_dir(), 'omahkas_xlsx_');
        if ($tempPath === false) {
            throw new RuntimeException('Gagal membuat file sementara untuk export Excel.');
        }

        $zip = new ZipArchive;
        if ($zip->open($tempPath, ZipArchive::CREATE | ZipArchive::OVERWRITE) !== true) {
            @unlink($tempPath);
            throw new RuntimeException('Gagal membuka arsip XLSX untuk export Excel.');
        }

        $sheetOverrides = '';
        $workbookSheets = '';
        $workbookRels = '';

        foreach ($sheets as $index => $sheet) {
            $sheetNum = $index + 1;
            $sheetName = htmlspecialchars($sheet['name'], ENT_XML1 | ENT_QUOTES, 'UTF-8');
            $sheetOverrides .= '<Override PartName="/xl/worksheets/sheet'.$sheetNum.'.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>';
            $workbookSheets .= '<sheet name="'.$sheetName.'" sheetId="'.$sheetNum.'" r:id="rId'.$sheetNum.'"/>';
            $workbookRels .= '<Relationship Id="rId'.$sheetNum.'" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet'.$sheetNum.'.xml"/>';

            $zip->addFromString(
                'xl/worksheets/sheet'.$sheetNum.'.xml',
                $this->buildWorksheetXml($sheet['widths'], $sheet['rows'])
            );
        }

        $stylesRelId = count($sheets) + 1;
        $workbookRels .= '<Relationship Id="rId'.$stylesRelId.'" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>';

        $zip->addFromString('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            .'<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            .'<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            .'<Default Extension="xml" ContentType="application/xml"/>'
            .'<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            .'<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
            .$sheetOverrides
            .'</Types>');

        $zip->addFromString('_rels/.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            .'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            .'<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            .'</Relationships>');

        $zip->addFromString('xl/workbook.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            .'<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            .'<sheets>'.$workbookSheets.'</sheets>'
            .'</workbook>');

        $zip->addFromString('xl/_rels/workbook.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            .'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            .$workbookRels
            .'</Relationships>');

        $zip->addFromString('xl/styles.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            .'<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            .'<numFmts count="3">'
            .'<numFmt numFmtId="164" formatCode="&quot;Rp &quot;#,##0"/>'
            .'<numFmt numFmtId="165" formatCode="#,##0"/>'
            .'<numFmt numFmtId="166" formatCode="0.00"/>'
            .'</numFmts>'
            .'<fonts count="3">'
            .'<font><sz val="11"/><name val="Calibri"/></font>'
            .'<font><b/><sz val="13"/><color rgb="FF16A34A"/><name val="Calibri"/></font>'
            .'<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
            .'</fonts>'
            .'<fills count="3">'
            .'<fill><patternFill patternType="none"/></fill>'
            .'<fill><patternFill patternType="gray125"/></fill>'
            .'<fill><patternFill patternType="solid"><fgColor rgb="FF16A34A"/><bgColor indexed="64"/></patternFill></fill>'
            .'</fills>'
            .'<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
            .'<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
            .'<cellXfs count="6">'
            .'<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
            .'<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
            .'<xf numFmtId="0" fontId="2" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
            .'<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
            .'<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
            .'<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
            .'</cellXfs>'
            .'</styleSheet>');

        $zip->close();

        $content = (string) file_get_contents($tempPath);
        @unlink($tempPath);

        return $content;
    }

    /**
     * @param  array<int, int>  $widths
     * @param  array<int, array<int, array{v: string, t: string, s: int}>>  $rows
     */
    private function buildWorksheetXml(array $widths, array $rows): string
    {
        $colsXml = '<cols>';
        foreach ($widths as $colIndex => $width) {
            $colNum = $colIndex + 1;
            $colsXml .= '<col min="'.$colNum.'" max="'.$colNum.'" width="'.$width.'" customWidth="1"/>';
        }
        $colsXml .= '</cols>';

        $sheetData = '<sheetData>';
        foreach ($rows as $rowIndex => $cells) {
            $rowNum = $rowIndex + 1;
            if ($cells === []) {
                $sheetData .= '<row r="'.$rowNum.'"/>';

                continue;
            }

            $sheetData .= '<row r="'.$rowNum.'">';
            foreach ($cells as $colIndex => $cell) {
                $ref = $this->columnLetter($colIndex).$rowNum;
                $style = $cell['s'];
                if ($cell['t'] === 'n' && is_numeric($cell['v'])) {
                    $sheetData .= '<c r="'.$ref.'" s="'.$style.'"><v>'.$cell['v'].'</v></c>';
                } else {
                    $escaped = htmlspecialchars($cell['v'], ENT_XML1 | ENT_QUOTES, 'UTF-8');
                    $sheetData .= '<c r="'.$ref.'" t="inlineStr" s="'.$style.'"><is><t>'.$escaped.'</t></is></c>';
                }
            }
            $sheetData .= '</row>';
        }
        $sheetData .= '</sheetData>';

        return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            .'<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            .$colsXml
            .$sheetData
            .'</worksheet>';
    }

    private function columnLetter(int $index): string
    {
        $letter = '';
        $n = $index;
        while ($n >= 0) {
            $letter = chr(65 + ($n % 26)).$letter;
            $n = intdiv($n, 26) - 1;
        }

        return $letter;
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

        $currency = $family->currency_code;

        $lines = [
            'OMAHKAS - LAPORAN KEUANGAN KELUARGA',
            'Keluarga: '.$family->name.' ('.$currency.')',
            'Periode: '.$summary['period']['date_from'].' s/d '.$summary['period']['date_to'],
            '------------------------------------------------------------',
            'Total Saldo Rekening : '.$this->formatCurrency((string) $summary['total_balance'], $currency),
            'Total Pemasukan      : '.$this->formatCurrency((string) $summary['total_income'], $currency),
            'Total Pengeluaran    : '.$this->formatCurrency((string) $summary['total_expense'], $currency),
            'Arus Kas Bersih      : '.$this->formatCurrency((string) $summary['net_cashflow'], $currency),
            'Transfer Internal    : '.$this->formatCurrency((string) $summary['transfer_volume'], $currency),
            '------------------------------------------------------------',
            'RINCIAN PENGELUARAN PER KATEGORI:',
        ];

        foreach ($expenseCategories['categories'] as $cat) {
            $lines[] = sprintf(
                '- %s: %s (%s%%)',
                $cat['name'],
                $this->formatCurrency((string) $cat['total_amount'], $currency),
                $cat['percentage']
            );
        }

        return $this->buildMinimalPdfDocument($lines);
    }

    private function formatCurrency(string $decimal, string $currencyCode = 'IDR'): string
    {
        $trimmed = trim($decimal);
        $isNegative = str_starts_with($trimmed, '-');
        $unsigned = $isNegative ? substr($trimmed, 1) : $trimmed;
        $parts = explode('.', $unsigned, 2);
        $majorDigits = preg_replace('/[^0-9]/', '', $parts[0]) ?: '0';
        $majorDigits = ltrim($majorDigits, '0') ?: '0';

        // Insert dot thousand separators from right to left using pure string math (no floats)
        $rev = strrev($majorDigits);
        $grouped = implode('.', str_split($rev, 3));
        $formattedMajor = strrev($grouped);

        $prefix = strtoupper($currencyCode) === 'IDR' ? 'Rp ' : strtoupper($currencyCode).' ';
        $sign = $isNegative ? '-' : '';

        return $sign.$prefix.$formattedMajor;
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
