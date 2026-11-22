<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\BusinessRuleException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Report\ReportFilterRequest;
use App\Http\Responses\ApiResponse;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Services\ReportService;
use Illuminate\Http\JsonResponse;

class DashboardController extends Controller
{
    public function __construct(
        private readonly ReportService $reportService
    ) {}

    public function index(ReportFilterRequest $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanViewReports($membership);

        $data = $this->reportService->getDashboardSummary(
            family: $family,
            member: $membership,
            filters: $request->validated()
        );

        return ApiResponse::success(
            data: $data,
            message: 'Ringkasan dashboard keuangan keluarga berhasil dimuat.'
        );
    }

    public function cashflow(ReportFilterRequest $request): JsonResponse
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
            message: 'Data grafik arus kas dashboard berhasil dimuat.'
        );
    }

    public function categories(ReportFilterRequest $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $this->assertCanViewReports($membership);

        $filters = $request->validated();
        $filters['type'] = $filters['type'] ?? 'expense';

        $data = $this->reportService->getCategoryBreakdown(
            family: $family,
            member: $membership,
            filters: $filters
        );

        return ApiResponse::success(
            data: $data,
            message: 'Data komposisi kategori dashboard berhasil dimuat.'
        );
    }

    private function assertCanViewReports(FamilyMember $membership): void
    {
        if (! $membership->hasPermission('report.view')) {
            throw new BusinessRuleException(
                message: 'Anda tidak memiliki hak akses untuk melihat dashboard dan laporan keuangan.',
                errorCode: 'FORBIDDEN_REPORT_ACCESS',
                statusCode: 403
            );
        }
    }
}
