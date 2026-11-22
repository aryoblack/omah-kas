<?php

declare(strict_types=1);

namespace Tests\Unit;

use App\Services\FinancialMathService;
use InvalidArgumentException;
use PHPUnit\Framework\TestCase;

class FinancialMathServiceTest extends TestCase
{
    private FinancialMathService $math;

    protected function setUp(): void
    {
        parent::setUp();
        $this->math = new FinancialMathService;
    }

    public function test_it_adds_and_subtracts_monetary_amounts_with_bcmath_precision(): void
    {
        $sum = $this->math->add('1500000.25', '249999.75');
        $this->assertSame('1750000.00', $sum);

        $diff = $this->math->subtract($sum, '500000.50');
        $this->assertSame('1249999.50', $diff);
    }

    public function test_it_calculates_ledger_balance_using_initial_plus_credit_minus_debit(): void
    {
        $balance = $this->math->calculateLedgerBalance(
            initialBalance: '1000000.00',
            totalCredit: '5500000.50',
            totalDebit: '2150000.25'
        );

        $this->assertSame('4350000.25', $balance);
    }

    public function test_it_rejects_floating_point_inputs_to_prevent_precision_loss(): void
    {
        $this->expectException(InvalidArgumentException::class);
        $this->expectExceptionMessage('Floating-point values are prohibited');

        $this->math->normalize(150000.55);
    }

    public function test_it_validates_strictly_positive_monetary_amounts(): void
    {
        $this->assertSame('10000.00', $this->math->assertPositive('10000'));

        $this->expectException(InvalidArgumentException::class);
        $this->math->assertPositive('0.00');
    }

    public function test_it_calculates_budget_percentage_accurately(): void
    {
        $this->assertSame('75.00', $this->math->percentage('750000.00', '1000000.00'));
        $this->assertSame('0.00', $this->math->percentage('50000.00', '0.00'));
    }
}
