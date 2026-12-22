def account(i):
    return {"id": i, "name": f"account {i}", "balance": 1000, "payments": 0}

accounts = []
for i in range(1, 1001):
    accounts.append(account(i))

def pay(source, target, amount):
    if source["balance"] < amount:
        return False
    source["balance"] -= amount
    target["balance"] += amount
    source["payments"] += 1
    target["payments"] += 1
    return True

def run(times):
    seed = 42
    refused = 0
    for _ in range(times):
        seed = (seed * 1103515245 + 12345) % 2147483648
        a = seed % 1000 + 1
        b = seed % 1009 % 1000 + 1
        if a != b:
            if not pay(accounts[a - 1], accounts[b - 1], seed % 97):
                refused += 1
    return refused

print(run(2000000))
print(sum(a["balance"] for a in accounts), max(a["payments"] for a in accounts))
