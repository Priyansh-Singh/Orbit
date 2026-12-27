#!/bin/bash
# Puts the pictures and the test builds on the ci-screenshots branch, so they can be looked at: one commit without
# history, replaced each time. Needs GH_TOKEN. GitHub takes no files over 100 MB.
set -e
mkdir -p shots
cp Orbit-unsigned*.ipa shots/ 2>/dev/null || true
cd shots
rm -rf .git
find . -type f -size +90M -delete
git init -q -b ci-screenshots
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A
git commit -q -m "Screenshots for ${GITHUB_SHA::7}"
git push -q -f "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:ci-screenshots
rm -rf .git
