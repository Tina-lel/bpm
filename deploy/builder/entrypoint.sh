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
    cd "/home/builder" || log "Could not enter builder home directory" "error"

    if [[ -d "./bpm" ]]; then
        log "${repoURL} is already cloned, skipping..." "info"
        return 0
    fi

    log "Cloning ${repoURL}" "info"
    git clone "${repoURL}" >/dev/null 2>&1 || log "Could not clone ${repoURL}" "error"
    log "Successfully cloned ${repoURL}" "success" "inline"
}

# Let the build tool do its thing lol.
# Exit on error so when a build fails
# we dont continue and overwrite the current mirror with a empty one
# and just keep trying until Tina fixes her pfusch.
createPackages() {
    cd "/home/builder/bpm/build-tools" || log "Could not enter build tool path" "error"
    ./build-tool.sh all || log "Build tool failed" "error"
}

# Same as above but also do packages which need to be compiled on the server.
# Is controlled via the ${buildBinaries} global variable.
compilePackages() {
    cd "/home/builder/bpm/build-tools" || log "Could not enter build tool path" "error"

    local oldCommit currentCommit changedPackages=()
    currentCommit="$(git -C /home/builder/bpm rev-parse HEAD)" || log "Could not read current commit" "error"

    # Only rebuild binaries for packages whose files changed since the last
    # build. Everything else is reused from the compile cache.
    if [[ -f "${lastCommit}" ]]; then
        oldCommit="$(cat "${lastCommit}")"
        mapfile -t changedPackages < <(git -C /home/builder/bpm diff --name-only "${oldCommit}" "${currentCommit}" -- build-tools/src_pkgs | cut -d/ -f3 | sort -u)
    fi

    # Dont do error handling because Tina.
    # Just continue buisness as usual compiling the rest and skipping the broken package
    ./build-tool.sh all --build-binaries "${changedPackages[@]}"
}

# Copy the newly built packages from the build tools pkgs folder into the
# mirror-data folder, which is the bind mount shared with the nginx mirror.
# Only overwrite what was built this run, so failed packages keep their last
# working version on the mirror.
movePackages() {
    cd "/home/builder/bpm/build-tools" || log "Could not enter build tool path" "error"
    log "Moving build packages to mirror..." "info"
    cp -rf "pkgs/." "/home/builder/mirror-data/"
    log "Successfully moved build packages to mirror" "success" "inline"
}

# Read one value out of a build tool .info file
# e.g. VERSION="69.420" or DESCRIPTION="Your Mom".
getPackageInfo() {
    local line
    line="$(grep -m1 "^$2=" "$1")" || return 0
    line="${line#*=}"
    line="${line#\"}"
    line="${line%\"}"
    printf '%s' "${line}"
}

# The mirror page is static and lives in the image, only the data changes per build via json.
generateIndex() {
    local source="/home/builder/bpm/build-tools/tmp"
    local release="/home/builder/mirror-data"
    local commit
    commit="$(git -C /home/builder/bpm rev-parse HEAD)" || log "Could not read current commit" "error"

    local records=() info sort pkg version description

    log "Generating index..." "info"

    # Go trough every .info file.
    # The path is tmp/<sort>/<package>.info
    # so the folder name is the sort and the file name is the package.
    # Each entry becomes a card in the page.
    # NOTE: Each .info file gets copied next to the tarball so the metadata link works.
    for info in "$source"/*/*.info; do
        [[ -f "$info" ]] || continue
        sort="$(basename "$(dirname "$info")")"
        pkg="$(basename "$info" .info)"

        # Publish the metadata for browser viewing next to each package tarball.
        mkdir -p "$release/$sort"
        cp -f "$info" "$release/$sort/$pkg.info" || log "Could not copy $info into release" "error"

        version="$(getPackageInfo "$info" VERSION)"
        description="$(getPackageInfo "$info" DESCRIPTION)"

        records+=("$(jq -nc --arg sort "$sort" --arg name "$pkg" \
            --arg version "${version:-unknown}" \
            --arg description "${description:-No description.}" \
            '{sort:$sort, name:$name, version:$version, description:$description}')") ||
            log "Could not write metadata for $pkg" "error"
    done

    # ${records} holds one compact JSON object per package. printf feeds them to
    # jq one line at a time and jq -s slurps them into the final document with
    # the branch/commit/date wrapper.
    # NOTE: time is kept as UTC because yes.
    printf '%s\n' "${records[@]}" | jq -s --arg branch "${branch}" --arg commit "${commit}" \
        --arg generated "$(date -u '+%Y-%m-%d %H:%M UTC')" \
        '{branch:$branch, commit:$commit, generated:$generated, packages:.}' \
        >"$release/index.json" || log "Could not generate index.json" "error"

    cp -f /usr/local/share/bpm-builder/index.html "$release/index.html" || log "Could not copy index.html into release" "error"
    log "Successfully generated index" "success" "inline"
}

# Clean temporary build files but keep the compiled binary cache for the next
# build so unchanged packages dont have to be compiled again.
deleteBuildCache() {
    cd "/home/builder/bpm/build-tools" || log "Could not enter build tool path" "error"
    ./build-tool.sh clean --compile-cache
    rm -rf "pkgs" "tmp"
}

# Pull the latest changes from the configured branch. --ff-only tells git to
# refuse creating a merge commit if the histories somehow diverged, which is
# exactly what we want here, either it fast forwards cleanly or we notice that
# something is extremely wrong.
# Also do git clean because somehow deleted directories dont get actually removed??
# -fd force deletes all untracked directories while -x deletes all untracked files.
# Exclude workingdir so the compiled binary cache survives across builds.
pullChanges() {
    cd "/home/builder/bpm" || log "Could not enter bpm path" "error"
    log "Pulling ${repoURL}" "info"
    git pull --ff-only --quiet origin "${branch}" || log "Could not pull changes" "error"
    git clean -fd -x -e workingdir || log "git clean failed" "error"
    log "Successfully pulled ${repoURL}" "success" "inline"
}

# Compare the commit we are on right now with the one we built last.
compareChanges() {
    local currentCommit
    log "Comparing changes..." "info"
    currentCommit="$(git -C /home/builder/bpm rev-parse HEAD)" || log "Could not read current commit" "error"

    # build if never built before, or if HEAD differs from the last built commit
    [[ ! -f "${lastCommit}" || "$(cat "${lastCommit}")" != "${currentCommit}" ]]
}

# Remember which commit we just successfully built. This is only written after
# the build and the move went through. If anything explodes along the way the old
# marker stays untouched and the next poll tries the whole thing again, and again, and again.
markBuildComplete() {
    local builtCommit
    log "Marking build complete..." "info"
    builtCommit="$(git -C /home/builder/bpm rev-parse HEAD)" || log "Could not read built commit" "error"
    printf '%s\n' "${builtCommit}" >"${lastCommit}"
    log "Successfully marked build complete" "success" "inline"
}

# The whole program in one place:
#   1. make sure the repo exists and is up to date
#   2. check if there is anything new to build and bail out early if not
#   3. build everything, update the mirror contents, refresh the index
#   4. clean up temporary build files, record the built commit and sleep until the next poll
main() {
    cloneRepo
    pullChanges

    # See compareChanges()
    if ! compareChanges; then
        log "No changes since last build, skipping..." "info" "inline"
        log "Waiting ${pollInterval}s..." "info"
        sleep "${pollInterval}"
        return 0
    fi

    # See compilePackages() and createPackages()
    if [[ ${buildBinaries} == true ]]; then
        compilePackages
    else
        createPackages
    fi

    movePackages
    generateIndex
    deleteBuildCache

    markBuildComplete
    log "Waiting ${pollInterval}s..." "info"
    sleep "${pollInterval}"
}

### PROGRAM START ###

while true; do
    main
done
