#!/bin/bash

set -e

# Apply sysctl config
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYSCTL_CONFIG_SOURCE="${SCRIPT_DIR}/z_config/sysctl.conf"
SYSCTL_CONFIG_TARGET="/etc/sysctl.conf"

if [[ -f "${SYSCTL_CONFIG_SOURCE}" ]]; then
    echo "Applying sysctl config from ${SYSCTL_CONFIG_SOURCE}"

    if [[ -f "${SYSCTL_CONFIG_TARGET}" ]]; then
        cp "${SYSCTL_CONFIG_TARGET}" "${SYSCTL_CONFIG_TARGET}.bak.$(date '+%Y%m%d_%H%M%S')"
    fi

    cp "${SYSCTL_CONFIG_SOURCE}" "${SYSCTL_CONFIG_TARGET}"

    echo "Reloading sysctl config..."
    sysctl -p "${SYSCTL_CONFIG_TARGET}"

    echo "sysctl config applied successfully."
else
    echo "WARNING: sysctl config file not found: ${SYSCTL_CONFIG_SOURCE}"
fi


# Start installing dependency packages
DOWNLOAD_FOLDER="/temp/download_packages"
mkdir -p "$DOWNLOAD_FOLDER"

# If INSTALL_FOLDER is not set -> use default /usr/local
if [ -z "$INSTALL_FOLDER" ]; then
    INSTALL_FOLDER="/usr/local"
    echo "INSTALL_FOLDER is not set. Using default: $INSTALL_FOLDER"
else
    echo "INSTALL_FOLDER = $INSTALL_FOLDER"
fi

# Create the directory if it does not exist
mkdir -p "$INSTALL_FOLDER"

# Change directory into INSTALL_FOLDER
cd "$INSTALL_FOLDER" || {
    echo "ERROR: Cannot cd into $INSTALL_FOLDER"
    exit 1
}

echo "Current directory: $(pwd)"

check_package() {
    dpkg -s "$1" >/dev/null 2>&1
}

install_if_missing() {
    local pkg="$1"

    if check_package "$pkg"; then
        echo "[✔] $pkg is already installed."
        return
    fi

    echo "[✘] $pkg not found. Installing..."
    apt update -y
    apt install -y "$pkg"
}

install_mongosh_if_missing() {
    if command -v mongosh >/dev/null 2>&1; then
        echo "✔ [mongosh] is already installed."
        mongosh --version
        return
    fi

    echo "✘ [mongosh] not found. Installing..."

    install_if_missing curl
    install_if_missing gnupg
    install_if_missing lsb-release
    install_if_missing ca-certificates

    local mongodb_version="8.0"
    local keyring="/usr/share/keyrings/mongodb-server-${mongodb_version}.gpg"
    local list_file="/etc/apt/sources.list.d/mongodb-org-${mongodb_version}.list"

    local ubuntu_codename
    ubuntu_codename="$(. /etc/os-release && echo "${VERSION_CODENAME}")"

    if [[ -z "$ubuntu_codename" ]]; then
        ubuntu_codename="$(lsb_release -cs)"
    fi

    echo "Ubuntu codename: ${ubuntu_codename}"

    curl -fsSL "https://pgp.mongodb.com/server-${mongodb_version}.asc" | \
        gpg --dearmor -o "${keyring}"

    echo "deb [ arch=amd64,arm64 signed-by=${keyring} ] https://repo.mongodb.org/apt/ubuntu ${ubuntu_codename}/mongodb-org/${mongodb_version} multiverse" > "${list_file}"

    apt update -y
    apt install -y mongodb-mongosh

    echo "mongosh installed successfully:"
    mongosh --version
}

install_dependency_packages() {
    # -----------------------------------------
    # Skip installation when running in CI
    # -----------------------------------------
    if [[ "$IS_RUNNING_CI" == "1" ]]; then
        echo "CI mode: skip installing dependency packages"
        return
    fi

    install_if_missing wget
    install_if_missing curl
    install_if_missing git
    install_if_missing build-essential
    install_if_missing gcc-14
    install_if_missing g++-14
    install_if_missing libgflags-dev
    install_if_missing libmongoc-1.0-0
    install_if_missing libbson-1.0-0
    install_if_missing cmake
    install_if_missing libssl-dev
    install_if_missing libsasl2-dev
    install_if_missing libboost-all-dev
    install_if_missing libfmt-dev
    install_if_missing libspdlog-dev

    install_mongosh_if_missing

    # Install PM2
    curl -fsSL https://deb.nodesource.com/setup_lts.x | bash -
    apt install -y nodejs
    node -v
    npm -v
    npm install -g pm2
    pm2 -v
}

install_dependency_packages

# Install the mongoc driver
if [ ! -f "$INSTALL_FOLDER/lib/libmongoc-1.0.so" ]; then
    cd "$DOWNLOAD_FOLDER"
    wget https://github.com/mongodb/mongo-c-driver/releases/download/1.23.0/mongo-c-driver-1.23.0.tar.gz
    tar xzf mongo-c-driver-1.23.0.tar.gz
    cd "$DOWNLOAD_FOLDER"/mongo-c-driver-1.23.0
    mkdir cmake-build
    cd "$DOWNLOAD_FOLDER"/mongo-c-driver-1.23.0/cmake-build
    pwd
    cmake -DCMAKE_INSTALL_PREFIX="$INSTALL_FOLDER" ..
    cmake -DENABLE_AUTOMATIC_INIT_AND_CLEANUP=OFF ..
    cmake -DMONGOC_TEST_USE_CRYPT_SHARED=OFF ..
    cmake --build . -j 4
    cmake --build . --target install
else
    echo "[Cache Hit] mongo-c-driver found -> skipping build."
fi

# Install the mongocxx driver
if [ ! -f "$INSTALL_FOLDER/lib/libmongocxx.so" ]; then
    cd "$DOWNLOAD_FOLDER"
    curl -OL https://github.com/mongodb/mongo-cxx-driver/releases/download/r3.6.7/mongo-cxx-driver-r3.6.7.tar.gz
    tar -xzf mongo-cxx-driver-r3.6.7.tar.gz

    find "$DOWNLOAD_FOLDER"/mongo-cxx-driver-r3.6.7/src -name "*.hpp" | while read file; do
    if grep -qE 'std::(u?int(8|16|32|64)_t)' "$file" && ! grep -q '<cstdint>' "$file"; then
        echo "Patching $file"
        sed -i '/#pragma once/a #include <cstdint>' "$file"
    fi
    done

    cd "$DOWNLOAD_FOLDER"/mongo-cxx-driver-r3.6.7/build
    cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$INSTALL_FOLDER"
    cmake --build . -j 4
    cmake --build . --target install
else
    echo "[Cache Hit] mongo-cxx-driver found -> skipping build."
fi

# Install google test
if [ -f "$INSTALL_FOLDER/lib/libgtest.a" ] || [ -d "$INSTALL_FOLDER/include/gtest" ]; then
    echo "[Cache Hit] GoogleTest already installed -> skipping build."
else
    cd "$DOWNLOAD_FOLDER"
    git clone https://github.com/google/googletest.git
    cd "$DOWNLOAD_FOLDER"/googletest
    cmake -B build -DCMAKE_INSTALL_PREFIX="$INSTALL_FOLDER"
    cmake --build build
    cmake --install build
fi

# Clean up if you want to keep the image size smaller
cd "$DOWNLOAD_FOLDER"
rm -rf glog
rm -rf boost_1_71_0*
rm -rf mongo-c*
rm -rf googletest

# Add Path
export LD_LIBRARY_PATH="$INSTALL_FOLDER/lib:$LD_LIBRARY_PATH"