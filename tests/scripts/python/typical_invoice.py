"""Invoice generator"""
from dataclasses import dataclass, field, asdict
from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_UP
from typing import List, Optional
import textwrap

CENT = Decimal("0.01")


@dataclass
class LineItem:
    description: str
    quantity: int
    unit_price: Decimal
    discount: Decimal = Decimal("0")

    @property
    def total(self) -> Decimal:
        gross = self.unit_price * self.quantity
        return (gross * (1 - self.discount)).quantize(CENT, rounding=ROUND_HALF_UP)


@dataclass
class Customer:
    name: str
    address: str
    vat_id: Optional[str] = None


@dataclass
class Invoice:
    number: int
    customer: Customer
    issued: date
    items: List[LineItem] = field(default_factory=list)
    vat_rate: Decimal = Decimal("0.19")
    notes: str = ""

    @property
    def subtotal(self) -> Decimal:
        return sum((item.total for item in self.items), Decimal("0"))

    @property
    def vat(self) -> Decimal:
        return (self.subtotal * self.vat_rate).quantize(CENT, rounding=ROUND_HALF_UP)

    @property
    def due(self) -> date:
        return self.issued + timedelta(days=14)

    def render(self, width: int = 64) -> str:
        lines = [f"INVOICE #{self.number:05d}".center(width), "=" * width,
                 f"{'Customer:':<12}{self.customer.name}", textwrap.indent(self.customer.address, " " * 12),
                 f"{'Date:':<12}{self.issued:%d.%m.%Y}", f"{'Due:':<12}{self.due:%d.%m.%Y}", "-" * width,
                 f"{'Description':<30}{'Qty':>5}{'Price':>12}{'Total':>15}", "-" * width]
        for item in self.items:
            name = textwrap.shorten(item.description, width=28, placeholder="...")
            lines.append(f"{name:<30}{item.quantity:>5}{item.unit_price:>12,.2f}{item.total:>15,.2f}")
        lines += ["-" * width, f"{'Subtotal':>47}{self.subtotal:>15,.2f}", f"{f'VAT {self.vat_rate:.0%}':>47}{self.vat:>15,.2f}",
                  f"{'TOTAL':>47}{self.subtotal + self.vat:>15,.2f}", "=" * width]
        if self.notes:
            lines.append(textwrap.fill(self.notes, width))
        return "\n".join(lines)


invoice = Invoice(42, Customer("ACME GmbH", "Main Street 1\n12345 Berlin", "DE123456789"), date(2024, 2, 20),
                  [LineItem("Consulting, on site, including travel expenses", 3, Decimal("120.50")),
                   LineItem("Laptop", 2, Decimal("1249.99"), Decimal("0.10")), LineItem("Cable", 10, Decimal("3.333"))],
                  notes="Thank you for your business! Please pay within 14 days without deduction to the account that is given below.")
print(invoice.render())
print(asdict(invoice.items[1]))
print(invoice.customer)
print(LineItem("a", 1, Decimal("1")) == LineItem("a", 1, Decimal("1.0")))
print(repr(invoice)[:150])
print(Decimal("1") / Decimal("3"), Decimal("2.675").quantize(CENT), round(Decimal("2.665"), 2), float(Decimal("0.1")) + 0.2)
