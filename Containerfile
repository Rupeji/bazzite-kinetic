ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite-nvidia-open:stable
ARG SHA_HEAD_SHORT=unknown

FROM scratch AS ctx
COPY build_files /

FROM ${BASE_IMAGE}
ARG SHA_HEAD_SHORT
LABEL org.opencontainers.image.revision="${SHA_HEAD_SHORT}"

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    bash /ctx/build.sh

RUN bootc container lint
