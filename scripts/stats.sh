#!/bin/zsh
set -euo pipefail

repo="epaxpax/gdesk"
dashboard="https://gdesk.goatcounter.com"
json=0

for arg in "$@"; do
  case "$arg" in
    --json) json=1 ;;
    -h|--help) print "usage: ${0:t} [--json]"; exit 0 ;;
    *) print -u2 "unknown argument: $arg"; exit 2 ;;
  esac
done

meta=$(gh api "repos/$repo" --jq '{stars: .stargazers_count, forks: .forks_count, watchers: .subscribers_count, open_issues: .open_issues_count}')
releases=$(gh api --paginate "repos/$repo/releases?per_page=100" | jq -s '[.[][] | {tag: .tag_name, published: .published_at, assets: [.assets[] | {name, downloads: .download_count}], zip: ([.assets[] | select(.name | endswith(".zip")) | .download_count] | add // 0), dmg: ([.assets[] | select(.name | endswith(".dmg")) | .download_count] | add // 0), total: ([.assets[].download_count] | add // 0)}]')
views=$(gh api "repos/$repo/traffic/views" --jq '{count, uniques}')
clones=$(gh api "repos/$repo/traffic/clones" --jq '{count, uniques}')
referrers=$(gh api "repos/$repo/traffic/popular/referrers")
paths=$(gh api "repos/$repo/traffic/popular/paths" --jq '[.[] | {path, count, uniques}]')

result=$(jq -n \
  --arg repo "$repo" \
  --arg dashboard "$dashboard" \
  --arg generated "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --argjson meta "$meta" \
  --argjson releases "$releases" \
  --argjson views "$views" \
  --argjson clones "$clones" \
  --argjson referrers "$referrers" \
  --argjson paths "$paths" \
  '{repo: $repo, generated_at: $generated, repo_stats: $meta,
    releases: $releases,
    downloads_total: {zip: ([$releases[].zip] | add // 0), dmg: ([$releases[].dmg] | add // 0), all: ([$releases[].total] | add // 0)},
    traffic_14d: {views: $views, clones: $clones, referrers: $referrers, paths: $paths},
    website_dashboard: $dashboard}')

if (( json )); then
  print -r -- "$result"
  exit 0
fi

print -r -- "$result" | jq -r '
  "== \(.repo)  (\(.generated_at))",
  "",
  "Stars: \(.repo_stats.stars)   Forks: \(.repo_stats.forks)   Watchers: \(.repo_stats.watchers)   Open issues: \(.repo_stats.open_issues)",
  "",
  "== Release downloads",
  (.releases[] | "  \(.tag | .[0:16] | . + (" " * (16 - length)))  dmg \(.dmg)  zip \(.zip)  total \(.total)"),
  "  ----------------",
  "  Total             dmg \(.downloads_total.dmg)  zip \(.downloads_total.zip)  total \(.downloads_total.all)",
  "",
  "== Traffic (last 14 days)",
  "  Views:  \(.traffic_14d.views.count) total, \(.traffic_14d.views.uniques) unique",
  "  Clones: \(.traffic_14d.clones.count) total, \(.traffic_14d.clones.uniques) unique",
  "",
  "  Top referrers:",
  (if (.traffic_14d.referrers | length) == 0 then "    (none)" else (.traffic_14d.referrers[] | "    \(.referrer): \(.count) (\(.uniques) unique)") end),
  "",
  "  Popular paths:",
  (if (.traffic_14d.paths | length) == 0 then "    (none)" else (.traffic_14d.paths[] | "    \(.path): \(.count) (\(.uniques) unique)") end),
  "",
  "== Website (GitHub Pages): no API stats, see \(.website_dashboard)"'
