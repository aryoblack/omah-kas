<?php

namespace App\Models;

use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Model;

class DeveloperFeedback extends Model
{
    use HasUuid;

    protected $fillable = [
        'user_id',
        'name',
        'email',
        'category',
        'message',
        'app_version',
        'platform',
    ];
}
