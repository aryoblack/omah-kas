<?php

declare(strict_types=1);

namespace App\Services;

use InvalidArgumentException;

final class FinancialMathService
{
    public const SCALE = 2;

    public function normalize(string|int|float $value): string
    {
        if (is_float($value)) {
            throw new InvalidArgumentException('Floating-point values are prohibited in financial calculations. Pass a string or integer.');
        }

        $stringValue = trim((string) $value);

        if (! preg_match('/^-?\d+(\.\d{1,6})?$/', $stringValue)) {
            throw new InvalidArgumentException("Invalid monetary amount format: [{$stringValue}].");
        }

        return bcadd($stringValue, '0.00', self::SCALE);
    }

    public function assertPositive(string|int $value): string
    {
        $normalized = $this->normalize($value);

        if ($this->compare($normalized, '0.00') <= 0) {
            throw new InvalidArgumentException("Monetary amount must be strictly greater than zero, got [{$normalized}].");
        }

        return $normalized;
    }

    public function assertNonNegative(string|int $value): string
    {
        $normalized = $this->normalize($value);

        if ($this->compare($normalized, '0.00') < 0) {
            throw new InvalidArgumentException("Monetary amount cannot be negative, got [{$normalized}].");
        }

        return $normalized;
    }

    public function add(string|int $left, string|int $right): string
    {
        return bcadd($this->normalize($left), $this->normalize($right), self::SCALE);
    }

    public function subtract(string|int $left, string|int $right): string
    {
        return bcsub($this->normalize($left), $this->normalize($right), self::SCALE);
    }

    public function multiply(string|int $left, string|int $right): string
    {
        return bcmul($this->normalize($left), $this->normalize($right), self::SCALE);
    }

    public function compare(string|int $left, string|int $right): int
    {
        return bccomp($this->normalize($left), $this->normalize($right), self::SCALE);
    }

    public function equals(string|int $left, string|int $right): bool
    {
        return $this->compare($left, $right) === 0;
    }

    public function calculateLedgerBalance(string|int $initialBalance, string|int $totalCredit, string|int $totalDebit): string
    {
        $withCredits = $this->add($initialBalance, $totalCredit);

        return $this->subtract($withCredits, $totalDebit);
    }

    public function percentage(string|int $part, string|int $whole): string
    {
        $normalizedWhole = $this->normalize($whole);

        if ($this->compare($normalizedWhole, '0.00') <= 0) {
            return '0.00';
        }

        $scaledPart = bcmul($this->normalize($part), '100', 4);

        return bcdiv($scaledPart, $normalizedWhole, self::SCALE);
    }
}
