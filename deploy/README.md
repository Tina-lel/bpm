# bpm mirror

A small package mirror for bpm, split into two Docker Compose stacks:

- `mirror/` serves `mirror/mirror-data` with nginx on `127.0.0.1:8080`.
- `builder/` tracks the bpm repo, builds the packages and writes them into the same `mirror/mirror-data` directory.

## Requirements

- Docker
- Docker Compose
- UID/GID `1000` (adjust `user:` in both compose files if yours differs)

## Setup

1. Create the shared data directory first so Docker doesn't create it as root:

```shell
cd bpm/deploy
mkdir -p mirror/mirror-data
```

2. Start the mirror:

```shell
cd bpm/deploy/mirror
./make.sh
```

3. In another terminal, start the builder:

```shell
cd bpm/deploy/builder
./make.sh
```

> [!NOTE]
> The mirror is then available at `http://127.0.0.1:8080`.
> The first build takes a while at large sizes.

## Configuration

- The builder is configured in `builder/docker-compose.yml`:

```plaintext
REPO_URL        repository to build
BRANCH          branch to track
POLL_INTERVAL   seconds between checks
BUILD_BINARIES  also build binary packages
TZ              container timezone
```

> [!NOTE]
> The builder only rebuilds when the tracked commit changes.
> The last built commit is stored in `builder/builder-data/.lastCommit`.

## Shutdown

- inside mirror/ or builder/

```shell
./kill.sh
```

> [!NOTE]
> The mirror only listens on localhost.
> Change the port binding in `mirror/docker-compose.yml` if you want to expose it.
