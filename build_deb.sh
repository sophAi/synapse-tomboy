#!/usr/bin/env bash
# ==============================================================================
# Synapse 0.4.6 Debian Package Build Script
# Compatible with Ubuntu 24.04 / 26.04+ and Linux Mint 22.3 / 27+
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m' # No Color

log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_err()  { echo -e "${RED}[ERROR]${NC} $*"; }

is_pkg_installed() {
    dpkg-query -W -f='${Status}\n' "$1" 2>/dev/null | grep -qx "install ok installed"
}

echo -e "${BOLD}============================================================${NC}"
echo -e "${BOLD} Synapse 0.4.6 - Debian Package Builder${NC}"
echo -e " (Modern GCC / Vala Fixes + Tomboy Search & History Boost)"
echo -e "${BOLD}============================================================${NC}"

INSTALL_DEPS=false
CLEAN_ONLY=false

for arg in "$@"; do
    case "$arg" in
        -i|--install-deps)
            INSTALL_DEPS=true
            ;;
        -c|--clean)
            CLEAN_ONLY=true
            ;;
        -h|--help)
            echo "Usage: ./build_deb.sh [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  -i, --install-deps   Install missing build dependencies via sudo apt"
            echo "  -c, --clean          Clean build files and exit without compiling"
            echo "  -h, --help           Show this help message"
            exit 0
            ;;
        *)
            log_err "Unknown option: $arg"
            echo "Run './build_deb.sh --help' for usage."
            exit 1
            ;;
    esac
done

# Handle cleaning
clean_build() {
    log_info "Cleaning build files..."
    rm -rf debian/tmp debian/synapse debian/synapse-dbg debian/.debhelper debian/files \
           debian/*.substvars debian/*.log debian/debhelper-build-stamp \
           debian/autoreconf.after debian/autoreconf.before \
           autom4te.cache dist \
           po/.intltool-merge-cache.lock po/synapse.pot \
           config.h.in~ configure~
    if [ -f Makefile ]; then
        make distclean >/dev/null 2>&1 || make clean >/dev/null 2>&1 || true
    fi
    log_ok "Clean complete."
}

if [ "$CLEAN_ONLY" = true ]; then
    clean_build
    exit 0
fi

# 1. Dependency List
REQUIRED_PACKAGES=(
    "build-essential"
    "dpkg-dev"
    "fakeroot"
    "debhelper"
    "dh-autoreconf"
    "gnome-common"
    "intltool"
    "valac"
    "libzeitgeist-2.0-dev"
    "libdbus-glib-1-dev"
    "libgtk-3-dev"
    "libglib2.0-dev"
    "libgee-0.8-dev"
    "libjson-glib-dev"
    "libkeybinder-3.0-dev"
    "libnotify-dev"
    "librest-dev"
)

MISSING_PACKAGES=()
for pkg in "${REQUIRED_PACKAGES[@]}"; do
    if ! is_pkg_installed "$pkg"; then
        MISSING_PACKAGES+=("$pkg")
    fi
done

# AppIndicator check: configure.ac checks appindicator3-0.1, so prefer libappindicator3-dev
if is_pkg_installed "libappindicator3-dev"; then
    :
elif is_pkg_installed "libayatana-appindicator3-dev"; then
    log_warn "libayatana-appindicator3-dev is installed, but configure.ac checks 'appindicator3-0.1'."
    log_warn "Install 'libappindicator3-dev' if you need system tray indicator support."
else
    if apt-cache show libappindicator3-dev >/dev/null 2>&1; then
        MISSING_PACKAGES+=("libappindicator3-dev")
    else
        MISSING_PACKAGES+=("libayatana-appindicator3-dev")
    fi
fi

if [ ${#MISSING_PACKAGES[@]} -gt 0 ]; then
    if [ "$INSTALL_DEPS" = true ]; then
        log_info "Installing missing dependencies with sudo apt..."
        sudo apt-get update
        sudo apt-get install -y "${MISSING_PACKAGES[@]}"
    else
        log_warn "Missing required packages: ${MISSING_PACKAGES[*]}"
        echo ""
        echo "To install missing dependencies automatically, run:"
        echo "  ./build_deb.sh --install-deps"
        echo ""
        echo "Or install them manually:"
        echo "  sudo apt-get update && sudo apt-get install -y ${MISSING_PACKAGES[*]}"
        echo ""
        exit 1
    fi
fi

# 2. Prepare build directory
DIST_DIR="$SCRIPT_DIR/dist"
log_info "Cleaning temporary debian build state and stale dist packages..."
rm -rf debian/tmp debian/synapse debian/synapse-dbg debian/.debhelper debian/files \
       debian/*.substvars debian/*.log debian/debhelper-build-stamp \
       debian/autoreconf.after debian/autoreconf.before
rm -f "$DIST_DIR"/*.deb

# 3. Compile and build deb package
log_info "Starting package build (dpkg-buildpackage)..."
dpkg-buildpackage -us -uc -b

# 4. Copy debs to local dist/ folder for convenience
mkdir -p "$DIST_DIR"
PARENT_DIR="$(dirname "$SCRIPT_DIR")"
cp "$PARENT_DIR"/synapse_*.deb "$DIST_DIR"/ 2>/dev/null || true
cp "$PARENT_DIR"/synapse-dbg_*.deb "$DIST_DIR"/ 2>/dev/null || true

MAIN_DEB="$(ls -1 "$DIST_DIR"/synapse_*.deb 2>/dev/null | head -n 1 || true)"

log_ok "Build finished successfully!"
echo ""
echo -e "${BOLD}Debian Packages created:${NC}"
ls -lh "$DIST_DIR"/*.deb 2>/dev/null || ls -lh "$PARENT_DIR"/synapse_*.deb 2>/dev/null || true
echo ""
if [ -n "$MAIN_DEB" ]; then
    echo -e "${BOLD}To install the package on this system:${NC}"
    echo "  sudo dpkg -i $MAIN_DEB"
    echo "  sudo apt-get install -f"
    echo ""
fi
echo -e "${BOLD}============================================================${NC}"
