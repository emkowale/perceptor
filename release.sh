#!/usr/bin/env bash
# Perceptor release script - safe PHP updater, friendly status, self-healing git.
set -euo pipefail

# ==== CONFIG ==================================================================
OWNER="${OWNER:-emkowale}"
REPO="${REPO:-perceptor}"
PLUGIN_NAME="Perceptor"
PLUGIN_SLUG="perceptor"
MAIN_FILE="perceptor.php"
VERSION_CONST="PERCEPTOR_VERSION"
REMOTE_URL="${REMOTE_URL:-git@github.com:${OWNER}/${REPO}.git}"

# ==== UI HELPERS ==============================================================
C_RESET=$'\033[0m'; C_CYAN=$'\033[1;36m'; C_YEL=$'\033[1;33m'; C_RED=$'\033[1;31m'; C_GRN=$'\033[1;32m'
step(){ printf "${C_CYAN}==> %s${C_RESET}\n" "$*"; }
ok(){   printf "${C_GRN}[ok] %s${C_RESET}\n" "$*"; }
warn(){ printf "${C_YEL}[warn] %s${C_RESET}\n" "$*"; }
die(){  printf "${C_RED}[err] %s${C_RESET}\n" "$*"; exit 1; }
trap 'printf "${C_RED}[err] Release failed at line %s${C_RESET}\n" "$LINENO"' ERR

# ==== ARGS / TOOL CHECKS ======================================================
BUMP_TYPE="${1:-patch}"
[[ "$BUMP_TYPE" =~ ^(major|minor|patch)$ ]] || die "Usage: ./release.sh {major|minor|patch}"

command -v php >/dev/null || die "php not found"
command -v rsync >/dev/null || die "rsync not found"
command -v zip >/dev/null || die "zip not found"
GIT_OK=1
if ! command -v git >/dev/null; then
  GIT_OK=0
  warn "git not found; will skip git operations"
fi

git_repo_usable(){
  git rev-parse --is-inside-work-tree >/dev/null 2>&1
}

git_metadata_incomplete(){
  [[ -d ".git" ]] \
    && [[ ! -f ".git/HEAD" ]] \
    && [[ ! -f ".git/config" ]] \
    && [[ ! -d ".git/objects" ]] \
    && [[ ! -d ".git/refs" ]]
}

ensure_git_repo(){
  [[ "$GIT_OK" -eq 1 ]] || return 1
  git_repo_usable && return 0

  if git_metadata_incomplete; then
    bad_git_dir=".git.incomplete.$(date +%Y%m%d%H%M%S)"
    warn "Found incomplete .git metadata; moving it to ${bad_git_dir}"
    mv ".git" "$bad_git_dir"
  elif [[ -e ".git" ]]; then
    warn "Found .git metadata but git cannot use it here; skipping git operations"
    GIT_OK=0
    return 1
  fi

  step "No usable git repository found; initializing local repository"
  git init -b main >/dev/null 2>&1 || git init >/dev/null 2>&1
  git symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true

  if ! git_repo_usable; then
    warn "git init did not produce a usable repository; skipping git operations"
    GIT_OK=0
    return 1
  fi

  GIT_BOOTSTRAPPED=1
  ok "Initialized git repository in ${ROOT}"
  return 0
}

# ==== LOCATE REPO ROOT & MAIN FILE ===========================================
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"
GIT_BOOTSTRAPPED=0
ensure_git_repo || true

if [[ -f "${PLUGIN_SLUG}/${MAIN_FILE}" ]]; then
  SRC_DIR="${PLUGIN_SLUG}"
  MAIN_PATH="${PLUGIN_SLUG}/${MAIN_FILE}"
elif [[ -f "${MAIN_FILE}" ]]; then
  SRC_DIR="."
  MAIN_PATH="${MAIN_FILE}"
else
  die "Cannot find ${MAIN_FILE} at repo root or under ${PLUGIN_SLUG}/"
fi

# ==== GIT: SELF-HEAL & SYNC ===================================================
if [[ "$GIT_OK" -eq 1 ]]; then
  step "Preparing git state"
  if git remote get-url origin >/dev/null 2>&1; then
    git remote set-url origin "$REMOTE_URL" >/dev/null 2>&1 || true
  else
    git remote add origin "$REMOTE_URL" >/dev/null 2>&1 || true
  fi
  git rebase --abort >/dev/null 2>&1 || true
  git merge --abort >/dev/null 2>&1 || true
  git reset --merge >/dev/null 2>&1 || true

  current_branch="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  if [[ "$current_branch" != "main" ]]; then
    if git rev-parse --verify HEAD >/dev/null 2>&1; then
      if git show-ref --verify --quiet refs/heads/main; then
        git switch main >/dev/null 2>&1 || git checkout main >/dev/null 2>&1 || true
      else
        git switch -c main >/dev/null 2>&1 || git checkout -b main >/dev/null 2>&1 || true
      fi
    else
      git symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true
    fi
  fi

  step "Fetching remote branch & tags"
  git fetch origin main --tags || true
  if git show-ref --verify --quiet refs/remotes/origin/main; then
    git rev-parse --abbrev-ref --symbolic-full-name @{u} >/dev/null 2>&1 || git branch --set-upstream-to=origin/main main >/dev/null 2>&1 || true
    git merge --allow-unrelated-histories -s ours --no-edit origin/main -m "stitch: adopt origin/main (prefer local files)" >/dev/null 2>&1 || true
  fi
  if [[ "$GIT_BOOTSTRAPPED" -eq 1 ]]; then
    ok "Git repository bootstrapped"
  fi
  ok "Git ready"
else
  warn "Skipping git prep/fetch (no repo)."
fi

# ==== VERSION DISCOVERY =======================================================
step "Reading current version from ${MAIN_PATH}"
read_versions_php=$(cat <<'PHP'
$path = $argv[1];
$versionConst = $argv[2];
$src = file_get_contents($path);
if ($src === false) { fwrite(STDERR, "read fail\n"); exit(1); }

$versions = [];
if (preg_match_all('/(?mi)^\s*(?:\*\s*)?Version\s*:\s*([0-9]+\.[0-9]+\.[0-9]+)/', $src, $mh)) {
  foreach ($mh[1] as $v) $versions[] = $v;
}
$constRe = "/define\\(\\s*'" . preg_quote($versionConst, '/') . "'\\s*,\\s*'([0-9]+\\.[0-9]+\\.[0-9]+)'\\s*\\)\\s*;/";
if (preg_match($constRe, $src, $mc)) {
  $versions[] = $mc[1];
}
if (empty($versions)) { echo "0.0.0"; exit; }
usort($versions, 'version_compare');
echo end($versions);
PHP
)
BASE_VER="$(php -r "$read_versions_php" "$MAIN_PATH" "$VERSION_CONST")"
[[ -n "$BASE_VER" ]] || BASE_VER="0.0.0"

if [[ "$GIT_OK" -eq 1 ]]; then
  latest_tag="$(git tag | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sed 's/^v//' | sort -V | tail -n1 || true)"
  ver_ge(){ printf '%s\n%s\n' "$1" "$2" | sort -V -r | head -n1 | grep -qx "$1"; }
  if [[ -n "$latest_tag" ]] && ver_ge "$latest_tag" "$BASE_VER"; then
    BASE_VER="$latest_tag"
  fi
fi
ok "Base version: $BASE_VER"

IFS='.' read -r MAJ MIN PAT <<<"$BASE_VER"
case "$BUMP_TYPE" in
  major) ((MAJ+=1)); MIN=0; PAT=0 ;;
  minor) ((MIN+=1)); PAT=0 ;;
  patch) ((PAT+=1)) ;;
esac
NEXT="${MAJ}.${MIN}.${PAT}"

if [[ "$GIT_OK" -eq 1 ]]; then
  tag_exists(){ git rev-parse -q --verify "refs/tags/v$1" >/dev/null 2>&1; }
  while tag_exists "$NEXT"; do
    ((PAT+=1)); NEXT="${MAJ}.${MIN}.${PAT}"
  done
fi
printf "${C_CYAN}Preparing release v%s${C_RESET}\n" "$NEXT"

# ==== SAFE PHP UPDATER ========================================================
step "Updating ${MAIN_PATH} safely"
LAST_UPDATED_STAMP="$(date '+%Y-%m-%d %H:%M:%S %Z')"
fixer_php=$(cat <<'PHP'
$path = $argv[1];
$ver = $argv[2];
$pluginName = $argv[3];
$versionConst = $argv[4];
$lastUpdated = $argv[5];

$src = file_get_contents($path);
if ($src === false) { fwrite(STDERR, "read fail\n"); exit(1); }

$src = preg_replace("/\r\n?/", "\n", $src);
$src = preg_replace("/^[ \t]*\.[0-9]+\.[0-9]+\.[0-9]+'\)?;?\s*$/m", "", $src);

$lines = preg_split("/\n/", $src);
$limit = min(400, count($lines));
$start = -1;
$end = -1;
for ($i = 0; $i < $limit; $i++) {
  if (preg_match("/^\s*\/\*/", $lines[$i])) { $start = $i; break; }
}
if ($start >= 0) {
  for ($j = $start; $j < min($start + 120, count($lines)); $j++) {
    if (preg_match("/\*\//", $lines[$j])) { $end = $j; break; }
  }
}
if ($start < 0 || $end < 0) {
  array_splice($lines, 0, 0, [
    "/*",
    " * Plugin Name: " . $pluginName,
    " * Version: " . $ver,
    " * Last Updated: " . $lastUpdated,
    " */",
  ]);
} else {
  for ($k = $start; $k <= $end; $k++) {
    if (preg_match("/^\s*(?:\*\s*)?Version\s*:/i", $lines[$k])) { $lines[$k] = null; }
    if (preg_match("/^\s*(?:\*\s*)?Last\s+Updated\s*:/i", $lines[$k])) { $lines[$k] = null; }
  }
  $tmp = [];
  foreach ($lines as $ln) {
    if ($ln !== null) $tmp[] = $ln;
  }
  $lines = $tmp;

  $end = -1;
  for ($j = $start; $j < min($start + 120, count($lines)); $j++) {
    if (preg_match("/\*\//", $lines[$j])) { $end = $j; break; }
  }

  $ins = $start + 1;
  for ($k = $start; $k <= $end; $k++) {
    if (preg_match("/^\s*\*\s*Plugin\s+Name\s*:/i", $lines[$k])) { $ins = $k + 1; break; }
  }
  array_splice($lines, $ins, 0, [
    " * Version: " . $ver,
    " * Last Updated: " . $lastUpdated,
  ]);
}
$src = implode("\n", $lines);

$defRe = "/^\\s*define\\(\\s*'" . preg_quote($versionConst, '/') . "'\\s*,\\s*'[^']*'\\s*\\)\\s*;\\s*$/m";
$src = preg_replace($defRe, '', $src);

$inserted = 0;
$replacement = "define('" . $versionConst . "', '" . $ver . "');";
$src = preg_replace_callback(
  "/(if\\s*\\(\\s*!\\s*defined\\(\\s*'ABSPATH'\\s*\\)\\s*\\)\\s*exit;\\s*)/m",
  function($m) use ($replacement, &$inserted) {
    $inserted = 1;
    return $m[1] . "\n\n" . $replacement . "\n";
  },
  $src,
  1
);

if (!$inserted) {
  $src = preg_replace("/(<\\?php\\s*)/", "$1\n" . $replacement . "\n", $src, 1, $c);
  if ($c === 0) {
    $src = "<?php\n" . $replacement . "\n?>\n" . $src;
  }
}

if (!preg_match('/(?mi)^\s*(?:\*\s*)?Version\s*:\s*' . preg_quote($ver, '/') . '\b/', $src)) {
  fwrite(STDERR, "warn: header missing Version after update; continuing\n");
}
$constCheckRe = "/define\\(\\s*'" . preg_quote($versionConst, '/') . "'\\s*,\\s*'" . preg_quote($ver, '/') . "'\\s*\\)\\s*;/";
if (!preg_match($constCheckRe, $src)) {
  fwrite(STDERR, "warn: version constant missing after update; continuing\n");
}

if (file_put_contents($path, $src) === false) { fwrite(STDERR, "write fail\n"); exit(1); }
PHP
)
php -r "$fixer_php" "$MAIN_PATH" "$NEXT" "$PLUGIN_NAME" "$VERSION_CONST" "$LAST_UPDATED_STAMP"
ok "Updated ${MAIN_PATH} to v${NEXT}"

# ==== CHANGELOG AUTO-UPDATE ===================================================
step "Updating CHANGELOG.md"
CHANGELOG="CHANGELOG.md"
TODAY="$(date +%Y-%m-%d)"

if [[ ! -f "$CHANGELOG" ]]; then
  printf "# Changelog\n\n## [${NEXT}] - %s\n\n" "$TODAY" > "$CHANGELOG"
  ok "Created new CHANGELOG.md"
else
  if grep -qE '^## \[Unreleased\]' "$CHANGELOG"; then
    tmp="$(mktemp)"
    awk -v ver="$NEXT" -v today="$TODAY" '
      /^## \[Unreleased\]/ { print; print ""; print "## [" ver "] - " today; next }
      { print }
    ' "$CHANGELOG" >"$tmp" && mv "$tmp" "$CHANGELOG"
    ok "Added section [${NEXT}] under [Unreleased]"
  else
    tmp="$(mktemp)"
    awk -v ver="$NEXT" -v today="$TODAY" '
      NR==1 { print; print ""; print "## [" ver "] - " today; next }
      { print }
    ' "$CHANGELOG" >"$tmp" && mv "$tmp" "$CHANGELOG"
    ok "Prepended section [${NEXT}]"
  fi
fi

LOG_FILE="$(mktemp)"
if [[ "$GIT_OK" -eq 1 ]]; then
  HAS_HEAD=0
  if git rev-parse --verify HEAD >/dev/null 2>&1; then
    HAS_HEAD=1
  fi

  PREV_TAG=""
  RANGE=""
  if [[ "$HAS_HEAD" -eq 1 ]]; then
    PREV_TAG="$(git tag -l 'v[0-9]*' | sort -V | tail -n2 | head -n1)"
    if [[ -n "$PREV_TAG" ]]; then
      RANGE="${PREV_TAG}..HEAD"
    fi
  fi

  if [[ "$HAS_HEAD" -eq 0 ]]; then
    echo "* Release generated from local working tree" > "$LOG_FILE"
  elif [[ -n "$RANGE" ]]; then
    git log --no-merges --pretty=format:'* %s (%h)' "$RANGE" > "$LOG_FILE" 2>/dev/null || true
  else
    git log --no-merges --pretty=format:'* %s (%h)' --max-count=100 > "$LOG_FILE" 2>/dev/null || true
  fi
else
  echo "* Manual release (git unavailable)" > "$LOG_FILE"
fi

if [[ ! -s "$LOG_FILE" ]]; then
  echo "* Internal updates" > "$LOG_FILE"
fi

tmp="$(mktemp)"
awk -v ver="$NEXT" -v lf="$LOG_FILE" '
  {
    print
    if (!done && $0 ~ "^## \\[" ver "\\]") {
      print ""
      print "### Changes"
      while ((getline line < lf) > 0) print line
      close(lf)
      print ""
      done=1
    }
  }
' "$CHANGELOG" >"$tmp" && mv "$tmp" "$CHANGELOG"
rm -f "$LOG_FILE"

if [[ "$GIT_OK" -eq 1 ]]; then
  git add "$CHANGELOG"
fi

# ==== COMMIT / TAG / PUSH =====================================================
PUSHED_RELEASE_REF=0
if [[ "$GIT_OK" -eq 1 ]]; then
  step "Committing & tagging"
  if git rev-parse --verify HEAD >/dev/null 2>&1; then
    git add "$MAIN_PATH"
    git add "$CHANGELOG"
  else
    git add -A
  fi
  git commit -m "chore(release): v${NEXT}" >/dev/null 2>&1 || warn "Nothing to commit (files already updated)"
  git rev-parse --verify HEAD >/dev/null 2>&1 || die "Unable to create a git commit; cannot tag/push."
  git tag -f "v${NEXT}"

  step "Pushing branch & tag"
  PUSH_MAIN_OK=0
  PUSH_TAG_OK=0
  if git push origin main; then
    PUSH_MAIN_OK=1
  else
    warn "Push rejected; refetching and stitching then retrying"
    git fetch origin main --tags || true
    git merge --allow-unrelated-histories -s ours --no-edit origin/main -m "sync: prefer local files" || true
    if git push origin main; then
      PUSH_MAIN_OK=1
    else
      warn "Could not push main (continuing)"
    fi
  fi
  if git push -f origin "v${NEXT}"; then
    PUSH_TAG_OK=1
  else
    warn "Could not push tag v${NEXT}"
  fi

  if [[ "$PUSH_MAIN_OK" -eq 1 ]] && [[ "$PUSH_TAG_OK" -eq 1 ]]; then
    PUSHED_RELEASE_REF=1
    ok "Git pushed"
  else
    warn "Git push incomplete; local commit/tag and zip artifact were still created."
  fi
else
  warn "Skipping commit/tag/push (no repo)."
fi

# ==== BUILD ARTIFACT ==========================================================
step "Building zip artifact"
ART_DIR="artifacts"
PKG_DIR="package/${PLUGIN_SLUG}"
ZIP_NAME="${PLUGIN_SLUG}-v${NEXT}.zip"
rm -rf "$PKG_DIR" "$ART_DIR"
mkdir -p "$PKG_DIR" "$ART_DIR"
RSYNC_EXCLUDES=(--exclude ".git/" --exclude "artifacts/" --exclude "package/" --exclude ".github/" --exclude ".DS_Store")
if [[ "$SRC_DIR" == "." ]]; then
  rsync -a --delete "${RSYNC_EXCLUDES[@]}" ./ "$PKG_DIR/"
else
  rsync -a --delete "${RSYNC_EXCLUDES[@]}" "${SRC_DIR}/" "$PKG_DIR/"
fi
( cd "package" && zip -qr "../${ART_DIR}/${ZIP_NAME}" "${PLUGIN_SLUG}" )
ok "Built ${ART_DIR}/${ZIP_NAME}"

# ==== GITHUB RELEASE (OPTIONAL) ===============================================
if [[ "$GIT_OK" -eq 1 ]] && [[ "$PUSHED_RELEASE_REF" -eq 1 ]] && command -v gh >/dev/null 2>&1; then
  step "Publishing GitHub release v${NEXT}"
  GH_AUTH_STATUS="$(gh auth status -h github.com 2>&1 || true)"
  if grep -Eqi 'token .*invalid|failed to log in|not logged' <<<"$GH_AUTH_STATUS"; then
    warn "gh auth is invalid; skipping GitHub release."
    warn "Run: gh auth login -h github.com"
  else
    RELEASE_OK=0
    if gh release view "v${NEXT}" >/dev/null 2>&1; then
      warn "Release exists; updating asset"
      if gh release upload "v${NEXT}" "${ART_DIR}/${ZIP_NAME}" --clobber >/dev/null; then
        RELEASE_OK=1
      else
        warn "Could not upload release asset"
      fi
    else
      if gh release create "v${NEXT}" "${ART_DIR}/${ZIP_NAME}" -t "v${NEXT}" -n "Release ${NEXT}" >/dev/null; then
        RELEASE_OK=1
      else
        warn "Could not create GitHub release"
      fi
    fi

    if [[ "$RELEASE_OK" -eq 1 ]]; then
      ok "Release v${NEXT} published"
    else
      warn "GitHub release step failed (code/tag push and zip artifact still succeeded)."
    fi
  fi
else
  warn "Skipped GitHub release (git/gh unavailable or push incomplete)"
fi

rm -rf package

printf "${C_GRN}All done: ${ART_DIR}/${ZIP_NAME}${C_RESET}\n"
