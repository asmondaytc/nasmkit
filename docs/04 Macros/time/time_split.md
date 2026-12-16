---
tags: [macro, layer/time]
layer: "[[time.inc]]"
---
# time_split

Break a Unix time into year, month, day, hour, minute, second, weekday and day of the year (UTC), in a `Tm` struct.

## Syntax
```nasm
time_split SECONDS, TM
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `SECONDS` | seconds since 1970-01-01 00:00:00 UTC; negative for earlier times | register, immediate, `qword [mem]` |
| `TM` | address of a `Tm` (`resb Tm_size`) | label, register |

## Result
The `Tm` fields (all qwords):

| Field | Range |
|---|---|
| `Tm.year` | the year: 1969 for -1, negative before year 0 |
| `Tm.month` | 1 … 12 |
| `Tm.day` | 1 … 31 |
| `Tm.hour` | 0 … 23 |
| `Tm.minute` | 0 … 59 |
| `Tm.second` | 0 … 59 |
| `Tm.weekday` | 0 = Sunday … 6 = Saturday |
| `Tm.yearday` | 0 = January 1 … 365 |

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[time_format]]: 29 February 2000 was a Tuesday, day 60 of the year (index 59):
```nasm
    time_split 951782400, tm
    print "%d-%d-%d weekday %d yearday %d\n", qword [tm + Tm.year], qword [tm + Tm.month], qword [tm + Tm.day], qword [tm + Tm.weekday], qword [tm + Tm.yearday]
```
```text
2000-2-29 weekday 2 yearday 59
```

## Notes
- UTC only. Times before 1970 work: `-1` is 1969-12-31 23:59:59. The calendar is the proleptic Gregorian one (as in Python's `datetime`), also for dates before 1582.
- Leap years follow the Gregorian rules (every 4 years, not every 100, but every 400): 2000 is a leap year, 2100 is not.
- Months and days count from 1, the weekday and day of the year from 0, as in C's `struct tm` (whose `tm_year` would be `year - 1900` and `tm_mon` `month - 1`).

## Under the hood
Days and seconds of the day by dividing by 86 400; the civil date from the day count with Howard Hinnant's `civil_from_days` algorithm (eras of 400 years, years starting in March), which needs only integer division.

## See also
- [[time_format]], [[time_now]], [[time.inc]]
