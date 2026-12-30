import string


def caesar(text, shift):
    result = ""
    for char in text:
        if char.isalpha() and char.isascii():
            base = ord("A") if char.isupper() else ord("a")
            result += chr((ord(char) - base + shift) % 26 + base)
        else:
            result += char
    return result


def to_roman(n):
    values = [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
    out = []
    for value, symbol in values:
        count, n = divmod(n, value)
        out.append(symbol * count)
    return "".join(out)


def sieve(limit):
    is_prime = [True] * (limit + 1)
    is_prime[0:2] = [False, False]
    for i in range(2, int(limit ** 0.5) + 1):
        if is_prime[i]:
            is_prime[i * i::i] = [False] * len(range(i * i, limit + 1, i))
    return [i for i, p in enumerate(is_prime) if p]


def binary_search(items, target):
    low, high = 0, len(items) - 1
    while low <= high:
        mid = (low + high) // 2
        if items[mid] == target:
            return mid
        elif items[mid] < target:
            low = mid + 1
        else:
            high = mid - 1
    return -1


def merge_sort(xs):
    if len(xs) <= 1:
        return xs
    mid = len(xs) // 2
    left, right = merge_sort(xs[:mid]), merge_sort(xs[mid:])
    merged = []
    i = j = 0
    while i < len(left) and j < len(right):
        if left[i] <= right[j]:
            merged.append(left[i]); i += 1
        else:
            merged.append(right[j]); j += 1
    return merged + left[i:] + right[j:]


def quicksort(a, lo=0, hi=None):
    if hi is None:
        hi = len(a) - 1
    if lo < hi:
        p, i = a[hi], lo
        for j in range(lo, hi):
            if a[j] < p:
                a[i], a[j] = a[j], a[i]
                i += 1
        a[i], a[hi] = a[hi], a[i]
        quicksort(a, lo, i - 1)
        quicksort(a, i + 1, hi)
    return a


def gcd(a, b):
    while b:
        a, b = b, a % b
    return a


def collatz(n):
    yield n
    while n != 1:
        n = n // 2 if n % 2 == 0 else 3 * n + 1
        yield n


def is_palindrome(s):
    s = "".join(c.lower() for c in s if c.isalnum())
    return s == s[::-1]


def permutations(s):
    if len(s) <= 1:
        return [s]
    return sorted({c + p for i, c in enumerate(s) for p in permutations(s[:i] + s[i + 1:])})


secret = caesar("Hello, World! Größe", 3)
print(secret, caesar(secret, -3), [caesar("abc", k) for k in (1, 25, 26)])
print([to_roman(n) for n in (1994, 2024, 4, 9, 14, 3999)])
primes = sieve(100)
print(len(primes), primes[-5:], binary_search(primes, 53), binary_search(primes, 54))
data = [38, 27, 43, 3, 9, 82, 10, -5, 27]
print(merge_sort(data), quicksort(data[:]), data)
print(gcd(48, 36), list(collatz(6)), is_palindrome("A man, a plan, a canal: Panama"), permutations("aab"))
print(f"{255:b} {255:o} {255:X} {255:#x} {bin(10)} {int('ff', 16)} {0b1010} {1_000_000:,} {5 & 3} {5 | 3} {5 ^ 3} {~5} {1 << 10}")
print("racecar"[::-1], "a,b,,c".split(","), "  x ".strip() + "|", "abc".zfill(5), "Hello".center(11, "*"), "x=1;y=2".partition(";"), "aXbX".rsplit("X", 1))
print("The {0} {1} {0}".format("a", "b"), "{:>8}|{:<8}|{:^8}".format("r", "l", "c"), "{name} is {age:.1f}".format(name="Al", age=5))
fizz = ["FizzBuzz" if i % 15 == 0 else "Fizz" if i % 3 == 0 else "Buzz" if i % 5 == 0 else str(i) for i in range(1, 16)]
print(" ".join(fizz))
for i in range(1, 5):
    print(" " * (4 - i) + "*" * (2 * i - 1))
print({c: "hello world".count(c) for c in sorted(set("hello world")) if c != " "})
print(sum(int(d) for d in str(2 ** 100)), 2 ** 100, len(str(3 ** 1000)), pow(3, 200, 13))
vowels = sum(1 for c in "Programming in Python" if c in "aeiouAEIOU")
print(vowels, "".join(sorted("python", reverse=True)), string.ascii_uppercase[:5], ord("€"), chr(9731), "ß".upper(), "İ".lower().encode())
a, b = 0, 1
while a < 100:
    print(a, end=" ")
    a, b = b, a + b
print()
