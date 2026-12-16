#!/usr/bin/env python3
"""Split one XCTest bundle into balanced class shards (profil full).

Usage: test-shards.py BUNDLE SHARDS PINNED_REGEX LOG_DIR < class_list

Reads the bundle's classes on stdin (one `Module.Class` per line), weights
each by its duration in the most recent profile logs (unknown → 1 s), and
prints one comma-separated `-XCTest` filter per shard. Classes matching
PINNED_REGEX (window / focus group) all stay in the same shard: each shard
is a separate process that runs its classes serially.
"""
import pathlib
import re
import sys

bundle, shards, pinned_re, log_dir = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
classes = sorted({line.strip() for line in sys.stdin if line.strip()})

weights = {}
suite = re.compile(r"Test Suite '([^']+)' (?:passed|failed) at .*?\n\t Executed .*? in ([0-9.]+) \(")
logs = sorted(pathlib.Path(log_dir).glob(f"test-profile-048-full-{bundle}*.partial.log"),
              key=lambda p: p.stat().st_mtime, reverse=True)
for log in logs[:20]:
    for name, secs in suite.findall(log.read_text(errors="replace")):
        weights.setdefault(f"{bundle}.{name}", float(secs))

pinned = re.compile(pinned_re)
groups = []
pinned_group = [c for c in classes if pinned.fullmatch(c.split(".")[-1])]
if pinned_group:
    groups.append(pinned_group)
groups += [[c] for c in classes if c not in pinned_group]

def cost(group):
    return sum(weights.get(c, 1.0) for c in group)

bins = [[0.0, []] for _ in range(max(1, shards))]
for group in sorted(groups, key=cost, reverse=True):
    target = min(bins, key=lambda b: b[0])
    target[0] += cost(group)
    target[1] += group

for total, members in bins:
    if members:
        print(f"{total:.0f} " + ",".join(sorted(members)))
