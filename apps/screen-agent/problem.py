"""The local verifier knows the operands. Only the Calculator pixels go to Live."""

import operator
import re
from dataclasses import dataclass

OPS = {"+": operator.add, "-": operator.sub, "*": operator.mul}
SMALL = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split()
TENS = "zero ten twenty thirty forty fifty sixty seventy eighty ninety".split()


def words(n):
    if n < 20:
        return SMALL[n]
    if n < 100:
        tens, ones = divmod(n, 10)
        return TENS[tens] + (" " + SMALL[ones] if ones else "")
    hundreds, rest = divmod(n, 100)
    return SMALL[hundreds] + " hundred" + (" " + words(rest) if rest else "")


@dataclass(frozen=True)
class Problem:
    expression: str
    answer: int

    @classmethod
    def parse(cls, expression):
        match = re.fullmatch(r"(0|[1-9][0-9]?)([+*-])(0|[1-9][0-9]?)", expression)
        if not match:
            raise ValueError("Use two integers from 0 to 99 and one of +, - or *.")
        left, op, right = match.groups()
        answer = OPS[op](int(left), int(right))
        if not 0 <= answer <= 999:
            raise ValueError("Choose a result from 0 to 999.")
        return cls(expression, answer)

    def correct(self, text):
        # Accept a final number in digits or words. Avoid matching a suffix
        # of another number, a negative, a decimal, or an uncertain guess.
        text = text.lower().replace("’", "'").replace("‑", "-")
        if re.search(
            r"\b(not|isn't|negative|unsure|maybe|possibly|perhaps|can't|cannot)\b", text
        ):
            return False
        text = re.sub(r"(?<=[a-z])-(?=[a-z])", " ", text)
        text = re.sub(r"\bhundred and ", "hundred ", text)
        text = " ".join(text.split()).rstrip("!.")
        match = re.search(rf"(?<![.\w])(?:{self.answer}|{words(self.answer)})$", text)
        if not match:
            return False
        prefix = text[: match.start()].rstrip()
        if prefix.endswith(("-", "−")):
            return False
        preceding = prefix.split()[-1:]
        return not preceding or preceding[0] not in SMALL + TENS + [
            "minus",
            "hundred",
            "thousand",
            "point",
            "million",
        ]
