<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Auth\ForgotPasswordRequest;
use App\Http\Requests\Api\V1\Auth\LoginRequest;
use App\Http\Requests\Api\V1\Auth\RegisterRequest;
use App\Http\Requests\Api\V1\Auth\ResetPasswordRequest;
use App\Http\Requests\Api\V1\Auth\UpdateProfileRequest;
use App\Http\Resources\Api\V1\DeviceResource;
use App\Http\Resources\Api\V1\UserResource;
use App\Http\Responses\ApiResponse;
use App\Models\User;
use App\Services\AuthService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AuthController extends Controller
{
    public function __construct(
        private readonly AuthService $authService
    ) {}

    public function register(RegisterRequest $request): JsonResponse
    {
        $result = $this->authService->register($request->validated(), $request);

        return ApiResponse::created(
            data: [
                'token_type' => 'Bearer',
                'access_token' => $result['token'],
                'user' => new UserResource($result['user']),
                'device' => new DeviceResource($result['device']),
            ],
            message: 'Registrasi akun berhasil.'
        );
    }

    public function login(LoginRequest $request): JsonResponse
    {
        $result = $this->authService->login($request->validated(), $request);

        return ApiResponse::success(
            data: [
                'token_type' => 'Bearer',
                'access_token' => $result['token'],
                'user' => new UserResource($result['user']),
                'device' => new DeviceResource($result['device']),
            ],
            message: 'Login berhasil.'
        );
    }

    public function logout(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $this->authService->logout($user, $request);

        return ApiResponse::success(
            message: 'Sesi perangkat berhasil diakhiri.'
        );
    }

    public function logoutAll(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $this->authService->logoutAll($user, $request);

        return ApiResponse::success(
            message: 'Seluruh sesi perangkat berhasil diakhiri.'
        );
    }

    public function me(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $user->load(['defaultFamily', 'familyMemberships.family', 'familyMemberships.role.permissions']);

        return ApiResponse::success(
            data: new UserResource($user),
            message: 'Profil pengguna berhasil dimuat.'
        );
    }

    public function updateProfile(UpdateProfileRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $updatedUser = $this->authService->updateProfile($user, $request->validated(), $request);

        return ApiResponse::success(
            data: new UserResource($updatedUser),
            message: 'Profil pengguna berhasil diperbarui.'
        );
    }

    public function forgotPassword(ForgotPasswordRequest $request): JsonResponse
    {
        $this->authService->requestPasswordResetToken(
            (string) $request->validated('email'),
            $request
        );

        return ApiResponse::success(
            message: 'Jika email terdaftar, instruksi pengaturan ulang kata sandi telah diproses.'
        );
    }

    public function resetPassword(ResetPasswordRequest $request): JsonResponse
    {
        $this->authService->resetPasswordWithToken(
            email: (string) $request->validated('email'),
            token: (string) $request->validated('token'),
            newPassword: (string) $request->validated('password'),
            request: $request
        );

        return ApiResponse::success(
            message: 'Kata sandi berhasil diatur ulang. Silakan login kembali.'
        );
    }
}
