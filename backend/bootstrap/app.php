<?php

declare(strict_types=1);

use App\Exceptions\BusinessRuleException;
use App\Http\Middleware\ResolveFamilyContext;
use App\Http\Middleware\SecurityHeadersAndSanitization;
use App\Http\Middleware\VerifyIdempotencyKey;
use App\Http\Responses\ApiResponse;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpKernel\Exception\AccessDeniedHttpException;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->append(SecurityHeadersAndSanitization::class);
        $middleware->append(SecurityHeadersAndSanitization::class);
        $middleware->alias([
            'family.context' => ResolveFamilyContext::class,
            'idempotency' => VerifyIdempotencyKey::class,
        ]);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*') || $request->expectsJson(),
        );

        $exceptions->render(function (Throwable $e, Request $request) {
            if (! $request->is('api/*') && ! $request->expectsJson()) {
                return null;
            }

            if ($e instanceof ValidationException) {
                return ApiResponse::error(
                    message: 'Data yang dikirimkan tidak valid.',
                    errorCode: 'VALIDATION_ERROR',
                    status: $e->status,
                    errors: $e->errors(),
                );
            }

            if ($e instanceof BusinessRuleException) {
                return ApiResponse::error(
                    message: $e->getMessage(),
                    errorCode: $e->getErrorCode(),
                    status: $e->getStatusCode(),
                    errors: $e->getErrors(),
                );
            }

            if ($e instanceof AuthenticationException) {
                return ApiResponse::error(
                    message: 'Sesi otentikasi tidak valid atau telah berakhir. Silakan login kembali.',
                    errorCode: 'UNAUTHENTICATED',
                    status: 401,
                );
            }

            if ($e instanceof AuthorizationException || $e instanceof AccessDeniedHttpException) {
                return ApiResponse::error(
                    message: 'Anda tidak memiliki hak akses untuk melakukan operasi ini.',
                    errorCode: 'FORBIDDEN',
                    status: 403,
                );
            }

            if ($e instanceof ModelNotFoundException || $e instanceof NotFoundHttpException) {
                return ApiResponse::error(
                    message: 'Sumber daya atau endpoint yang diminta tidak ditemukan.',
                    errorCode: 'NOT_FOUND',
                    status: 404,
                );
            }

            if ($e instanceof ThrottleRequestsException) {
                return ApiResponse::error(
                    message: 'Terlalu banyak permintaan. Silakan coba beberapa saat lagi.',
                    errorCode: 'TOO_MANY_REQUESTS',
                    status: 429,
                );
            }

            if ($e instanceof HttpExceptionInterface) {
                return ApiResponse::error(
                    message: $e->getMessage() !== '' ? $e->getMessage() : 'Permintaan tidak dapat diproses.',
                    errorCode: 'HTTP_ERROR',
                    status: $e->getStatusCode(),
                );
            }

            return ApiResponse::error(
                message: 'Terjadi kesalahan internal pada server.',
                errorCode: 'INTERNAL_SERVER_ERROR',
                status: 500,
            );
        });
    })->create();
