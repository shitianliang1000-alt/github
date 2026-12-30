"""Split expenses in a group and settle debts with as few payments as possible."""
from collections import defaultdict
from fractions import Fraction
from itertools import groupby, zip_longest, accumulate, combinations, product, chain, islice
from operator import itemgetter, attrgetter
import json

expenses = [
    {"payer": "Ann", "amount": 90.0, "for": ["Ann", "Bob", "Cid"], "what": "Dinner"},
    {"payer": "Bob", "amount": 30.0, "for": ["Ann", "Bob"], "what": "Taxi"},
    {"payer": "Cid", "amount": 12.5, "for": ["Dora", "Cid"], "what": "Tickets"},
    {"payer": "Ann", "amount": 100, "for": ["Ann", "Bob", "Cid", "Dora"], "what": "Hotel"},
]
balance = defaultdict(Fraction)
for e in expenses:
    share = Fraction(str(e["amount"])) / len(e["for"])
    balance[e["payer"]] += Fraction(str(e["amount"]))
    for person in e["for"]:
        balance[person] -= share
for person, amount in sorted(balance.items()):
    print(f"{person:<6}{float(amount):>+9.2f}")
assert sum(balance.values()) == 0


def settle(balance):
    creditors = sorted([[a, p] for p, a in balance.items() if a > 0], reverse=True)
    debtors = sorted([[-a, p] for p, a in balance.items() if a < 0], reverse=True)
    while creditors and debtors:
        paid = min(creditors[0][0], debtors[0][0])
        yield debtors[0][1], creditors[0][1], paid
        for side in (creditors, debtors):
            side[0][0] -= paid
            if side[0][0] == 0:
                side.pop(0)


for a, b, amount in settle(balance):
    print(f"{a} pays {b} {float(amount):.2f} ({amount})")
rows = sorted(expenses, key=itemgetter("payer"))
for payer, group in groupby(rows, key=itemgetter("payer")):
    items = list(group)
    print(payer, [i["what"] for i in items], sum(i["amount"] for i in items))
print(list(accumulate(e["amount"] for e in expenses)), list(combinations("ABC", 2)), list(zip_longest([1, 2, 3], "ab", fillvalue="-")))
print(len(list(product(range(3), repeat=3))), list(chain.from_iterable([[1], [2, 3]])), list(islice(iter(lambda: 7, None), 3)))
table = [("Name", "Qty", "Price"), ("Apple", 3, 1.25), ("Watermelon", 10, 12.5), ("Kiwi", 100, 0.3)]
widths = [max(len(str(row[i])) for row in table) for i in range(len(table[0]))]
for n, row in enumerate(table):
    print(" | ".join(f"{str(v):<{w}}" if i == 0 else f"{v!s:>{w}}" for i, (v, w) in enumerate(zip(row, widths))))
    if n == 0:
        print("-+-".join("-" * w for w in widths))
print(json.dumps({"total": sum(e["amount"] for e in expenses), "people": sorted(balance), "x": (1, 2), 5: None}, indent=2))
data = {"a": 1, "b": {"c": [1, 2, {"d": 3}]}}
def walk(d, depth=0):
    for k, v in (d.items() if isinstance(d, dict) else enumerate(d)):
        if isinstance(v, (dict, list)):
            print("  " * depth + f"{k}:")
            walk(v, depth + 1)
        else:
            print("  " * depth + f"{k} = {v}")
walk(data)
x = [1, 2, 3]
y = x
y.append(4)
z = x[:]
z.append(5)
print(x, z, x is y, x == z, [*x, *z][-1], {**data, "a": 2}["a"], (lambda *a, **k: (a, k))(1, b=2))
first, *middle, last = range(6)
print(first, middle, last, x[-2:], x[::2], [i for i in x if i % 2], {i % 2 for i in x}, sum([[1], [2]], []))
del x[0], data["b"]
print(x, data, "a" in data, data.get("z", 0), data.setdefault("q", []), data.pop("a"), data)
