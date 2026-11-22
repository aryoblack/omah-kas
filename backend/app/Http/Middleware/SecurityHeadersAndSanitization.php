<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class SecurityHeadersAndSanitization
{
    public function handle(Request $request, Closure $next): Response
    {
        // Sanitize incoming string inputs against basic script injection while preserving passwords
        $input = $request->all();
        if ($input !== []) {
            $request->merge($this->sanitizeArray($input));
        }

        $response = $next($request);

        $response->headers->set('X-Content-Type-Options', 'nosniff');
        $response->headers->set('X-Frame-Options', 'DENY');
        $response->headers->set('X-XSS-Protection', '1; mode=block');
        $response->headers->set('Referrer-Policy', 'strict-origin-when-cross-origin');

        return $response;
    }

    /**
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    private function sanitizeArray(array $data): array
    {
        $preserveKeys = ['password', 'password_confirmation', 'current_password'];

        foreach ($data as $key => $value) {
            if (in_array((string) $key, $preserveKeys, true)) {
                continue;
            }

            if (is_array($value)) {
                $data[$key] = $this->sanitizeArray($value);
            } elseif (is_string($value)) {
                $data[$key] = trim(strip_tags($value));
            }
        }

        return $data;
    }
}
