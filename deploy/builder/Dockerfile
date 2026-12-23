# We use Arch Linux in production.
FROM archlinux:latest

# Global dockerfile variables
ARG UID=1000
ARG GID=1000

ARG runtimeDeps="bash ca-certificates curl git gzip jq tar wget"
ARG compileToolchainDeps="base-devel cmake meson ninja perl python swig gperf help2man diffutils cpio"
ARG compileKernelDeps="gmp mpfr libmpc libisl libelf pahole bc xxhash linux-api-headers"
ARG compileDeps="openssl zlib zstd brotli bzip2 xz libidn2 libunistring libpsl libnghttp2 pcre2 sqlite libseccomp libcap libcap-ng audit libldap libnl lm_sensors ncurses readline libpcap libssh2 lua54 jansson sdl2-compat libvpx openal freetype2 fuse3 device-mapper kmod libaio util-linux-libs libxcrypt libnsl libtirpc pam"
ARG compileHelperDeps="asciidoc docbook-xml docbook-xsl docbook5-xml libxml2 libxslt w3m lowdown ed"

# Install necessary packages
RUN pacman -Syy --noconfirm \
        ${runtimeDeps} \
        ${compileToolchainDeps} \
        ${compileKernelDeps} \
        ${compileDeps} \
        ${compileHelperDeps} \
    && rm -rf /var/cache/pacman/pkg/* \
    && yes | pacman -Scc

# Create non-root user
RUN groupadd --gid ${GID} builder && useradd --uid ${UID} --gid ${GID} --create-home --shell /bin/bash builder

# Switch to non-root user
USER builder

# Set working directory for file transfer
WORKDIR /home/builder

# Transfer all files which are not inside the .dockerignore with the correct user permissions
COPY --chown=builder:builder ./entrypoint.sh /usr/local/bin/entrypoint.sh
COPY --chown=builder:builder ./index.html /usr/local/share/bpm-builder/index.html

# Start the entrypoint script
CMD ["bash", "/usr/local/bin/entrypoint.sh"]
