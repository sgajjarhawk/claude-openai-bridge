#!/usr/bin/env bash
# Runs every deterministic test. Needs no credentials, network or live model calls.
cd "$(dirname "$0")/.." || exit 1
rc=0
for f in $(find scripts skills tests -name '*.sh' -o -name codex-consult | sort); do bash -n "$f" || { echo "SYNTAX ERROR: $f"; rc=1; }; done
[ $rc -eq 0 ] && echo "shell syntax: ok"
bash tests/repo_integrity.sh || rc=1
for t in tests/installation/test_*.sh tests/consultation/test_*.sh tests/artifacts/test_*.sh tests/delivery/test_*.sh tests/isolation/test_*.sh tests/platform/test_*.sh; do bash "$t" || rc=1; done
[ $rc -eq 0 ] && echo "ALL TESTS PASSED" || echo "TESTS FAILED"
exit $rc
