#!/usr/bin/env bash
# SessionStart hook: يتأكد إن Flutter بالنسخة اللي في .flutter-version متسطّب.
# - في الجلسة السحابية (CLAUDE_CODE_REMOTE=true): لو مش متسطّب، يسطّبه من github.com/flutter/flutter.
# - على جهاز شخصي: مابينزّلش حاجة أبدًا؛ بيقول بس لو Flutter مش موجود أو نسخته مختلفة.
# دايمًا بيخرج بـ 0 عشان الجلسة تكمّل.
set -uo pipefail

ROOT="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
VERSION_FILE="$ROOT/.flutter-version"
FLUTTER_HOME="${FLUTTER_HOME:-$HOME/flutter}"
REPO_URL="https://github.com/flutter/flutter.git"

log() { echo "[session-start] $*"; }

if [[ ! -f "$VERSION_FILE" ]]; then
  log "مش لاقي $VERSION_FILE، فمش هتأكد من Flutter."
  exit 0
fi
VERSION="$(tr -d '[:space:]' < "$VERSION_FILE")"

# النسخة اللي متسطّبة فعلًا (فاضية لو مفيش).
installed_version() {
  local bin="$1"
  "$bin" --version --machine 2>/dev/null \
    | grep -o '"frameworkVersion"[^,}]*' | head -n1 | grep -o '[0-9][0-9.]*' || true
}

# بيضيف Flutter للـ PATH في باقي الجلسة.
export_path() {
  local bin_dir="$1"
  export PATH="$bin_dir:$PATH"
  if [[ -n "${CLAUDE_ENV_FILE:-}" ]]; then
    echo "export PATH=\"$bin_dir:\$PATH\"" >> "$CLAUDE_ENV_FILE"
  fi
}

print_version() {
  "$1" config --no-analytics >/dev/null 2>&1 || true
  "$1" --version
}

# 1) Flutter موجود بالنسخة الصح (في FLUTTER_HOME أو على الـ PATH)؟
for candidate in "$FLUTTER_HOME/bin/flutter" "$(command -v flutter 2>/dev/null || true)"; do
  [[ -n "$candidate" && -x "$candidate" ]] || continue
  if [[ "$(installed_version "$candidate")" == "$VERSION" ]]; then
    export_path "$(dirname "$candidate")"
    log "Flutter $VERSION متسطّب."
    print_version "$candidate"
    exit 0
  fi
done

# 2) جهاز شخصي: مابننزّلش حاجة.
if [[ "${CLAUDE_CODE_REMOTE:-}" != "true" ]]; then
  if command -v flutter >/dev/null 2>&1; then
    log "Flutter متسطّب بس نسخته مش $VERSION. التسطيب الأوتوماتيك في الجلسة السحابية بس."
  else
    log "Flutter مش متسطّب على الجهاز ده (المطلوب $VERSION). التسطيب الأوتوماتيك في الجلسة السحابية بس."
  fi
  exit 0
fi

# 3) الجلسة السحابية: نسطّب النسخة المطلوبة.
log "بسطّب Flutter $VERSION في $FLUTTER_HOME ..."
if [[ -d "$FLUTTER_HOME" ]]; then
  if [[ -d "$FLUTTER_HOME/.git" ]]; then
    rm -rf "$FLUTTER_HOME"
  else
    log "فيه فولدر $FLUTTER_HOME مش Flutter، مش همسحه. غيّر FLUTTER_HOME أو امسحه بإيدك."
    exit 0
  fi
fi
if ! git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$VERSION" "$REPO_URL" "$FLUTTER_HOME"; then
  log "فشل تنزيل Flutter $VERSION من $REPO_URL. اتأكد من النت وإعدادات الشبكة (docs/ENVIRONMENT.md)."
  exit 0
fi
if [[ "$(installed_version "$FLUTTER_HOME/bin/flutter")" != "$VERSION" ]]; then
  log "Flutter اتنزّل بس مش بيشتغل صح (أول تشغيل بينزّل Dart من storage.googleapis.com)."
  exit 0
fi
export_path "$FLUTTER_HOME/bin"
log "Flutter $VERSION اتسطّب."
print_version "$FLUTTER_HOME/bin/flutter"
exit 0
