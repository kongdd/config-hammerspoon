#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
for suite in config editor_navigation finder finder_trash keyboard_remap keymapping keymapping_states modifier_release rustdesk minimize powerpoint; do
    luajit "tests/$suite.lua"
done
