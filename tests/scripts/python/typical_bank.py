from abc import ABC, abstractmethod
from datetime import datetime
import itertools


class InsufficientFundsError(Exception):
    """Raised when an account has not enough money."""

    def __init__(self, balance, amount):
        self.balance = balance
        self.amount = amount
        super().__init__(f"Insufficient funds: balance {balance:.2f}, requested {amount:.2f}")


class Account(ABC):
    bank_name = "Python Bank"
    _ids = itertools.count(1001)

    def __init__(self, owner, balance=0.0):
        self.owner = owner
        self.__balance = float(balance)
        self.id = next(Account._ids)
        self._history = []

    @property
    def balance(self):
        return self.__balance

    @balance.setter
    def balance(self, value):
        raise AttributeError("balance is read-only, use deposit() or withdraw()")

    def _apply(self, kind, amount):
        self.__balance += amount
        self._history.append((kind, amount))

    def deposit(self, amount):
        if amount <= 0:
            raise ValueError("Deposit must be positive")
        self._apply("deposit", amount)
        return self

    def withdraw(self, amount):
        if amount > self.available():
            raise InsufficientFundsError(self.balance, amount)
        self._apply("withdraw", -amount)
        return self

    @abstractmethod
    def available(self):
        ...

    @classmethod
    def from_string(cls, text):
        owner, balance = text.split(",")
        return cls(owner.strip(), float(balance))

    @staticmethod
    def is_valid_amount(amount):
        return isinstance(amount, (int, float)) and amount > 0

    def __str__(self):
        return f"{type(self).__name__} #{self.id} of {self.owner}: {self.balance:,.2f}"

    def __repr__(self):
        return f"{self.__class__.__name__}(owner={self.owner!r}, balance={self.balance!r})"

    def __lt__(self, other):
        return self.balance < other.balance

    def __eq__(self, other):
        return isinstance(other, Account) and self.id == other.id

    def __len__(self):
        return len(self._history)

    def __iter__(self):
        yield from self._history


class SavingsAccount(Account):
    def __init__(self, owner, balance=0.0, rate=0.02):
        super().__init__(owner, balance)
        self.rate = rate

    def available(self):
        return self.balance

    def add_interest(self):
        self.deposit(round(self.balance * self.rate, 2))


class CheckingAccount(Account):
    def __init__(self, owner, balance=0.0, overdraft=100):
        super().__init__(owner, balance)
        self.overdraft = overdraft

    def available(self):
        return self.balance + self.overdraft


a = SavingsAccount("Alice", 1000)
b = CheckingAccount.from_string("Bob, 50.5")
a.deposit(250).withdraw(75.25)
a.add_interest()
print(a, b, sep="\n")
print(repr(a), len(a), list(a))
for action in (lambda: b.withdraw(200), lambda: b.deposit(-5), lambda: setattr(a, "balance", 5), lambda: Account("x"), lambda: a.__balance, lambda: a.closed,
               lambda: b.withdraw("5"), lambda: SavingsAccount()):
    try:
        action()
    except InsufficientFundsError as e:
        print("Declined:", e, "| missing", e.amount - e.balance)
    except (ValueError, AttributeError, TypeError) as e:
        print(type(e).__name__, "-", e)
print(max([a, b]).owner, a == b, a != b, sorted([a, b])[0].owner, a in [b, a])
print(Account.bank_name, a.bank_name, SavingsAccount.__mro__[1].__name__, issubclass(SavingsAccount, Account), isinstance(b, SavingsAccount))
print(vars(b), hasattr(a, "rate"), getattr(b, "rate", "no rate"), Account.is_valid_amount(5), a._Account__balance)
print(InsufficientFundsError.__doc__, SavingsAccount.available.__name__, [m for m in dir(a) if not m.startswith("_")])
