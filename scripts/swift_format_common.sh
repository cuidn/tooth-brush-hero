#!/usr/bin/env bash
# Sourced by format.sh / lint.sh. Defines `run_swift_format <args...>` using, in
# order: $ZP_SWIFT_FORMAT, `swift format` (Swift toolchain on PATH), `swift-format`,
# `xcrun swift-format` (Xcode), then the pinned Swift container via Docker.
# Formatting rules live in .swift-format; CI uses the Swift 6.2 container.

# shellcheck disable=SC2034 # used by format.sh and lint.sh
SWIFT_FORMAT_PATHS=(
  ToothBrushHero
  ToothBrushHeroTests
  ToothBrushHeroUITests
  BrushCore/Sources
  BrushCore/Tests
  BrushCore/Package.swift
)
SWIFT_FORMAT_IMAGE="${ZP_SWIFT_IMAGE:-swift:6.2-noble}"

run_swift_format() {
  if [ -n "${ZP_SWIFT_FORMAT:-}" ]; then
    "$ZP_SWIFT_FORMAT" "$@"
  elif command -v swift >/dev/null 2>&1 && swift format --version >/dev/null 2>&1; then
    swift format "$@"
  elif command -v swift-format >/dev/null 2>&1; then
    swift-format "$@"
  elif command -v xcrun >/dev/null 2>&1 && xcrun --find swift-format >/dev/null 2>&1; then
    xcrun swift-format "$@"
  elif command -v docker >/dev/null 2>&1; then
    docker run --rm -v "$PWD":/work -w /work "$SWIFT_FORMAT_IMAGE" swift format "$@"
  else
    echo "swift-format not found (install Xcode/Swift 6.x or Docker)" >&2
    return 127
  fi
}
