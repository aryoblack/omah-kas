<?php

declare(strict_types=1);

namespace App\Models\Concerns;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Str;

trait HasUuid
{
    public static function bootHasUuid(): void
    {
        static::creating(function (Model $model): void {
            $column = $model->getUuidColumnName();

            if (empty($model->getAttribute($column))) {
                $model->setAttribute($column, (string) Str::uuid7());
            }
        });
    }

    public function getUuidColumnName(): string
    {
        return property_exists($this, 'uuidColumn') ? (string) $this->uuidColumn : 'uuid';
    }
}
