#!/usr/bin/env python3
"""
Household Budget Analyzer

Reads a CSV file with expenses and prints a summary by category and by month.
"""

import csv
import os
import sys
from collections import defaultdict
from datetime import datetime
from typing import Dict, List, Tuple

SAMPLE = """date,category,description,amount
2024-01-05,Food,Supermarket,54.30
2024-01-09,Transport,Bus ticket,12.50
2024-01-15,Rent,January rent,850.00
2024-02-02,Food,Restaurant,32.80
2024-02-15,Rent,February rent,850.00
2024-02-20,Entertainment,"Cinema, two tickets",24.00
2024-03-01,Food,Market,41.15
2024-03-11,Transport,Train,45.90
2024-03-15,Rent,March rent,850.00
2024-03-22,Food,,not a number
"""


class Expense:
    """Represents a single expense."""

    def __init__(self, date: datetime, category: str, description: str, amount: float):
        self.date = date
        self.category = category
        self.description = description
        self.amount = amount

    def __repr__(self) -> str:
        return f"Expense({self.date:%Y-%m-%d}, {self.category!r}, {self.amount:.2f})"


def load_expenses(filename: str) -> List[Expense]:
    expenses: List[Expense] = []
    with open(filename, newline="", encoding="utf-8") as csvfile:
        reader = csv.DictReader(csvfile)
        for line_number, row in enumerate(reader, start=2):
            try:
                expenses.append(
                    Expense(
                        date=datetime.strptime(row["date"], "%Y-%m-%d"),
                        category=row["category"].strip(),
                        description=row.get("description", ""),
                        amount=float(row["amount"]),
                    )
                )
            except (ValueError, KeyError) as e:
                print(f"Warning: skipping line {line_number}: {e}", file=sys.stderr)
    return expenses


def summarize(expenses: List[Expense]) -> Tuple[Dict[str, float], Dict[str, float]]:
    by_category: Dict[str, float] = defaultdict(float)
    by_month: Dict[str, float] = defaultdict(float)
    for expense in expenses:
        by_category[expense.category] += expense.amount
        by_month[expense.date.strftime("%B %Y")] += expense.amount
    return by_category, by_month


def print_table(title: str, data: Dict[str, float]) -> None:
    total = sum(data.values())
    print(f"\n{title}")
    print("=" * 50)
    for name, amount in sorted(data.items(), key=lambda item: item[1], reverse=True):
        percent = amount / total * 100 if total else 0
        bar = "█" * int(percent / 5)
        print(f"{name:<20} {amount:>10,.2f} {percent:>6.1f}% {bar}")
    print("-" * 50)
    print(f"{'Total':<20} {total:>10,.2f}")


def main() -> int:
    filename = sys.argv[1] if len(sys.argv) > 1 else "expenses.csv"
    if not os.path.exists(filename):
        with open(filename, "w", encoding="utf-8") as f:
            f.write(SAMPLE)
        print(f"Created sample file '{filename}'")
    expenses = load_expenses(filename)
    if not expenses:
        print("No expenses found.")
        return 1
    print(f"Loaded {len(expenses)} expenses.")
    print(expenses[0], expenses[-1])
    by_category, by_month = summarize(expenses)
    print_table("Expenses by category", by_category)
    print_table("Expenses by month", by_month)
    biggest = max(expenses, key=lambda e: e.amount)
    average = sum(e.amount for e in expenses) / len(expenses)
    print(f"\nBiggest expense: {biggest.description} ({biggest.amount:.2f}) on {biggest.date.strftime('%A, %d %B %Y')}")
    print(f"Average expense: {average:.2f}")
    os.remove(filename)
    return 0


if __name__ == "__main__":
    sys.exit(main())
