"""Hours in the parking tags of OpenStreetMap ("private @ (Mo-Fr 07:00-10:00)"),
as sets of the quarter hours of a week, for tool/build_street_parking.py."""
import re

DAYS = ('Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su')
QUARTERS = 96
WEEK = frozenset(range(7 * QUARTERS))
DAY = r'(?:Mo|Tu|We|Th|Fr|Sa|Su)'
SELECT = re.compile(rf'({DAY}(?:-{DAY})?(?:,{DAY}(?:-{DAY})?)*)?:?((?:\d\d?:\d\d-\d\d?:\d\d)(?:,\d\d?:\d\d-\d\d?:\d\d)*)?')


def _days(text):
    out = []
    for part in text.split(','):
        first, _, last = part.partition('-')
        a, b = DAYS.index(first), DAYS.index(last or first)
        out += [(a + i) % 7 for i in range((b - a) % 7 + 1)]
    return out


def _quarter(clock, up=False):
    h, m = clock.split(':')
    minutes = int(h) * 60 + int(m)
    return -(-minutes // 15) if up else minutes // 15


def hours(text):
    """The quarter hours of [text], None if it says more than days and times."""
    out = set()
    text = text.replace('–', '-').replace('So', 'Su')
    text = re.sub(r'\s*([-,:])\s*', r'\1', text.strip().strip('()'))
    # A comma before a day begins a new rule as a semicolon does.
    text = re.sub(rf'(\d),({DAY})', r'\1;\2', text)
    for rule in text.split(';'):
        rule = rule.strip()
        if not rule or re.fullmatch(r'PH(?: off)?|SH off', rule):
            continue  # holidays: the sign says it
        m = SELECT.fullmatch(rule.replace(' ', '').replace(',PH', '').replace('PH,', ''))
        if not m or not (m.group(1) or m.group(2)):
            return None
        for day in _days(m.group(1)) if m.group(1) else range(7):
            for span in (m.group(2) or '0:00-24:00').split(','):
                a, b = span.split('-')
                a, b = _quarter(a), _quarter(b, up=True)
                if a > QUARTERS or b > 2 * QUARTERS:
                    return None  # 26:00 is two in the night, 90:00 a slip
                b += QUARTERS if b <= a else 0
                out |= {(day * QUARTERS + q) % len(WEEK) for q in range(a, b)}
    return frozenset(out)


def clauses(text):
    """[(value, quarter hours or None if not understood)] of a conditional tag."""
    out = []
    # A semicolon in brackets belongs to the hours, one before "value @" does not.
    for part in re.split(r';\s*(?=[a-z_]+\s*@)', text or ''):
        value, at, when = part.partition('@')
        if at:
            out.append((value.strip(), hours(when)))
    return out


def spans(quarters):
    """[(days as bits from Monday, from, to)] in quarters of an hour."""
    by_span = {}
    for day in range(7):
        q = 0
        while q < QUARTERS:
            if day * QUARTERS + q not in quarters:
                q += 1
                continue
            start = q
            while q < QUARTERS and day * QUARTERS + q in quarters:
                q += 1
            by_span[start, q] = by_span.get((start, q), 0) | 1 << day
    return sorted((bits, a, b) for (a, b), bits in by_span.items())
