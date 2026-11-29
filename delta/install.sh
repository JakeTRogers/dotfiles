#!/usr/bin/env bash

set -e

if command -v delta &> /dev/null; then
  echo "🟢 delta is already installed"
else
  getRelease -u https://github.com/dandavison/delta
  if ! command -v delta &> /dev/null; then
    echo "🔴 delta install failed"
    exit 1
  else
    echo "🟢 delta installed successfully"
  fi
fi
