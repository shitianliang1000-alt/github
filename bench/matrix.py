size = 250

a = [[(i * j) % 17 - 8 for j in range(1, size + 1)] for i in range(1, size + 1)]
b = [[(i + 2 * j) % 19 - 9 for j in range(1, size + 1)] for i in range(1, size + 1)]

c = []
for i in range(size):
    row = []
    for j in range(size):
        total = 0
        for k in range(size):
            total += a[i][k] * b[k][j]
        row.append(total)
    c.append(row)
print(c[0][0], c[-1][-1], sum(n * n for row in c for n in row))
