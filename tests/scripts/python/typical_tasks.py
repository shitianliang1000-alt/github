#!/usr/bin/env python3
"""Simple command line to-do list. Tasks are stored in a JSON file."""
import argparse
import json
import os
import sys
from datetime import date, datetime, timedelta

TASKS_FILE = "tasks_t07.json"
PRIORITIES = {"high": 1, "medium": 2, "low": 3}


def load_tasks():
    if not os.path.exists(TASKS_FILE):
        return []
    with open(TASKS_FILE, "r") as f:
        try:
            return json.load(f)
        except json.JSONDecodeError:
            print("Error: tasks file is corrupted", file=sys.stderr)
            return []


def save_tasks(tasks):
    with open(TASKS_FILE, "w") as f:
        json.dump(tasks, f, indent=4)


def add_task(args):
    tasks = load_tasks()
    task = {
        "id": max([t["id"] for t in tasks], default=0) + 1,
        "title": args.title,
        "priority": args.priority,
        "due": args.due.isoformat() if args.due else None,
        "done": False,
    }
    tasks.append(task)
    save_tasks(tasks)
    print(f"Added task #{task['id']}: {task['title']}")


def list_tasks(args):
    tasks = load_tasks()
    if not args.all:
        tasks = [t for t in tasks if not t["done"]]
    if not tasks:
        print("No tasks.")
        return
    tasks.sort(key=lambda t: (PRIORITIES[t["priority"]], t["due"] or "9999"))
    today = date(2024, 5, 1)
    for t in tasks:
        mark = "✓" if t["done"] else " "
        due = ""
        if t["due"]:
            days = (date.fromisoformat(t["due"]) - today).days
            due = f" (due {t['due']}, {'overdue by ' + str(-days) if days < 0 else 'in ' + str(days)} day{'s' if abs(days) != 1 else ''})"
        print(f"[{mark}] {t['id']:>3} {t['priority'].upper():<6} {t['title']}{due}")


def complete_task(args):
    tasks = load_tasks()
    for t in tasks:
        if t["id"] == args.id:
            t["done"] = True
            save_tasks(tasks)
            print(f"Completed: {t['title']}")
            break
    else:
        print(f"No task with id {args.id}")
        return 1


def delete_task(args):
    tasks = load_tasks()
    remaining = [t for t in tasks if t["id"] != args.id]
    if len(remaining) == len(tasks):
        sys.exit(f"error: no task with id {args.id}")
    save_tasks(remaining)
    print("Deleted.")


def valid_date(s):
    try:
        return datetime.strptime(s, "%Y-%m-%d").date()
    except ValueError:
        raise argparse.ArgumentTypeError(f"not a valid date: {s!r}")


def build_parser():
    parser = argparse.ArgumentParser(prog="todo", description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True, metavar="COMMAND")
    p = sub.add_parser("add", help="add a new task")
    p.add_argument("title")
    p.add_argument("-p", "--priority", choices=PRIORITIES, default="medium")
    p.add_argument("-d", "--due", type=valid_date, metavar="YYYY-MM-DD")
    p.set_defaults(func=add_task)
    p = sub.add_parser("list", help="list tasks")
    p.add_argument("-a", "--all", action="store_true")
    p.set_defaults(func=list_tasks)
    for name, func in (("done", complete_task), ("delete", delete_task)):
        p = sub.add_parser(name, help=f"{name} a task")
        p.add_argument("id", type=int)
        p.set_defaults(func=func)
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    return args.func(args) or 0


if __name__ == "__main__":
    for line in (["add", "Buy milk", "-p", "high"], ["add", "Pay bills", "--due", "2024-04-30"], ["add", "Call mom", "-d", "2024-05-03", "-p", "low"],
                 ["list"], ["done", "1"], ["done", "9"], ["list", "--all"], ["delete", "2"], ["list"], ["delete", "77"], ["add", "x", "-d", "tomorrow"],
                 ["add", "x", "-p", "urgent"], [], ["-h"], ["add", "-h"]):
        print("$ todo", *line)
        try:
            print("->", main(line))
        except SystemExit as e:
            print("exit", e.code)
    os.remove(TASKS_FILE)
    print(date(2024, 5, 1) + timedelta(weeks=1))
