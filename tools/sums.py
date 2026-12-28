import math
import random
import sys
from fractions import Fraction

random.seed(int(sys.argv[1]) if len(sys.argv) > 1 else 7)
COUNT = int(sys.argv[2]) if len(sys.argv) > 2 else 1

PRECEDENCE = {"+": 1, "-": 1, "*": 2, "/": 2, "^": 4, "u": 5}


class Node:
    def __init__(self, text, value, precedence, magnitude):
        self.text = text
        self.value = value
        self.precedence = precedence
        self.magnitude = magnitude


def number():
    kind = random.random()
    if kind < 0.45:
        text = str(random.randint(0, 999))
    elif kind < 0.7:
        text = f"{random.randint(0, 99)}.{random.randint(1, 999)}"
    elif kind < 0.85:
        text = f"{random.randint(1, 99)}e{random.randint(-80, 80)}"
    else:
        text = f"{random.randint(1, 9)}.{random.randint(1, 99)}e{random.randint(-150, 150)}"
    return Node(text, Fraction(text) if "e" not in text else float(text), 9, abs(float(text)))


def wrap(node, precedence, strict=False):
    if node.precedence < precedence or (strict and node.precedence == precedence):
        return f"({node.text})"
    return node.text


def fl(value):
    return float(value)


def build(depth, exact):
    if depth == 0:
        return number() if not exact else exact_number()
    choice = random.random()
    if exact:
        op = random.choice("+-*/")
        left, right = build(depth - 1, True), build(random.randint(0, depth - 1), True)
        if op == "/" and right.value == 0:
            op = "*"
        return combine(op, left, right)
    if choice < 0.5:
        op = random.choice("+-*/")
        left, right = build(depth - 1, False), build(random.randint(0, depth - 1), False)
        return combine(op, left, right)
    if choice < 0.62:
        base = build(depth - 1, False)
        count = random.choice([2, 3, 4, 5, -1, -2, 0.5, 10, 50, 200])
        if base.value == 0 and count < 0:
            return base
        if fl(base.value) < 0 and not float(count).is_integer():
            return base
        try:
            value = fl(base.value) ** count
        except (OverflowError, ZeroDivisionError):
            return base
        text = f"{wrap(base, 4, True)}^{count if count >= 0 else f'({count})'}"
        return Node(text, value, 4, max(abs(value), 1e-300))
    if choice < 0.68:
        base = build(depth - 1, False)
        count = random.choice([0, 1, 2, 3, 5, 10, 20, 50, 100, 170])
        return Node(f"{count}!", float(math.factorial(count)), 4, float(math.factorial(count)))
    if choice < 0.72:
        count = random.choice([3, 4, 5, 6, 10, 20, 25, 50, 100, 150])
        text = f"({count})!"
        return Node(text, float(math.factorial(count)), 4, float(math.factorial(count)))
    name = random.choice(
        ["sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "log2", "exp", "sqrt", "cbrt", "abs", "round", "floor", "ceil"]
    )
    inner = build(depth - 1, False)
    x = fl(inner.value)
    try:
        value = {
            "sin": math.sin, "cos": math.cos, "tan": math.tan, "asin": math.asin, "acos": math.acos,
            "atan": math.atan, "ln": math.log, "log": math.log10, "log2": math.log2, "exp": math.exp,
            "sqrt": math.sqrt, "cbrt": math.cbrt, "abs": abs, "round": lambda v: math.floor(abs(v) + 0.5) * (1 if v >= 0 else -1),
            "floor": math.floor, "ceil": math.ceil,
        }[name](x)
    except (ValueError, OverflowError):
        return inner
    if name in ("round",) and abs((abs(x) % 1) - 0.5) < 1e-6:
        return inner
    if name in ("sin", "cos", "tan") and abs(x) > 1e3:
        return inner
    if name == "tan" and abs(math.cos(x)) < 1e-3:
        return inner
    if name in ("round", "floor", "ceil") and abs(x - round(x)) < 1e-6 * max(1, abs(x)):
        return inner
    value = float(value)
    mag = max(inner.magnitude if name in ("sin", "cos", "tan") else 0, abs(value), 1e-300)
    if name in ("sin", "cos", "tan"):
        mag = max(abs(value), 1)
    if name in ("ln", "log", "log2", "asin", "acos", "sqrt"):
        mag = max(abs(value), 1e-6)
    forms = [f"{name}({inner.text})"]
    node = Node(forms[0], value, 9, mag)
    tail = random.random()
    if tail < 0.3 and abs(value) < 1e60 and value == value:
        count = random.choice([2, 3]) if name in ("sin", "cos", "tan") else random.choice([2, 3, 5])
        node = Node(f"{name}({inner.text})^{count}", value**count, 4, max(abs(value) ** count, 1e-12 if name in ("sin", "cos", "tan") else 1e-300))
    elif tail < 0.38 and value >= 0 and float(value).is_integer() and value <= 100:
        node = Node(f"{name}({inner.text})!", float(math.factorial(int(value))), 4, float(math.factorial(int(value))))
    return node


def exact_number():
    if random.random() < 0.5:
        text = str(random.randint(0, 9999))
    else:
        text = f"{random.randint(0, 999)}.{random.randint(1, 99):02d}"
    return Node(text, Fraction(text), 9, abs(float(Fraction(text))))


def combine(op, left, right):
    p = PRECEDENCE[op]
    a = wrap(left, p)
    strict = op in "-/"
    b = wrap(right, p, strict)
    if op == "+":
        value = left.value + right.value
    elif op == "-":
        value = left.value - right.value
    elif op == "*":
        value = left.value * right.value
    else:
        value = left.value / right.value if right.value != 0 else None
        if value is None:
            return left
    space = random.choice(["", " "])
    magnitude = max(left.magnitude, right.magnitude, abs(float(value)))
    if op == "*":
        magnitude = abs(float(value)) if value != 0 else 1e-300
    if op == "/":
        magnitude = abs(float(value)) if value != 0 else 1e-300
    return Node(f"{a}{space}{op}{space}{b}", value, p, magnitude)


def chain(exact):
    parts = [exact_number() if exact else number() for _ in range(3)]
    ops = [random.choice("-/") for _ in range(2)]
    for place in (1, 2):
        if ops[place - 1] == "/" and parts[place].value == 0:
            ops[place - 1] = "-"
    text = parts[0].text + ops[0] + parts[1].text + ops[1] + parts[2].text
    values = [Fraction(part.text) for part in parts]
    middle = values[1] - values[2] if False else None
    first = values[0]
    if ops[1] == "/":
        second = values[1] / values[2]
        value = first - second if ops[0] == "-" else first / values[1] / values[2]
        if ops[0] == "/":
            value = first / values[1] / values[2]
    else:
        base = first - values[1] if ops[0] == "-" else first / values[1]
        value = base - values[2]
    magnitude = max(part.magnitude for part in parts)
    magnitude = max(magnitude if ops == ["-", "-"] else 0, abs(float(value)), 1e-300)
    if ops[0] == "-" and ops[1] == "/":
        magnitude = max(parts[0].magnitude, abs(float(value)))
    return Node(text, value, 1, magnitude)


rows = []


def attempt(kind, make):
    try:
        rows.append((kind, make()))
    except (OverflowError, ZeroDivisionError, ValueError):
        pass


for _ in range(COUNT * 1000):
    attempt("exact", lambda: build(random.randint(1, 4), True))
for _ in range(COUNT * 300):
    attempt("exact", lambda: chain(True))
for _ in range(COUNT * 1400):
    attempt("mixed", lambda: build(random.randint(1, 4), False))
for _ in range(COUNT * 300):
    attempt("mixed", lambda: chain(False))

seen = set()
for kind, node in rows:
    try:
        value = float(node.value)
    except OverflowError:
        continue
    if not math.isfinite(value) or abs(value) > 1e290 or len(node.text) > 150 or node.text in seen:
        continue
    seen.add(node.text)
    exact = f"{node.value.numerator}/{node.value.denominator}" if isinstance(node.value, Fraction) else repr(value)
    print(f"{kind}\t{node.text}\t{exact}\t{node.magnitude!r}")
