import sys
if hasattr(sys, "set_int_max_str_digits"):
    sys.set_int_max_str_digits(0)

def factorial_of(n):
    result = 1
    for i in range(2, n + 1):
        result = result * i
    return result

def digit_sum(n):
    total = 0
    for c in str(n):
        total += int(c)
    return total

print(digit_sum(factorial_of(3000)))
print(digit_sum(2 ** 20000))
