<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Responses\ApiResponse;
use App\Models\DeveloperFeedback;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class DeveloperFeedbackController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $validated = $request->validate([
            'category' => ['required', 'string', Rule::in(['suggestion', 'bug', 'other'])],
            'message' => ['required', 'string', 'min:3', 'max:5000'],
            'app_version' => ['nullable', 'string', 'max:30'],
            'platform' => ['nullable', 'string', 'max:30'],
        ]);

        $feedback = DeveloperFeedback::query()->create([
            ...$validated,
            'user_id' => $user->id,
            'name' => $user->name,
            'email' => $user->email,
        ]);

        return ApiResponse::created(
            data: ['uuid' => $feedback->uuid],
            message: 'Masukan berhasil dikirim.'
        );
    }
}
