# AlmaLinux 8 (glibc 2.28).
FROM almalinux:8

# Global dockerfile variables
ARG UID=1000
ARG GID=1000

# Install dependencies and clean cache to keep image size down
RUN dnf -y install \
        bash \
        ca-certificates \
        curl \
        findutils \
        gawk \
        git \
        gzip \
        jq \
        shadow-utils \
        tar \
        tzdata \
        util-linux \
    && dnf clean all \
    && rm -rf /var/cache/dnf /var/cache/yum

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
