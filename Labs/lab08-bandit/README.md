# Lab 8 — OverTheWire Bandit (Levels 0–12)

Walkthrough of the [OverTheWire Bandit](https://overthewire.org/wargames/bandit/) wargame, levels 0 to 12.
Each level lists the command that reveals the password for the next level and one sentence of reasoning.

> **Note:** No passwords are included in this document — only the commands and the logic behind them.

Connection to any level (replace `N` with the level number):

```bash
ssh banditN@bandit.labs.overthewire.org -p 2220
```

---

## Level 0 → 1

```bash
cat readme
```

**Reasoning:** The level description says the password is stored in a file called `readme` in the home directory, so `cat` simply prints its contents.

## Level 1 → 2

```bash
cat ./-
```

**Reasoning:** A file named `-` is interpreted by `cat` as "read from stdin", so prefixing it with `./` forces the shell to treat it as a regular file path.

## Level 2 → 3

```bash
cat ./--spaces\ in\ this\ filename--
```

**Reasoning:** The filename both starts with dashes and contains spaces, so the `./` prefix stops it from being parsed as an option and the backslashes escape the spaces into a single argument.

## Level 3 → 4

```bash
ls -la inhere && cat inhere/...Hiding-From-You
```

**Reasoning:** Files beginning with a dot are hidden from a plain `ls`, so `ls -la` reveals the hidden file and `cat` then reads it.

## Level 4 → 5

```bash
file inhere/./-file*
```

**Reasoning:** Only one of the files contains human-readable text, so `file` identifies the one reported as `ASCII text`, which is then read with `cat inhere/./-file07` (or whichever file matched).

## Level 5 → 6

```bash
find inhere -type f -size 1033c ! -executable -exec cat {} \;
```

**Reasoning:** The target file is described as human-readable, exactly 1033 bytes and not executable, so `find` filters by exactly these properties and prints the single match.

## Level 6 → 7

```bash
find / -type f -user bandit7 -group bandit6 -size 33c -exec cat {} \; 2>/dev/null
```

**Reasoning:** The file can be anywhere on the server, so `find` searches from `/` by owner, group and size while `2>/dev/null` hides the flood of "Permission denied" errors.

## Level 7 → 8

```bash
grep millionth data.txt
```

**Reasoning:** The password is on the same line as the word `millionth`, so `grep` extracts that one line from the large file.

## Level 8 → 9

```bash
sort data.txt | uniq -u
```

**Reasoning:** `uniq` only detects adjacent duplicates, so the file is sorted first and `uniq -u` then prints the only line that occurs exactly once.

## Level 9 → 10

```bash
strings data.txt | grep '==='
```

**Reasoning:** The file is mostly binary, so `strings` extracts the printable sequences and `grep` keeps those preceded by several `=` characters, as the level hint describes.

## Level 10 → 11

```bash
base64 -d data.txt
```

**Reasoning:** The file contains base64-encoded data, so decoding it with `base64 -d` reveals the plain-text password.

## Level 11 → 12

```bash
cat data.txt | tr 'A-Za-z' 'N-ZA-Mn-za-m'
```

**Reasoning:** All letters were rotated by 13 positions (ROT13), so `tr` maps every letter back by the same 13-position shift.

## Level 12 → 13

```bash
cd "$(mktemp -d)" && xxd -r ~/data.txt data && file data
# then repeat, according to the output of `file`:
#   gzip  -> mv data data.gz  && gunzip data.gz
#   bzip2 -> mv data data.bz2 && bunzip2 data.bz2
#   tar   -> tar -xf data
# until `file` reports "ASCII text", then: cat <final file>
```

**Reasoning:** The file is a hexdump of a repeatedly compressed file, so `xxd -r` restores the binary and `file` tells which decompressor to apply at each layer until plain text remains.

---

## Commands I kept retyping

Across the thirteen levels three commands came up again and again:

1. **`ssh banditN@bandit.labs.overthewire.org -p 2220`** — typed at the start of every single level; only the level number changes, which is exactly what `scripts/bandit.sh` automates.
2. **`find`** — used to locate the right file by its properties (size, owner, group, executable bit) in levels 5 and 6 instead of opening files one by one.
3. **`cat` / decode pipelines** (`base64 -d`, `tr`, `xxd -r`, `gunzip`/`bunzip2`/`tar`) — the last step of most levels is reading or decoding a file, and level 12 alone needed the decompress-and-check loop many times.

The connection command was the most repetitive and the only one that is identical apart from one number, so it became the script:

```bash
./scripts/bandit.sh 5   # same as: ssh bandit5@bandit.labs.overthewire.org -p 2220
```
