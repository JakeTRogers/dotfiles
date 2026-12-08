#!/usr/bin/env bash

set -e

if command -v just &> /dev/null; then
  echo "🟢 just is already installed"
else
  getRelease -u https://github.com/casey/just
  if ! command -v just &> /dev/null; then
    echo "🔴 just install failed"
    exit 1
  else
    echo "🟢 just installed successfully"
  fi
fi
