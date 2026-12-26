#!/bin/bash
# Naikkan versi di file VERSION: ./scripts/bump-version.sh patch|minor|major
set -euo pipefail
cd "$(dirname "$0")/.."
IFS=. read -r MAJOR MINOR PATCH < VERSION
case "${1:-}" in
  major) MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0 ;;
  minor) MINOR=$((MINOR + 1)); PATCH=0 ;;
  patch) PATCH=$((PATCH + 1)) ;;
  *) echo "Pakai: $0 patch|minor|major (sekarang $(cat VERSION))"; exit 1 ;;
esac
echo "$MAJOR.$MINOR.$PATCH" > VERSION
echo "Versi baru: $(cat VERSION)"
