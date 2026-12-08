<?php

declare(strict_types=1);

namespace App\Services;

use App\Exceptions\BusinessRuleException;
use App\Mail\PasswordResetTokenMail;
use App\Models\Device;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Str;
use Laravel\Sanctum\PersonalAccessToken;
use Throwable;

class AuthService
{
    public function __construct(
        private readonly FamilyService $familyService,
        private readonly AuditLogService $auditLog
    ) {}

    /**
     * @param  array<string, mixed>  $data
     * @return array{user: User, token: string, device: Device}
     */
    public function register(array $data, ?Request $request = null): array
    {
        return DB::transaction(function () use ($data, $request): array {
            $user = User::query()->create([
                'name' => trim((string) $data['name']),
                'email' => strtolower(trim((string) $data['email'])),
                'phone' => isset($data['phone']) ? trim((string) $data['phone']) : null,
                'locale' => (string) ($data['locale'] ?? config('app.locale', 'id')),
                'timezone' => (string) ($data['timezone'] ?? config('app.timezone', 'Asia/Jakarta')),
                'password' => $data['password'],
            ]);

            if (! empty($data['family_name'])) {
                $this->familyService->createFamily($user, [
                    'name' => (string) $data['family_name'],
                    'currency_code' => $data['currency_code'] ?? config('app.currency', 'IDR'),
                    'timezone' => $user->timezone,
                    'set_as_default' => true,
                ], $request);
            }

            $device = $this->upsertDevice($user, $data, $request);
            $token = $user->createToken($device->device_identifier)->plainTextToken;

            $this->auditLog->record(
                action: 'auth.registered',
                auditable: $user,
                user: $user,
                newValues: ['email' => $user->email, 'device_uuid' => $device->uuid],
                request: $request,
                device: $device
            );

            return [
                'user' => $user->fresh(['defaultFamily', 'familyMemberships.family', 'familyMemberships.role.permissions']),
                'token' => $token,
                'device' => $device,
            ];
        });
    }

    /**
     * @param  array<string, mixed>  $data
     * @return array{user: User, token: string, device: Device}
     */
    public function login(array $data, ?Request $request = null): array
    {
        $email = strtolower(trim((string) $data['email']));

        /** @var User|null $user */
        $user = User::query()->where('email', $email)->first();

        if ($user === null || ! Hash::check((string) $data['password'], $user->password)) {
            throw new BusinessRuleException(
                message: 'Email atau kata sandi yang Anda masukkan salah.',
                errorCode: 'INVALID_CREDENTIALS',
                statusCode: 401
            );
        }

        return DB::transaction(function () use ($user, $data, $request): array {
            $device = $this->upsertDevice($user, $data, $request);

            // Revoke previous tokens tied to the same device_identifier so tokens do not leak
            $user->tokens()->where('name', $device->device_identifier)->delete();

            $token = $user->createToken($device->device_identifier)->plainTextToken;

            $this->auditLog->record(
                action: 'auth.logged_in',
                auditable: $user,
                user: $user,
                newValues: ['device_uuid' => $device->uuid, 'platform' => $device->platform],
                request: $request,
                device: $device
            );

            return [
                'user' => $user->fresh(['defaultFamily', 'familyMemberships.family', 'familyMemberships.role.permissions']),
                'token' => $token,
                'device' => $device,
            ];
        });
    }

    public function logout(User $user, ?Request $request = null): void
    {
        /** @var PersonalAccessToken|null $currentToken */
        $currentToken = $user->currentAccessToken();

        if ($currentToken instanceof PersonalAccessToken) {
            $tokenName = $currentToken->name;
            $currentToken->delete();

            Device::query()
                ->where('user_id', $user->id)
                ->where('device_identifier', $tokenName)
                ->update(['last_active_at' => now()]);
        } else {
            $user->tokens()->delete();
        }

        $this->auditLog->record(
            action: 'auth.logged_out',
            auditable: $user,
            user: $user,
            request: $request
        );
    }

    public function logoutAll(User $user, ?Request $request = null): void
    {
        $user->tokens()->delete();

        Device::query()
            ->where('user_id', $user->id)
            ->whereNull('revoked_at')
            ->update(['revoked_at' => now()]);

        $this->auditLog->record(
            action: 'auth.logged_out_all',
            auditable: $user,
            user: $user,
            request: $request
        );
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateProfile(User $user, array $data, ?Request $request = null): User
    {
        $oldValues = $user->only(['name', 'phone', 'locale', 'timezone']);

        $user->fill(array_filter([
            'name' => isset($data['name']) ? trim((string) $data['name']) : null,
            'phone' => array_key_exists('phone', $data) ? $data['phone'] : $user->phone,
            'locale' => $data['locale'] ?? null,
            'timezone' => $data['timezone'] ?? null,
        ], fn ($val) => $val !== null));

        if (array_key_exists('phone', $data) && $data['phone'] === null) {
            $user->phone = null;
        }

        if (! empty($data['password'])) {
            if (empty($data['current_password']) || ! Hash::check((string) $data['current_password'], $user->password)) {
                throw new BusinessRuleException(
                    message: 'Kata sandi saat ini tidak sesuai.',
                    errorCode: 'INVALID_CURRENT_PASSWORD',
                    statusCode: 422,
                    errors: ['current_password' => ['Kata sandi saat ini tidak sesuai.']]
                );
            }

            $user->password = (string) $data['password'];
        }

        $user->save();

        $this->auditLog->record(
            action: 'auth.profile_updated',
            auditable: $user,
            user: $user,
            oldValues: $oldValues,
            newValues: $user->only(['name', 'phone', 'locale', 'timezone']),
            request: $request
        );

        return $user->fresh(['defaultFamily', 'familyMemberships.family', 'familyMemberships.role.permissions']);
    }

    public function requestPasswordResetToken(string $email, ?Request $request = null): ?string
    {
        $normalizedEmail = strtolower(trim($email));

        /** @var User|null $user */
        $user = User::query()->where('email', $normalizedEmail)->first();

        if ($user === null) {
            return null;
        }

        $plainToken = Str::upper(Str::random(8));

        DB::table('password_reset_tokens')->updateOrInsert(
            ['email' => $normalizedEmail],
            [
                'token' => Hash::make($plainToken),
                'created_at' => now(),
            ]
        );

        try {
            Mail::to($user->email)->send(new PasswordResetTokenMail($user, $plainToken));
        } catch (Throwable $exception) {
            Log::error('Failed to send password reset email.', [
                'email' => $normalizedEmail,
                'error' => $exception->getMessage(),
            ]);

            throw new BusinessRuleException(
                message: 'Gagal mengirim email reset kata sandi. Periksa konfigurasi email server.',
                errorCode: 'MAIL_DELIVERY_FAILED',
                statusCode: 503
            );
        }

        $this->auditLog->record(
            action: 'auth.password_reset_requested',
            auditable: $user,
            user: $user,
            newValues: ['email' => $normalizedEmail],
            request: $request
        );

        return $plainToken;
    }

    public function resetPasswordWithToken(string $email, string $token, string $newPassword, ?Request $request = null): void
    {
        $normalizedEmail = strtolower(trim($email));

        $record = DB::table('password_reset_tokens')
            ->where('email', $normalizedEmail)
            ->first();

        if ($record === null || ! Hash::check(trim($token), (string) $record->token)) {
            throw new BusinessRuleException(
                message: 'Token pengaturan ulang kata sandi tidak valid.',
                errorCode: 'INVALID_PASSWORD_RESET_TOKEN',
                statusCode: 422
            );
        }

        if ($record->created_at !== null && now()->diffInMinutes($record->created_at) > 60) {
            DB::table('password_reset_tokens')->where('email', $normalizedEmail)->delete();

            throw new BusinessRuleException(
                message: 'Token pengaturan ulang kata sandi telah kedaluwarsa.',
                errorCode: 'EXPIRED_PASSWORD_RESET_TOKEN',
                statusCode: 422
            );
        }

        /** @var User|null $user */
        $user = User::query()->where('email', $normalizedEmail)->first();
        if ($user === null) {
            throw new BusinessRuleException(
                message: 'Pengguna tidak ditemukan.',
                errorCode: 'USER_NOT_FOUND',
                statusCode: 404
            );
        }

        DB::transaction(function () use ($user, $normalizedEmail, $newPassword, $request): void {
            $user->forceFill([
                'password' => $newPassword,
                'remember_token' => Str::random(60),
            ])->save();

            // Revoke all existing tokens when password is reset
            $user->tokens()->delete();

            DB::table('password_reset_tokens')->where('email', $normalizedEmail)->delete();

            $this->auditLog->record(
                action: 'auth.password_reset_completed',
                auditable: $user,
                user: $user,
                request: $request
            );
        });
    }

    /**
     * @param  array<string, mixed>  $data
     */
    private function upsertDevice(User $user, array $data, ?Request $request = null): Device
    {
        $identifier = (string) ($data['device_identifier']
            ?? $request?->header('X-Device-ID')
            ?? $request?->header('X-Device-UUID')
            ?? 'default-mobile-device');

        $deviceName = (string) ($data['device_name'] ?? 'Perangkat Mobile');
        $platform = strtolower((string) ($data['platform'] ?? 'android'));

        return Device::query()->updateOrCreate(
            [
                'user_id' => $user->id,
                'device_identifier' => $identifier,
            ],
            [
                'device_name' => $deviceName,
                'platform' => in_array($platform, ['android', 'ios', 'web'], true) ? $platform : 'android',
                'os_version' => $data['os_version'] ?? null,
                'app_version' => $data['app_version'] ?? null,
                'fcm_token' => $data['fcm_token'] ?? null,
                'last_active_at' => now(),
                'revoked_at' => null,
            ]
        );
    }
}
