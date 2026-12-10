#!/usr/bin/env bash
#
# Automated bpm repo builder
#
# Author: Justus0405
# Date: 09.12.2026
# License: GPLv2

### GLOBAL VARIABLES ###

export scriptVersion="1.0"
export repoURL="${REPO_URL:-https://github.com/Tina-lel/bpm.git}"
export branch="${BRANCH:-stable}"
export pollInterval="${POLL_INTERVAL:-60}"
export buildBinaries="${BUILD_BINARIES:-false}"
export lastCommit="/home/builder/.lastCommit"

### COLOR CODES ###
export black="\e[1;30m"
export red="\e[1;31m"
export green="\e[1;32m"
export yellow="\e[1;33m"
export blue="\e[1;34m"
export purple="\e[1;35m"
export cyan="\e[1;36m"
export lightgray="\e[1;37m"
export gray="\e[1;90m"
export lightRed="\e[1;91m"
export lightGreen="\e[1;92m"
export lightYellow="\e[1;93m"
export lightBlue="\e[1;94m"
export lightPurple="\e[1;95m"
export lightcyan="\e[1;96m"
export white="\e[1;97m"
export bold="\e[1m"
export faint="\e[2m"
export italic="\e[3m"
export underlined="\e[4m"
export blinking="\e[5m"
export reset="\e[0m"

### FUNCTIONS ###

# Simple streamlined logger just like my usual scripts but with a twist
# Since we require some outputs without a newline this function supports printing
# on the same line as the previous output. To achieve this without massive case values
# I abuse the fact that Bash does not give a fuck if a variable is empty :3.
# If the message is called with the inline argument the inlineArgument variable will
# be populated with the required ANSI code and every possible printable output has
# this variable included at the start, if the argument is not called the variable remains empty
# and the output is printed normally.
log() {
    local message="$1"
    local type="$2"
    local inlineArgument="$3"

    if [[ ${inlineArgument} == "inline" || ${inlineArgument} == "true" ]]; then
        local inlineVariable="\e[1A\e[2K"
    fi

    case "${type}" in
    "info" | "INFO")
        echo -e "${inlineVariable}${gray}[${cyan}i${gray}]${reset} ${message}"
        ;;
    "section" | "SECTION")
        echo -e "${inlineVariable}${gray}[${yellow}!${gray}]${reset} ${message}"
        ;;
    "success" | "SUCCESS")
        echo -e "${inlineVariable}${gray}[${green}✓${gray}]${reset} ${message}"
        ;;
    "warning" | "WARNING")
        echo -e "${inlineVariable}${gray}[${red}!${gray}]${reset} ${message}"
        ;;
    "error" | "ERROR")
        echo -e "${inlineVariable}${red}Error:${reset} ${message}"
        exit 1
        ;;
    *)
        echo -e "${inlineVariable}[UNDEFINED] ${message}"
        ;;
    esac
}

# Clone the BPM repo for build tools and packages
# (until they are moved to another repo because tina is lazy lol)
# The clone lives on the persistent volume, so once it is there we keep it and
# let pullChanges handle the updating. No need to clone the whole thing again on
# every container restart, git is perfectly capable of doing that for us :3
cloneRepo() {
    if [[ -d "./bpm" ]]; then
        log "${repoURL} is already cloned, skipping..." "info"
        return 0
    fi

    log "Cloning ${repoURL}" "info"
    git clone "${repoURL}" >/dev/null 2>&1 || log "Could not clone ${repoURL}" "error"
    log "Successfully cloned ${repoURL}" "success" "inline"
}

# Let the build tool do its thing lol.
createPackages() {
    cd "/home/builder/bpm/build-tools" || log "Could not enter build tool path" "error"
    ./build-tool.sh all
}

# Move the newly built packages from the build tools pkgs folder into the
# mirror-data folder, which is the bind mount shared with the nginx mirror.
movePackages() {
    cd "/home/builder/bpm/build-tools" || log "Could not enter build tool path" "error"
    mv "pkgs/"* "/home/builder/mirror-data/"
}

# Clean after yourself would ya?
deleteBuildCache() {
    cd "/home/builder/bpm/build-tools" || log "Could not enter build tool path" "error"
    ./build-tool.sh clean --all
}

# Delete the previous build from the mirror folder before dropping the new one in.
# this runs after createPackages (so a failed build doesn't leave you with an empty mirror).
deleteCurrentBuilds() {
    rm -rf "/home/builder/mirror-data/"*
}

# Pull the latest changes from the configured branch. --ff-only tells git to
# refuse creating a merge commit if the histories somehow diverged, which is
# exactly what we want here, either it fast forwards cleanly or we notice that
# something is extremely wrong.
pullChanges() {
    cd "/home/builder/bpm" || log "Could not enter bpm path" "error"
    git pull --branch "${branch}" --ff-only --quiet || log "Could not pull changes" "error"
}

# Compare the commit we are on right now with the one we built last.
compareChanges() {
    local currentCommit
    currentCommit="$(git -C /home/builder/bpm rev-parse HEAD)" || log "Could not read current commit" "error"

    # build if never built before, or if HEAD differs from the last built commit
    [[ ! -f "${lastCommit}" || "$(cat "${lastCommit}")" != "${currentCommit}" ]]
}

# Remember which commit we just successfully built. This is only written after
# the build and the move went through. If anything explodes along the way the old
# marker stays untouched and the next poll tries the whole thing again, and again, and again.
markBuildComplete() {
    local builtCommit
    builtCommit="$(git -C /home/builder/bpm rev-parse HEAD)" || log "Could not read built commit" "error"
    printf '%s\n' "${builtCommit}" >"${lastCommit}"
}

# The whole program in one place:
#   1. make sure the repo exists and is up to date
#   2. check if there is anything new to build and bail out early if not
#   3. build everything, swap the mirror contents, clean up the build cache
#   4. record the built commit and sleep until the next poll
main() {
    cloneRepo
    pullChanges

    # See compareChanges()
    if ! compareChanges; then
        log "No changes since last build, skipping" "info"
        sleep "${pollInterval}"
        return 0
    fi

    createPackages
    deleteCurrentBuilds
    movePackages
    deleteBuildCache

    markBuildComplete
    sleep "${pollInterval}"
}

### PROGRAM START ###

main
