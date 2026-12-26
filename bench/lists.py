def primes(limit):
    sieve = [True] * (limit + 1)
    sieve[1] = False
    i = 2
    while i * i <= limit:
        if sieve[i]:
            j = i * i
            while j <= limit:
                sieve[j] = False
                j += i
        i += 1
    count = 0
    for i in range(1, limit + 1):
        if sieve[i]:
            count += 1
    return count

def table(n, seed):
    rows = []
    for i in range(1, n + 1):
        row = []
        for j in range(1, n + 1):
            row.append((i * seed + j) % 100)
        rows.append(row)
    return rows

def product(a, b):
    n = len(a)
    out = []
    for i in range(n):
        row = []
        for j in range(n):
            total = 0
            for k in range(n):
                total += a[i][k] * b[k][j]
            row.append(total)
        out.append(row)
    return out

print(primes(5000000))
c = product(table(120, 3), table(120, 7))
print(c[0][0], c[119][119], sum(sum(row) for row in c))
