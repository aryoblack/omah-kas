<?php

declare(strict_types=1);

namespace App\Exceptions;

use Exception;

class BusinessRuleException extends Exception
{
    /**
     * @param  array<string, mixed>|null  $errors
     */
    public function __construct(
        string $message,
        private readonly string $errorCode = 'BUSINESS_RULE_VIOLATION',
        private readonly int $statusCode = 422,
        private readonly ?array $errors = null
    ) {
        parent::__construct($message, $statusCode);
    }

    public function getErrorCode(): string
    {
        return $this->errorCode;
    }

    public function getStatusCode(): int
    {
        return $this->statusCode;
    }

    /**
     * @return array<string, mixed>|null
     */
    public function getErrors(): ?array
    {
        return $this->errors;
    }
}
