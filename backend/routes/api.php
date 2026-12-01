<?php

declare(strict_types=1);

use App\Http\Controllers\Api\V1\ActivityLogController;
use App\Http\Controllers\Api\V1\AppVersionController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\BillAndRecurringController;
use App\Http\Controllers\Api\V1\BudgetController;
use App\Http\Controllers\Api\V1\CategoryController;
use App\Http\Controllers\Api\V1\DashboardController;
use App\Http\Controllers\Api\V1\DebtController;
use App\Http\Controllers\Api\V1\DeveloperFeedbackController;
use App\Http\Controllers\Api\V1\FamilyController;
use App\Http\Controllers\Api\V1\HealthController;
use App\Http\Controllers\Api\V1\NotificationController;
use App\Http\Controllers\Api\V1\ReportController;
use App\Http\Controllers\Api\V1\SavingsGoalController;
use App\Http\Controllers\Api\V1\SyncController;
use App\Http\Controllers\Api\V1\TransactionController;
use App\Http\Controllers\Api\V1\WalletController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->name('api.v1.')->group(function (): void {
    Route::get('/health', HealthController::class)->name('health');
    Route::get('/app-version', AppVersionController::class)->name('app-version');
    Route::post('/developer-feedback', [DeveloperFeedbackController::class, 'store'])
        ->middleware('throttle:api')
        ->name('developer-feedback.store');

    // Authentication Public Endpoints (Protected by 'throttle:auth')
    Route::prefix('auth')->name('auth.')->group(function (): void {
        Route::middleware('throttle:auth')->group(function (): void {
            Route::post('/register', [AuthController::class, 'register'])->name('register');
            Route::post('/login', [AuthController::class, 'login'])->name('login');
            Route::post('/forgot-password', [AuthController::class, 'forgotPassword'])->name('forgot-password');
            Route::post('/reset-password', [AuthController::class, 'resetPassword'])->name('reset-password');
        });

        // Authenticated Auth Endpoints
        Route::middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
            Route::post('/logout', [AuthController::class, 'logout'])->name('logout');
            Route::post('/logout-all', [AuthController::class, 'logoutAll'])->name('logout-all');
            Route::get('/me', [AuthController::class, 'me'])->name('me');
            Route::put('/profile', [AuthController::class, 'updateProfile'])->name('profile.update');
        });
    });

    // Protected Application Endpoints
    Route::middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
        // Family & Membership Endpoints
        Route::get('/families', [FamilyController::class, 'index'])->name('families.index');
        Route::post('/families', [FamilyController::class, 'store'])->name('families.store');
        Route::get('/families/{id}', [FamilyController::class, 'show'])->name('families.show');
        Route::put('/families/{id}', [FamilyController::class, 'update'])->name('families.update');
        Route::post('/families/{id}/switch', [FamilyController::class, 'switchFamily'])->name('families.switch');
        Route::post('/families/{id}/reset', [FamilyController::class, 'resetFamily'])->name('families.reset');
        Route::post('/families/{id}/reset-personal', [FamilyController::class, 'resetPersonalData'])->name('families.reset-personal');

        Route::get('/families/{id}/roles', [FamilyController::class, 'roles'])->name('families.roles');
        Route::get('/families/{id}/members', [FamilyController::class, 'members'])->name('families.members.index');
        Route::put('/families/{id}/members/{memberId}', [FamilyController::class, 'updateMember'])->name('families.members.update');
        Route::delete('/families/{id}/members/{memberId}', [FamilyController::class, 'removeMember'])->name('families.members.destroy');

        Route::post('/families/{id}/invitations', [FamilyController::class, 'invite'])->name('families.invitations.store');
        Route::post('/invitations/accept', [FamilyController::class, 'acceptInvitation'])->name('invitations.accept');

        // Notifications Endpoints (/api/v1/notifications)
        Route::get('/notifications', [NotificationController::class, 'index'])->name('notifications.index');
        Route::post('/notifications/read-all', [NotificationController::class, 'markAllAsRead'])->name('notifications.read-all');
        Route::post('/notifications/{id}/read', [NotificationController::class, 'markAsRead'])->name('notifications.read');

        // Attachment download endpoint
        Route::get('/attachments/{uuid}/download', [TransactionController::class, 'downloadAttachment'])
            ->name('attachments.download');

        // Transaction item endpoints (support optional family.context)
        Route::middleware(['family.context:optional', 'idempotency'])->group(function (): void {
            Route::get('/transactions/{uuid}', [TransactionController::class, 'show'])->name('transactions.show');
            Route::put('/transactions/{uuid}', [TransactionController::class, 'update'])->name('transactions.update');
            Route::delete('/transactions/{uuid}', [TransactionController::class, 'destroy'])->name('transactions.destroy');
            Route::post('/transactions/{uuid}/restore', [TransactionController::class, 'restore'])->name('transactions.restore');
            Route::post('/transactions/{uuid}/attachments', [TransactionController::class, 'uploadAttachment'])->name('transactions.attachments.store');
        });

        // Family-Scoped Financial Endpoints (Resolved via X-Family-ID header, route {family}, or user default_family_id)
        Route::middleware(['family.context', 'idempotency'])->group(function (): void {
            // Dashboard Endpoints (/api/v1/dashboard)
            Route::get('/dashboard', [DashboardController::class, 'index'])->name('dashboard.index');
            Route::get('/dashboard/cashflow', [DashboardController::class, 'cashflow'])->name('dashboard.cashflow');
            Route::get('/dashboard/categories', [DashboardController::class, 'categories'])->name('dashboard.categories');
            Route::get('/families/{family}/dashboard', [DashboardController::class, 'index'])->name('families.dashboard.index');

            // Reports Endpoints (/api/v1/reports)
            Route::get('/reports/summary', [ReportController::class, 'summary'])->name('reports.summary');
            Route::get('/reports/income-expense', [ReportController::class, 'incomeExpense'])->name('reports.income-expense');
            Route::get('/reports/cashflow', [ReportController::class, 'incomeExpense'])->name('reports.cashflow');
            Route::get('/reports/categories', [ReportController::class, 'categories'])->name('reports.categories');
            Route::get('/reports/wallets', [ReportController::class, 'wallets'])->name('reports.wallets');
            Route::get('/reports/members', [ReportController::class, 'members'])->name('reports.members');
            Route::get('/reports/export/pdf', [ReportController::class, 'exportPdf'])->name('reports.export.pdf');
            Route::get('/reports/export/excel', [ReportController::class, 'exportExcel'])->name('reports.export.excel');

            // Nested Family Reports Endpoints (/api/v1/families/{family}/reports/*)
            Route::get('/families/{family}/reports/summary', [ReportController::class, 'summary'])->name('families.reports.summary');
            Route::get('/families/{family}/reports/income-expense', [ReportController::class, 'incomeExpense'])->name('families.reports.income-expense');
            Route::get('/families/{family}/reports/cashflow', [ReportController::class, 'incomeExpense'])->name('families.reports.cashflow');
            Route::get('/families/{family}/reports/categories', [ReportController::class, 'categories'])->name('families.reports.categories');
            Route::get('/families/{family}/reports/wallets', [ReportController::class, 'wallets'])->name('families.reports.wallets');
            Route::get('/families/{family}/reports/members', [ReportController::class, 'members'])->name('families.reports.members');

            // Primary Budget Routes (/api/v1/budgets)
            Route::get('/budgets', [BudgetController::class, 'index'])->name('budgets.index');
            Route::post('/budgets', [BudgetController::class, 'store'])->name('budgets.store');
            Route::post('/budgets/copy-previous', [BudgetController::class, 'copyPrevious'])->name('budgets.copy-previous');
            Route::get('/budgets/{budgetId}', [BudgetController::class, 'show'])->name('budgets.show');
            Route::put('/budgets/{budgetId}', [BudgetController::class, 'update'])->name('budgets.update');
            Route::delete('/budgets/{budgetId}', [BudgetController::class, 'destroy'])->name('budgets.destroy');
            Route::get('/budgets/{budgetId}/progress', [BudgetController::class, 'progress'])->name('budgets.progress');

            // Nested Family Budget Routes (/api/v1/families/{family}/budgets)
            Route::get('/families/{family}/budgets', [BudgetController::class, 'index'])->name('families.budgets.index');
            Route::post('/families/{family}/budgets', [BudgetController::class, 'store'])->name('families.budgets.store');
            Route::post('/families/{family}/budgets/copy-previous', [BudgetController::class, 'copyPrevious'])->name('families.budgets.copy-previous');
            Route::get('/families/{family}/budgets/{budgetId}/progress', [BudgetController::class, 'progress'])->name('families.budgets.progress');

            // Savings Goals Routes (/api/v1/savings-goals)
            Route::get('/savings-goals', [SavingsGoalController::class, 'index'])->name('savings-goals.index');
            Route::post('/savings-goals', [SavingsGoalController::class, 'store'])->name('savings-goals.store');
            Route::put('/savings-goals/{goalId}', [SavingsGoalController::class, 'update'])->name('savings-goals.update');
            Route::delete('/savings-goals/{goalId}', [SavingsGoalController::class, 'destroy'])->name('savings-goals.destroy');
            Route::post('/savings-goals/{goalId}/entries', [SavingsGoalController::class, 'recordEntry'])->name('savings-goals.entries.store');
            Route::post('/savings-goals/{goalId}/contributions', [SavingsGoalController::class, 'recordEntry'])->name('savings-goals.contributions.store');
            Route::get('/families/{family}/savings-goals', [SavingsGoalController::class, 'index'])->name('families.savings-goals.index');
            Route::post('/families/{family}/savings-goals', [SavingsGoalController::class, 'store'])->name('families.savings-goals.store');
            Route::post('/families/{family}/savings-goals/{goalId}/entries', [SavingsGoalController::class, 'recordEntry'])->name('families.savings-goals.entries.store');
            Route::post('/families/{family}/savings-goals/{goalId}/contributions', [SavingsGoalController::class, 'recordEntry'])->name('families.savings-goals.contributions.store');

            // Debts & Receivables Routes (/api/v1/debts)
            Route::get('/debts', [DebtController::class, 'index'])->name('debts.index');
            Route::post('/debts', [DebtController::class, 'store'])->name('debts.store');
            Route::put('/debts/{debtId}', [DebtController::class, 'update'])->name('debts.update');
            Route::delete('/debts/{debtId}', [DebtController::class, 'destroy'])->name('debts.destroy');
            Route::post('/debts/{debtId}/payments', [DebtController::class, 'recordPayment'])->name('debts.payments.store');
            Route::get('/families/{family}/debts', [DebtController::class, 'index'])->name('families.debts.index');
            Route::post('/families/{family}/debts', [DebtController::class, 'store'])->name('families.debts.store');
            Route::post('/families/{family}/debts/{debtId}/payments', [DebtController::class, 'recordPayment'])->name('families.debts.payments.store');

            // Bills & Recurring Transactions Routes (/api/v1/bills & /api/v1/recurring-transactions)
            Route::get('/bills', [BillAndRecurringController::class, 'indexBills'])->name('bills.index');
            Route::post('/bills', [BillAndRecurringController::class, 'storeBill'])->name('bills.store');
            Route::put('/bills/{billId}', [BillAndRecurringController::class, 'updateBill'])->name('bills.update');
            Route::delete('/bills/{billId}', [BillAndRecurringController::class, 'destroyBill'])->name('bills.destroy');
            Route::get('/families/{family}/bills', [BillAndRecurringController::class, 'indexBills'])->name('families.bills.index');
            Route::post('/families/{family}/bills', [BillAndRecurringController::class, 'storeBill'])->name('families.bills.store');

            Route::get('/recurring-transactions', [BillAndRecurringController::class, 'indexRecurring'])->name('recurring.index');
            Route::post('/recurring-transactions', [BillAndRecurringController::class, 'storeRecurring'])->name('recurring.store');
            Route::put('/recurring-transactions/{recurringId}', [BillAndRecurringController::class, 'updateRecurring'])->name('recurring.update');
            Route::delete('/recurring-transactions/{recurringId}', [BillAndRecurringController::class, 'destroyRecurring'])->name('recurring.destroy');
            Route::post('/recurring-transactions/{recurringId}/run', [BillAndRecurringController::class, 'runRecurring'])->name('recurring.run');
            Route::get('/families/{family}/recurring-transactions', [BillAndRecurringController::class, 'indexRecurring'])->name('families.recurring.index');
            Route::post('/families/{family}/recurring-transactions', [BillAndRecurringController::class, 'storeRecurring'])->name('families.recurring.store');

            // Primary Wallet Routes (/api/v1/wallets)
            Route::get('/wallets', [WalletController::class, 'index'])->name('wallets.index');
            Route::post('/wallets', [WalletController::class, 'store'])->name('wallets.store');
            Route::get('/wallets/{walletId}', [WalletController::class, 'show'])->name('wallets.show');
            Route::put('/wallets/{walletId}', [WalletController::class, 'update'])->name('wallets.update');
            Route::delete('/wallets/{walletId}', [WalletController::class, 'destroy'])->name('wallets.destroy');
            Route::get('/wallets/{walletId}/balance', [WalletController::class, 'balance'])->name('wallets.balance');
            Route::get('/wallets/{walletId}/entries', [WalletController::class, 'entries'])->name('wallets.entries');
            Route::post('/wallets/{walletId}/reconcile', [WalletController::class, 'reconcile'])->name('wallets.reconcile');

            // Nested Family Wallet Routes (/api/v1/families/{family}/wallets)
            Route::get('/families/{family}/wallets', [WalletController::class, 'index'])->name('families.wallets.index');
            Route::post('/families/{family}/wallets', [WalletController::class, 'store'])->name('families.wallets.store');
            Route::put('/families/{family}/wallets/{walletId}', [WalletController::class, 'update'])->name('families.wallets.update');

            // Primary Category Routes (/api/v1/categories)
            Route::get('/categories', [CategoryController::class, 'index'])->name('categories.index');
            Route::post('/categories', [CategoryController::class, 'store'])->name('categories.store');
            Route::get('/categories/{categoryId}', [CategoryController::class, 'show'])->name('categories.show');
            Route::put('/categories/{categoryId}', [CategoryController::class, 'update'])->name('categories.update');
            Route::delete('/categories/{categoryId}', [CategoryController::class, 'destroy'])->name('categories.destroy');

            // Nested Family Category Routes (/api/v1/families/{family}/categories)
            Route::get('/families/{family}/categories', [CategoryController::class, 'index'])->name('families.categories.index');
            Route::post('/families/{family}/categories', [CategoryController::class, 'store'])->name('families.categories.store');

            // Primary Transaction Collection & Creation Routes (/api/v1/transactions)
            Route::get('/transactions', [TransactionController::class, 'index'])->name('transactions.index');
            Route::post('/transactions', [TransactionController::class, 'store'])->name('transactions.store');
            Route::post('/transactions/transfer', [TransactionController::class, 'transfer'])->name('transactions.transfer');

            // Nested Family Transaction Routes (/api/v1/families/{family}/transactions)
            Route::get('/families/{family}/transactions', [TransactionController::class, 'index'])->name('families.transactions.index');
            Route::post('/families/{family}/transactions', [TransactionController::class, 'store'])->name('families.transactions.store');

            // Activity / Audit Logs (/api/v1/activity-logs)
            Route::get('/activity-logs', [ActivityLogController::class, 'index'])->name('activity-logs.index');

            // Offline Synchronization Endpoints (/api/v1/sync/*)
            Route::prefix('sync')->name('sync.')->group(function (): void {
                Route::post('/register-device', [SyncController::class, 'registerDevice'])->name('register-device');
                Route::post('/push', [SyncController::class, 'push'])->name('push');
                Route::get('/pull', [SyncController::class, 'pull'])->name('pull');
                Route::post('/acknowledge', [SyncController::class, 'acknowledge'])->name('acknowledge');
                Route::get('/status', [SyncController::class, 'status'])->name('status');
                Route::get('/bootstrap', [SyncController::class, 'bootstrap'])->name('bootstrap');
            });
        });
    });
});
