#!/usr/bin/env bash
set -e

########################################/ MSYS
########################################
UNAME_STR="$(uname -s 2>/dev/null || echo unknown)"

case "$UNAME_STR" in
  MINGW*|MSYS*)
    # Expected environment Git Bash
    ;;
  *)
    echo -e "\033[1;31m[ERROR]\033[0m This script must be run inside Git Bash."
    echo "Detected environment: $UNAME_STR"
    echo "Do NOT run this on Linux, macOS, or WSL."
    exit 1
    ;;
esac


########################################
# Colors
########################################
RED='\033[1;31m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
NC='\033[0m'

print_step() {
  echo -e "\n${BLUE}============================================================${NC}"
  echo -e "${BLUE}>>> $1${NC}"
  echo -e "${BLUE}============================================================${NC}\n"
}

print_ok()   { echo -e "${GREEN}[OK]${NC} $1"; }
print_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
print_err()  { echo -e "${RED}[ERROR]${NC} $1"; }

########################################
# Argument parsing
########################################
NON_INTERACTIVE=false
MIRROR="ask"
AUTO_CLEANUP="ask"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive) NON_INTERACTIVE=true ;;
    --mirror) MIRROR="$2"; shift ;;
    --cleanup) AUTO_CLEANUP="yes" ;;
    --no-cleanup) AUTO_CLEANUP="no" ;;
    *) print_err "Unknown argument: $1"; exit 1 ;;
  esac
  shift
done

########################################
# Mirror selection
########################################
print_step "STEP 0: SELECT DOWNLOAD MIRROR"

if [ "$MIRROR" = "ask" ] && [ "$NON_INTERACTIVE" = false ]; then
  echo "1) Official mirror (mirror.msys2.org)"
  echo "2) Tsinghua mirror (recommended for users in mainland China)"
  echo
  read -p "Enter choice [1-2]: " choice
  echo
  if [ "$choice" = "2" ]; then MIRROR="tsinghua"; else MIRROR="official"; fi
fi

if [ "$MIRROR" = "tsinghua" ]; then
  BASE_URL="https://mirrors.tuna.tsinghua.edu.cn/msys2/msys/x86_64"
  print_ok "Using Tsinghua mirror"
else
  BASE_URL="https://mirror.msys2.org/msys/x86_64"
  print_ok "Using official MSYS2 mirror"
fi

########################################
# Directories
########################################
DOWNLOAD_DIR="$HOME/msys2-bootstrap-packages"
EXTRACT_DIR="$HOME/msys2-bootstrap-extracted"

PKGS=(
  "$BASE_URL/pacman-6.1.0-11-x86_64.pkg.tar.zst"
  "$BASE_URL/pacman-mirrors-20250220-1-any.pkg.tar.zst"
  "$BASE_URL/msys2-keyring-1~20250214-1-any.pkg.tar.zst"
)

########################################
# Step 1: Admin check
########################################
print_step "STEP 1: CHECK ADMINISTRATOR PRIVILEGES"

TEST_FILE="/.admin_test_$$"
if touch "$TEST_FILE" 2>/dev/null; then
  rm -f "$TEST_FILE"
  print_ok "Administrator privileges confirmed"
else
  print_err "Please run Git Bash as Administrator"
  exit 1
fi

########################################
# Step 2: Check 7-Zip
########################################
print_step "STEP 2: CHECK 7-ZIP"

SEVENZ=$(which 7z 2>/dev/null || true)
if [ -z "$SEVENZ" ] && [ -x "/c/Program Files/7-Zip/7z.exe" ]; then
  SEVENZ="/c/Program Files/7-Zip/7z.exe"
fi

if [ -z "$SEVENZ" ]; then
  print_err "7-Zip not found. Install version 24.01+"
  exit 1
fi

VERSION=$("$SEVENZ" | grep -oE '[0-9]+\.[0-9]+' | head -n1)
REQUIRED="24.01"
verlte() { [ "$1" = "$2" ] || [ "$(printf '%s\n' "$1" "$2" | sort -V | head -n1)" = "$1" ]; }

if verlte "$VERSION" "$REQUIRED" && [ "$VERSION" != "$REQUIRED" ]; then
  print_err "7-Zip version $VERSION is too old (need >= 24.01)"
  exit 1
fi
print_ok "7-Zip version OK: $VERSION"

########################################
# Step 3: Download
########################################
print_step "STEP 3: DOWNLOAD PACKAGES"
echo "Download directory: $DOWNLOAD_DIR"
mkdir -p "$DOWNLOAD_DIR"

for url in "${PKGS[@]}"; do
  file="$DOWNLOAD_DIR/$(basename "$url")"
  if [ -f "$file" ]; then
    print_warn "Skipping existing $(basename "$file")"
  else
    echo "Downloading $(basename "$file")..."
    curl -L --fail -o "$file" "$url"
    print_ok "Downloaded $(basename "$file")"
  fi
done

########################################
# Step 4: Extract
########################################
print_step "STEP 4: EXTRACT PACKAGES"
echo "Extraction directory: $EXTRACT_DIR"
rm -rf "$EXTRACT_DIR"
mkdir -p "$EXTRACT_DIR"

for pkg in "$DOWNLOAD_DIR"/*.pkg.tar.zst; do
  echo "Extracting $(basename "$pkg")..."
  "$SEVENZ" x -so "$pkg" | "$SEVENZ" x -si -ttar -o"$EXTRACT_DIR" -y >/dev/null
  print_ok "Extracted $(basename "$pkg")"
done

########################################
# Step 5: Copy to root
########################################
print_step "STEP 5: COPY FILES TO ROOT"
cp -rf "$EXTRACT_DIR"/* /
print_ok "Files copied to MSYS2 root"

########################################
# Step 6: Pacman init
########################################
print_step "STEP 6: INITIALIZE PACMAN"

print_warn "Running pacman -Sy (errors ignored)"
pacman -Sy || true

pacman-db-upgrade && print_ok "pacman-db-upgrade done"
pacman-key --init && print_ok "pacman key initialized"
pacman-key --populate msys2 && print_ok "MSYS2 keys populated"
pacman -Syu || true

########################################
# Step 7: Cleanup
########################################
print_step "STEP 7: CLEANUP"

if [ "$AUTO_CLEANUP" = "ask" ] && [ "$NON_INTERACTIVE" = false ]; then
  read -p "Delete temporary files? [y/N]: " CLEAN_CHOICE
  [[ "$CLEAN_CHOICE" =~ ^[Yy]$ ]] && AUTO_CLEANUP="yes" || AUTO_CLEANUP="no"
fi

if [ "$AUTO_CLEANUP" = "yes" ]; then
  rm -rf "$DOWNLOAD_DIR" "$EXTRACT_DIR"
  print_ok "Temporary files deleted"
else
  print_warn "Temporary files kept"
  echo "  $DOWNLOAD_DIR"
  echo "  $EXTRACT_DIR"
fi

print_step "MSYS2 PACMAN BOOTSTRAP COMPLETED SUCCESSFULLY"
