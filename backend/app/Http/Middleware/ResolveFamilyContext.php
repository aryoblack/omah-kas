<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use App\Exceptions\BusinessRuleException;
use App\Models\User;
use App\Services\FamilyService;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class ResolveFamilyContext
{
    public function __construct(
        private readonly FamilyService $familyService
    ) {}

    public function handle(Request $request, Closure $next, string $required = 'required'): Response
    {
        /** @var User|null $user */
        $user = $request->user();

        if ($user === null) {
            return $next($request);
        }

        $identifier = $request->route('family')
            ?? $request->route('id')
            ?? $request->header('X-Family-ID')
            ?? $request->query('family_id')
            ?? $user->default_family_id;

        if ($identifier === null || $identifier === '') {
            if ($required === 'optional') {
                return $next($request);
            }

            throw new BusinessRuleException(
                message: 'Konteks keluarga aktif belum dipilih. Sertakan header X-Family-ID atau pilih keluarga aktif.',
                errorCode: 'FAMILY_CONTEXT_REQUIRED',
                statusCode: 422
            );
        }

        $family = $this->familyService->findFamilyByIdentifierOrFail($identifier);
        $membership = $this->familyService->getActiveMembershipOrFail($user, $family);

        $request->attributes->set('active_family', $family);
        $request->attributes->set('active_membership', $membership);

        return $next($request);
    }
}
