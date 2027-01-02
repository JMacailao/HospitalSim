#!/bin/bash
# Prints the game's version, such as 10.4, from index.html.
set -euo pipefail
grep -oE 'Tycoon \\xB7 [0-9]+\.[0-9]+' "$(dirname "$0")/../index.html" | head -1 | grep -oE '[0-9]+\.[0-9]+$'
