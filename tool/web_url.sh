#!/bin/sh
# Where the website is, so that invitations from the apps can link to it. Taken
# from WEB_URL, or else from the GitHub repository (GitHub Pages).
if [ -n "${WEB_URL+x}" ]; then echo "$WEB_URL"; exit; fi
git remote get-url origin 2>/dev/null |
  sed -nE 's#^(https://github\.com/|git@github\.com:)([^/]+)/(.+)$#\2 \3#p' |
  sed 's/\.git$//' | while read -r owner repo; do
    owner=$(echo "$owner" | tr '[:upper:]' '[:lower:]')
    if [ "$repo" = "$owner.github.io" ]; then echo "https://$owner.github.io/"
    else echo "https://$owner.github.io/$repo/"; fi
  done
