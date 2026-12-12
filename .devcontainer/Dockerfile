FROM mcr.microsoft.com/devcontainers/python:1-3.12-bookworm

# The base image ships a Yarn apt repo whose GPG key has expired.
# It breaks every `apt-get update`, so dev container features fail to install.
# We don't use Yarn, so remove the repo.
RUN rm -f /etc/apt/sources.list.d/yarn.list /usr/share/keyrings/yarn*.gpg \
 && apt-get update \
 && rm -rf /var/lib/apt/lists/*
