<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\BusinessRuleException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Report\ReportFilterRequest;
use App\Http\Responses\ApiResponse;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Services\ReportExportService;
use App\Services\ReportService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Response;

class ReportController extends Controller
{
    public function __construct(
        private readonly ReportService $reportService,
        private readonly ReportExportService $reportExportService
    ) {}

    public function summary(ReportFilterRequest $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanViewReports($membership);

        $data = $this->reportService->getFinancialSummary(
            family: $family,
            member: $membership,
            filters: $request->validated()
        );

        return ApiResponse::success(
            data: $data,
            message: 'Ringkasan laporan keuangan berhasil dimuat.'
        );
    }

    public function incomeExpense(ReportFilterRequest $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanViewReports($membership);

        $data = $this->reportService->getCashflowSeries(
            family: $family,
            member: $membership,
            filters: $request->validated()
        );

        return ApiResponse::success(
            data: $data,
            message: 'Laporan perbandingan pemasukan dan pengeluaran berhasil dimuat.'
        );
    }

    public function categories(ReportFilterRequest $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanViewReports($membership);

        $data = $this->reportService->getCategoryBreakdown(
            family: $family,
            member: $membership,
            filters: $request->validated()
        );

        return ApiResponse::success(
            data: $data,
            message: 'Laporan rincian kategori berhasil dimuat.'
        );
    }

    public function wallets(ReportFilterRequest $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanViewReports($membership);

        $data = $this->reportService->getWalletBalancesSummary($family, $membership);

        return ApiResponse::success(
            data: $data,
            message: 'Laporan saldo rekening dan dompet berhasil dimuat.'
        );
    }

    public function members(ReportFilterRequest $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanViewReports($membership);

        $data = $this->reportService->getMemberBreakdown(
            family: $family,
            member: $membership,
            filters: $request->validated()
        );

        return ApiResponse::success(
            data: $data,
            message: 'Laporan keuangan per anggota keluarga berhasil dimuat.'
        );
    }

    public function exportPdf(ReportFilterRequest $request): Response
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanExportReports($membership);

        $pdfContent = $this->reportExportService->generatePdfContent(
            family: $family,
            member: $membership,
            filters: $request->validated()
        );

        $filename = 'laporan-keuangan-'.$family->uuid.'.pdf';

        return response($pdfContent, 200, [
            'Content-Type' => 'application/pdf',
            'Content-Disposition' => 'attachment; filename="'.$filename.'"',
        ]);
    }

    public function exportExcel(ReportFilterRequest $request): Response
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanExportReports($membership);

        $xlsxContent = $this->reportExportService->generateExcelXlsxContent(
            family: $family,
            member: $membership,
            filters: $request->validated()
        );

        $filename = 'laporan-keuangan-'.$family->uuid.'.xlsx';

        return response($xlsxContent, 200, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'Content-Disposition' => 'attachment; filename="'.$filename.'"',
        ]);
    }

    private function assertCanViewReports(FamilyMember $membership): void
    {
        if (! $membership->hasPermission('report.view')) {
            throw new BusinessRuleException(
                message: 'Anda tidak memiliki hak akses untuk melihat laporan keuangan.',
                errorCode: 'FORBIDDEN_REPORT_ACCESS',
                statusCode: 403
            );
        }
    }

    private function assertCanExportReports(FamilyMember $membership): void
    {
        if (! $membership->hasPermission('report.export')) {
            throw new BusinessRuleException(
                message: 'Anda tidak memiliki hak akses untuk mengekspor laporan keuangan.',
                errorCode: 'FORBIDDEN_REPORT_EXPORT',
                statusCode: 403
            );
        }
    }
}
