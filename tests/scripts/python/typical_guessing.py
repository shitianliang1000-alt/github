import random
import sys


def get_int(prompt, low, high):
    while True:
        try:
            value = int(input(prompt))
        except ValueError:
            print("Please enter a valid number.")
            continue
        if low <= value <= high:
            return value
        print(f"Please enter a number between {low} and {high}.")


def play(rng):
    secret = rng.randint(1, 100)
    attempts = 0
    print("I'm thinking of a number between 1 and 100.")
    while True:
        guess = get_int("Your guess: ", 1, 100)
        attempts += 1
        if guess < secret:
            print("Too low!")
        elif guess > secret:
            print("Too high!")
        else:
            print(f"Correct! You needed {attempts} attempt{'s' if attempts != 1 else ''}.")
            return attempts


def main():
    print("=== Number Guessing Game ===")
    name = input("What is your name? ").strip() or "Player"
    print(f"Hello, {name.title()}!")
    scores = []
    rng = random.Random(7)
    try:
        while True:
            scores.append(play(rng))
            again = input("Play again? (y/n) ").lower()
            if again not in ("y", "yes"):
                break
    except EOFError:
        print("\nNo more input.")
        sys.exit(1)
    print(f"Thanks for playing! Best score: {min(scores)}, average: {sum(scores) / len(scores):.1f}")


if __name__ == "__main__":
    main()
