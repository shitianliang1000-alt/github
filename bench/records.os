# Maps as records: 1,000 accounts and 2 million payments between them.
fn account(i) {
  return {id: i, name: "account {i}", balance: 1000, payments: 0}
}

accounts = []
for i in 1..1000 {
  push(accounts, account(i))
}

fn pay(source, target, amount) {
  if source.balance < amount {
    return false
  }
  source.balance -= amount
  target.balance += amount
  source.payments += 1
  target.payments += 1
  return true
}

fn run(times) {
  seed = 42
  refused = 0
  repeat times {
    seed = (seed * 1103515245 + 12345) mod 2147483648
    a = seed mod 1000 + 1
    b = seed mod 1009 mod 1000 + 1
    if a != b {
      if not pay(accounts[a], accounts[b], seed mod 97) {
        refused += 1
      }
    }
  }
  return refused
}

print(run(2000000))
print(sum(accounts, a => a.balance), max(accounts.map(a => a.payments)))
