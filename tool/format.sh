#!/bin/sh
# Formats the Dart code and every YAML file; with --check, only fails when something isn't formatted.
set -e
cd "$(dirname "$0")/.."

if [ "$1" = "--check" ]; then
  dart_options="--set-exit-if-changed -o none"
  prettier_option="--check"
else
  dart_options=""
  prettier_option="--write"
fi

dart format $dart_options -l 120 lib test tool
(cd packages/drum_notation && dart format $dart_options lib test)
# A fixed version, so that everyone formats the same. Files in .gitignore are skipped.
npx --yes prettier@3.10.3 $prettier_option --log-level warn "**/*.{yaml,yml}"
