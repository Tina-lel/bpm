#!/usr/bin/env bash
# buildpkg.sh v2 lol

# Global Variables
export BUILDTOOL_VERSION="0.1"
export BUILD_TOOL_PATH="$(pwd)"

# Color variables
export RED="\e[1;31m"
export GREEN="\e[1;32m"
export GRAY="\e[1;90m"
export CYAN="\e[1;36m"
export ENDCOLOR="\e[0m"

# Info variables
export SUCCESS="${GRAY}[${GREEN}✓${GRAY}]${ENDCOLOR}"
export ERROR="${RED}Error:${ENDCOLOR}"
export WARNING="${GRAY}[${RED}!${GRAY}]${ENDCOLOR}"
export INFO="${GRAY}[${CYAN}i${GRAY}]${ENDCOLOR}"

# Compiling variables
# TODO: seperate config
WORKING_DIR="$BUILD_TOOL_PATH/workingdir"

COMMON_FLAGS="-O3 -pipe -march=x86-64 -mtune=generic"
CFLAGS="${COMMON_FLAGS}"
CPPFLAGS="${COMMON_FLAGS}"
CXXFLAGS="${COMMON_FLAGS}"
MAKEFLAGS="-j$(nproc)"
RUSTFLAGS="--release -j $(nproc)"

# Snares variables
SNARES_DIR="$BUILD_TOOL_PATH/snares"

set -e

# Functions

dir_check() {
    if [[ ! -f "$(pwd)/$(basename "$0")" ]]; then
        echo -e "${ERROR} Please run $(basename "$0") only from its own directory."
        exit 1
    fi
}

check_args() {
    case "$1" in
    "all")
        shift
        build_all "$@"
        ;;
    "clean")
        shift
        clean "$@"
        ;;
    "snares")
        build_snares
        ;;
    "help")
        help_message
        ;;
    "version")
        version_message
        ;;
    "")
        echo -e "${ERROR} no operation specified. Use $(basename "$0") help"
        exit 1
        ;;
    *)
        echo -e "${ERROR} unrecognized option '$1'. Use $(basename "$0") help"
        exit 1
        ;;
    esac
}

pkg_validity_check() {
    if [[ ! -f "$1/pkg_info" ]]; then
        echo -e "${ERROR} Not a valid packet (missing pkg_info file)"
        exit 1
    fi
}

pkg_build() {
    source "$1/pkg_info"

    mkdir -p "$BUILD_TOOL_PATH/tmp/$SORT"
    mkdir -p "$BUILD_TOOL_PATH/pkgs/$SORT"

    mkdir -p "$1/src"
    mkdir -p "$1/build"

    tar -czf "$BUILD_TOOL_PATH/pkgs/$SORT/$1.tar.gz" "$1"
}

pkg_info() {
    source "$1/pkg_info"

    echo "DESCRIPTION=\"$DESCRIPTION\"" >"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "VERSION=\"$VERSION\"" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "MAINTAINER=\"$MAINTAINER\"" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "SORT=\"$SORT\"" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "SIZE=\"$(du --apparent-size -hs --bytes $BUILD_TOOL_PATH/pkgs/$SORT/$1.tar.gz | cut -f1)\"" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "SIZE_EXTRACT=\"$(du --apparent-size -hs --bytes $1 | cut -f1)\"" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "DEPENDENCIES=(${DEPENDENCIES[@]})" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "COMPILE_DEPENDENCIES=(${COMPILE_DEPENDENCIES[@]})" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "DOWNLOAD=\"$DOWNLOAD\"" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    echo "COMPILE=\"$COMPILE\"" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
    #echo "INSTALLED_FILES=(${INSTALLED_FILES[@]})" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"

    sha256=($(sha256sum "$BUILD_TOOL_PATH/pkgs/$SORT/$1.tar.gz"))
    echo "$sha256  $1.tar.gz" >>"$BUILD_TOOL_PATH/tmp/$SORT/$1.info"
}

pkg_bpminfo() {
    tar -czf "$BUILD_TOOL_PATH/pkgs/$1/BPMINFO.tar.gz" $1/*
}

pkg_compilecheck() {
    source "$1/pkg_info"
    if [[ "$COMPILE" == "true" ]]; then
        return 0
    else
        return 1
    fi
}

pkg_compile() {
    PKG_DIR="$WORKING_DIR/cache/$1"
    PREFIX="$WORKING_DIR/usr"
    BIN_DIR="$WORKING_DIR/src_pkgs-bin/${1}_bin"
    NEW_BIN_DIR="$WORKING_DIR/bin-build/${1}_bin"

    rm -rf "$PKG_DIR"
    cp -r "$BUILD_TOOL_PATH/src_pkgs/$1" "$PKG_DIR"
    mkdir -p "$PKG_DIR/src"
    mkdir -p "$PKG_DIR/build"

    source "$PKG_DIR/pkg_info"

    if [[ "$DOWNLOAD" == "true" ]]; then
        DOWNLOAD_SRC
    fi
    COMPILE_SRC

    rm -rf "$NEW_BIN_DIR"
    mkdir -p "$NEW_BIN_DIR/build"
    mv "$PKG_DIR/build/"* "$NEW_BIN_DIR/build/"

    echo "# Package info (${1}_bin)" >"$NEW_BIN_DIR/pkg_info"
    echo "# Compiled by build-tool on $(date +%Y-%m-%d\ %H:%m)" >>"$NEW_BIN_DIR/pkg_info"
    echo "DESCRIPTION=\"$DESCRIPTION [Binary]\"" >>"$NEW_BIN_DIR/pkg_info"
    echo "VERSION=\"${VERSION}-bin\"" >>"$NEW_BIN_DIR/pkg_info"
    echo "SORT=\"bin\"" >>"$NEW_BIN_DIR/pkg_info"
    echo "COMPILE_DEPENDENCIES=()" >>"$NEW_BIN_DIR/pkg_info"
    echo "DEPENDENCIES=(${DEPENDENCIES[@]})" >>"$NEW_BIN_DIR/pkg_info"
    echo "DOWNLOAD=\"false\"" >>"$NEW_BIN_DIR/pkg_info"
    echo "COMPILE=\"false\"" >>"$NEW_BIN_DIR/pkg_info"

    grep "ROOT_FOR_INSTALL=\"" "$BUILD_TOOL_PATH/src_pkgs/$1/pkg_info" >>"$NEW_BIN_DIR/pkg_info"
    grep "PREFIX=\"" "$BUILD_TOOL_PATH/src_pkgs/$1/pkg_info" | head -n 1 >>"$NEW_BIN_DIR/pkg_info"

    echo "INSTALLED_FILES=(${INSTALLED_FILES[@]})" >>"$NEW_BIN_DIR/pkg_info"

    rm -rf "$BIN_DIR"
    mv "$NEW_BIN_DIR" "$BIN_DIR"
}

build_all() {
    rebuild_array=()
    case "$1" in
    "--build-binaries")
        echo -e "${WARNING} Compiling Packages\n"
        build_binaries="true"
        shift
        rebuild_array=("$@")
        ;;
    "")
        ;;
    *)
        echo -e "${ERROR} '$1' not understood."
        exit 1
        ;;
    esac
    echo -e "${INFO} Building all packages\n"
    rm -rf "pkgs" "tmp"
    mkdir -p "pkgs"
    mkdir -p "tmp"

    cd "$BUILD_TOOL_PATH/src_pkgs" || {
        echo "${ERROR} could not find src_pkgs folder"
        exit 1
    }

    package_ammount="$(ls -1 | wc -l)"

    counter="1"
    for package in *; do
        echo -e "\e[1A\e[2K${INFO} Checking validity of $package... [$counter/$package_ammount]"
        pkg_validity_check "$package"
        counter="$(($counter + 1))"
    done
    echo -e "\e[1A\e[2K${SUCCESS} Checking validity\n"

    if [[ "$build_binaries" == "true" ]]; then

        mkdir -p "$WORKING_DIR/cache"
        mkdir -p "$WORKING_DIR/usr"
        mkdir -p "$WORKING_DIR/src_pkgs-bin"

        # Drop cached binaries for packages that no longer exist or no longer compile
        for cached in "$WORKING_DIR/src_pkgs-bin"/*; do
            [[ -d "${cached}" ]] || continue
            cached_name="$(basename "${cached}")"
            cached_name="${cached_name%_bin}"
            if [[ ! -f "$BUILD_TOOL_PATH/src_pkgs/${cached_name}/pkg_info" ]] || ! pkg_compilecheck "${cached_name}"; then
                rm -rf "${cached}"
            fi
        done

        compile_array=()

        counter="1"
        for package in *; do
            echo -e "\e[1A\e[2K${INFO} Checking if $package needs to be compiled... [$counter/$package_ammount]"
            if pkg_compilecheck "$package"; then
                compile_array+=("$package")
            fi
            counter="$(($counter + 1))"
        done
        echo -e "\e[1A\e[2K${SUCCESS} Compile Check"

        # Check if some Packages have already been compiled, and skip them.
        # So that you dont have to start compiling big repositories from the beginning
        # if one package makes an oopsie woopsie
        if [[ ! -z "$(ls -A $WORKING_DIR/src_pkgs-bin)" ]]; then
            cd "$WORKING_DIR/src_pkgs-bin" || {
                echo -e "${ERROR} could not enter temp path"
                exit 1
            }

            compile_skip=(*)
            skipped_packages=()
            for del in "${compile_skip[@]}"; do
                del_trim="${del::-4}"
                if [[ " ${rebuild_array[*]} " == *" ${del_trim} "* ]]; then
                    continue
                fi
                skipped_packages+=("$del_trim")
                for element in "${!compile_array[@]}"; do
                    if [[ "${compile_array[element]}" = "$del_trim" ]]; then
                        unset 'compile_array[element]'
                    fi
                done
            done
            if [[ "${#skipped_packages[@]}" != "0" ]]; then
                echo -e "\n\e[1A\e[2K${WARNING} Skipping compilation of: ${skipped_packages[@]}"
            fi
        fi

        if [[ "${#compile_array[@]}" != "0" ]]; then
            echo -e "${INFO} Packages to compile: ${compile_array[@]}\n"
        fi

        cd "$WORKING_DIR/cache" || {
            echo -e "${ERROR} could not enter temp path"
            exit 1
        }

        compile_failed=()
        counter="1"
        for package in "${compile_array[@]}"; do
            echo -e "\e[1A\e[2K${INFO} Compiling $package... [$counter/${#compile_array[@]}]"
            set +e
            (
                set -e
                pkg_compile "$package"
            )
            compile_status="$?"
            set -e
            if [[ "${compile_status}" != "0" ]]; then
                compile_failed+=("$package")
            fi
            counter="$(($counter + 1))"
        done
        echo -e "\e[1A\e[2K${SUCCESS} Compiling\n"
        for package in "${compile_failed[@]}"; do
            echo -e "${WARNING} Failed to compile $package, keeping last working version if available\n"
        done
        rm -rf "$WORKING_DIR/bin-build"

        cd "$BUILD_TOOL_PATH/src_pkgs" || {
            echo "${ERROR} could not find src_pkgs folder"
            exit 1
        }

    fi

    while :; do
        build_failed=()
        counter="1"
        for package in *; do
            echo -e "\e[1A\e[2K${INFO} Compressing $package... [$counter/$package_ammount]"
            set +e
            (
                set -e
                pkg_build "$package"
            )
            build_status="$?"
            set -e
            if [[ "${build_status}" != "0" ]]; then
                build_failed+=("$package")
            fi
            counter="$(($counter + 1))"
        done
        echo -e "\e[1A\e[2K${SUCCESS} Compressing\n"
        for package in "${build_failed[@]}"; do
            echo -e "${WARNING} Failed to build $package, skipping...\n"
        done

        info_failed=()
        counter="1"
        for package in *; do
            echo -e "\e[1A\e[2K${INFO} Writing info for $package... [$counter/$package_ammount]"
            set +e
            (
                set -e
                pkg_info "$package"
            )
            info_status="$?"
            set -e
            if [[ "${info_status}" != "0" ]]; then
                info_failed+=("$package")
            fi
            counter="$(($counter + 1))"
        done
        echo -e "\e[1A\e[2K${SUCCESS} Writing info\n"
        for package in "${info_failed[@]}"; do
            echo -e "${WARNING} Failed to write info for $package, skipping...\n"
        done

        if [[ "$build_binaries" == "true" && "$compiled_pkgs" != "true" ]]; then
            cd "$WORKING_DIR/src_pkgs-bin" || {
                echo "${ERROR} could not find src_pkgs-bin folder"
                exit 1
            }
            compiled_pkgs="true"
            continue
        fi

        break
    done

    cd "$BUILD_TOOL_PATH/tmp" || {
        echo "${ERROR} could not find tmp folder"
        exit 1
    }

    sort_ammount="$(ls -1 | wc -l)"

    counter="1"
    for sort in *; do
        echo -e "\e[1A\e[2K${INFO} Writing bpminfo for $sort... [$counter/$sort_ammount]"
        pkg_bpminfo "$sort"
        counter="$(($counter + 1))"
    done
    echo -e "\e[1A\e[2K${SUCCESS} Writing bpminfo"
}

clean() {
    case "$1" in
    "--all")
        echo -e "${INFO} Deleting pkg folder"
        rm -rf "pkgs"
        echo -e "${INFO} Deleting tmp folder"
        rm -rf "tmp"
        echo -e "${INFO} Deleting workingdir folder"
        rm -rf "workingdir"
        echo -e "${INFO} Deleting emtpy folders"
        find src_pkgs/ -empty -type d -delete
        ;;
    "--compile-cache")
        echo -e "${INFO} Deleting workingdir/cache folder"
        rm -rf "workingdir/cache"
        echo -e "${INFO} Deleting workingdir/usr folder"
        rm -rf "workingdir/usr"
        ;;
    "--snares")
        echo -e "${INFO} Deleting snares/cache folder"
        rm -rf "snares/cache"
        echo -e "${INFO} Deleting snares/out folder"
        rm -rf "snares/out"
        ;;
    "--snares-all")
        echo -e "${INFO} Deleting snares/cache folder"
        rm -rf "snares/cache"
        echo -e "${INFO} Deleting snares/out folder"
        rm -rf "snares/out"
        echo -e "${INFO} Deleting snares/buildroot folder"
        rm -rf "snares/buildroot"
        ;;
    "")
        echo -e "${INFO} Deleting tmp folder"
        rm -rf "tmp"
        ;;
    *)
        echo -e "${ERROR} '$1' not understood."
        exit 1
        ;;
    esac
    exit 0
}

build_snares() {
    echo -e "${INFO} This will build a tar and iso of snares linux using buildroot."
    echo -e "${WARNING} This is still very much experimental and lacking alot of documentation"
    echo -e "${WARNING} and instructions and things may be very broken and unfinished."

    mkdir -p "$SNARES_DIR/cache"
    mkdir -p "$SNARES_DIR/buildroot"
    mkdir -p "$SNARES_DIR/out"

    if [[ ! -d "$SNARES_DIR/cache/fsoverlay" ]]; then
        cd "$SNARES_DIR/cache" || {
            echo "${ERROR} could not find cache folder"
            exit 1
        }

        echo -e "${INFO} Creating file system overlay"

        mkdir -p "$SNARES_DIR/cache/fsoverlay/usr/share"
        mkdir -p "$SNARES_DIR/cache/fsoverlay/usr/lib"
        mkdir -p "$SNARES_DIR/cache/fsoverlay/usr/bin"

        # Install keymaps, if they dont exist yet
        wget -O bkeymaps.tar.gz https://dev.alpinelinux.org/bkeymaps/bkeymaps-1.13.tar.gz
        tar -xzf bkeymaps.tar.gz --strip-components=1
        mv "bkeymaps" "$SNARES_DIR/cache/fsoverlay/usr/share/"

        # Write os-release (for da neofetch.. uhh i mean fastfetch)
        echo -e "NAME=Snares\nVERSION=1\nID=snares\nVERSION_ID=1\nPRETTY_NAME=\"Snares Linux :3\"" >"$SNARES_DIR/cache/fsoverlay/usr/lib/os-release"

        # Install bpm
        wget -O - https://raw.githubusercontent.com/Tina-lel/bpm/refs/heads/stable/bpm >"$SNARES_DIR/cache/fsoverlay/usr/bin/bpm"
        chmod +x "$SNARES_DIR/cache/fsoverlay/usr/bin/bpm"
    fi

    cd "$SNARES_DIR/buildroot" || {
        echo "${ERROR} could not find buildroot folder"
        exit 1
    }

    # If the folder is empty, download buildroot
    if ! find -mindepth 1 -maxdepth 1 | read; then
        echo -e "${INFO} Downloading buildroot"
        wget -O buildroot.tar.gz https://buildroot.org/downloads/buildroot-2026.11.tar.gz
        tar -xzf buildroot.tar.gz --strip-components=1
    fi

    echo -e "${INFO} Copying configuration"
    cp "$SNARES_DIR/BUILDROOT.config" ".config"
    sed -i 's,BR2_ROOTFS_OVERLAY=.*,BR2_ROOTFS_OVERLAY=\"'$SNARES_DIR/cache/fsoverlay'\",g' ".config"

    echo -e "${WARNING} BUILDING"
    make

    echo -e "${INFO} Moving images to \"$SNARES_DIR/out\""
    mv "output/images/rootfs.iso9660" "$SNARES_DIR/out/snares_$(date "+%Y_%m_%d").iso"
    mv "output/images/rootfs.tar.gz" "$SNARES_DIR/out/snares_$(date "+%Y_%m_%d").tar.gz"
}

help_message() {
    echo -e "usage: $(basename "$0") <operation>"
    echo -e "operations:"
    echo -e "   build-tool.sh all [--build-binaries]"
    echo -e "   build-tool.sh clean [--all] [--compile-cache] [--snares] [--snares-all]"
    echo -e "   build-tool.sh snares"
    echo -e "   build-tool.sh help"
    echo -e "   build-tool.sh version"
}

version_message() {
    echo -e ""
    echo -e "───▄▄▄         bpm build-tool.sh v$BUILDTOOL_VERSION - bash 5.2.37"
    echo -e "─▄▀░▄░▀▄       Copyright (C) 2024-present Tina-lel"
    echo -e "─█░█▄▀░█       Copyright (C) 2024-present Justus0405"
    echo -e "─█░▀▄▄▀█▄█▄▀"
    echo -e "▄▄█▄▄▄▄███▀    This program may be freely redistributed under"
    echo -e "               the terms of the GNU General Public License v2.0"
    echo -e ""
    exit 0
}

# Program start

dir_check
check_args "$@"
