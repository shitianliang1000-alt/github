#!/usr/bin/env python3
"""Inventory management with JSON storage and logging."""
from __future__ import annotations

import json
import logging
from contextlib import contextmanager
from dataclasses import asdict, dataclass, field
from enum import Enum, auto
from pathlib import Path
from typing import Iterator, Optional

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)-8s] %(name)s: %(message)s", datefmt="%H:%M", filename="inv_t19.log", filemode="w")
log = logging.getLogger("inventory")


class Category(Enum):
    TOOLS = "tools"
    TOYS = "toys"
    FOOD = "food"


class Status(Enum):
    IN_STOCK = auto()
    LOW = auto()
    OUT = auto()


@dataclass(order=True)
class Product:
    sku: str
    name: str = field(compare=False)
    price: float = field(compare=False)
    quantity: int = field(default=0, compare=False)
    category: Category = field(default=Category.TOOLS, compare=False)
    tags: list[str] = field(default_factory=list, compare=False)

    def __post_init__(self):
        if self.price < 0:
            raise ValueError(f"negative price for {self.name}")

    @property
    def status(self) -> Status:
        if self.quantity == 0:
            return Status.OUT
        return Status.LOW if self.quantity < 5 else Status.IN_STOCK


class Inventory:
    def __init__(self, path: str | Path):
        self.path = Path(path)
        self._products: dict[str, Product] = {}

    def __enter__(self) -> Inventory:
        if self.path.exists():
            for d in json.loads(self.path.read_text()):
                d["category"] = Category(d["category"])
                self._products[d["sku"]] = Product(**d)
        return self

    def __exit__(self, exc_type, exc, tb) -> None:
        if exc_type is None:
            data = [asdict(p) | {"category": p.category.value} for p in self]
            self.path.write_text(json.dumps(data, indent=2))
            log.info("saved %d products", len(data))
        else:
            log.error("not saved: %s", exc)

    def __iter__(self) -> Iterator[Product]:
        return iter(sorted(self._products.values()))

    def __getitem__(self, sku: str) -> Product:
        return self._products[sku]

    def __contains__(self, sku: object) -> bool:
        return sku in self._products

    def add(self, product: Product) -> None:
        if product.sku in self:
            raise KeyError(f"duplicate SKU {product.sku}")
        self._products[product.sku] = product
        log.info("added %s", product.name)

    def find(self, text: str = "", category: Optional[Category] = None) -> list[Product]:
        return [p for p in self if text.lower() in p.name.lower() and (category is None or p.category is category)]

    @contextmanager
    def reserve(self, sku: str, n: int):
        p = self[sku]
        if p.quantity < n:
            raise ValueError(f"only {p.quantity} of {p.name} left")
        p.quantity -= n
        try:
            yield p
        except Exception:
            p.quantity += n
            log.warning("reservation of %s cancelled", p.name)
            raise


with Inventory("inv_t19.json") as inv:
    inv.add(Product("B2", "Hammer", 12.5, 10, tags=["steel"]))
    inv.add(Product("A1", "Teddy Bear", 19.99, 3, Category.TOYS))
    inv.add(Product("C3", "Apple", 0.4, 0, Category.FOOD, ["fresh", "red"]))
with Inventory("inv_t19.json") as inv:
    for p in inv:
        print(f"{p.sku} {p.name:<12}{p.price:>8.2f} x{p.quantity:<4}{p.category.name:<8}{p.status.name}")
    print([p.name for p in inv.find("e")], inv.find(category=Category.TOYS))
    with inv.reserve("B2", 4) as p:
        print("reserved", p.quantity, p.status)
    try:
        with inv.reserve("B2", 2):
            raise RuntimeError("card declined")
    except RuntimeError as e:
        print("failed:", e, inv["B2"].quantity)
    for f in (lambda: inv.add(Product("A1", "x", 1)), lambda: inv["Z9"], lambda: Product("Q", "bad", -1), lambda: Category("cars"), lambda: inv.reserve("A1", 9).__enter__()):
        try:
            f()
        except (KeyError, ValueError) as e:
            print(type(e).__name__, e)
    print(sum(p.price * p.quantity for p in inv), max(inv, key=lambda p: p.price).name, Status.LOW, repr(Category.FOOD), list(Status))
print("".join(line[6:] for line in open("inv_t19.log")))
for name in ("inv_t19.json", "inv_t19.log"):
    Path(name).unlink()
