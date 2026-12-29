# Standalone builds resolve the same signed native APK closures as the release workflow.
ARG BUILD_TOOLS=local-wolfi-builder
ARG ARCHIVE_TOOLS=local-wolfi-builder
ARG RUNTIME_BASE_IMAGE=local-wolfi-runtime
ARG VERSION=2026.12.2-local
ARG REVISION=unknown
ARG CREATED=unknown
ARG TARGETARCH

FROM scratch AS apko-amd64
ADD --checksum=sha256:71fada2eaa9a0a05b427b4a54138b706b0c608dc7555370d04a6b2d1b774d10f https://github.com/chainguard-dev/apko/releases/download/v1.5.3/apko_1.5.3_linux_amd64.tar.gz /apko.tar.gz

FROM scratch AS apko-arm64
ADD --checksum=sha256:6c09bddbb304da549efcb4ff8f0b0b1ccc392422af3918e8ca87b4147443804f https://github.com/chainguard-dev/apko/releases/download/v1.5.3/apko_1.5.3_linux_arm64.tar.gz /apko.tar.gz

FROM apko-${TARGETARCH} AS apko-archive
FROM cgr.dev/chainguard/wolfi-base@sha256:0832f44406b8c9adac5783a829e2cae1daa7a7f32f56e61135f13151995385fc AS locked-base
ARG TARGETARCH
USER 0
COPY --from=apko-archive /apko.tar.gz /tmp/
RUN tar xzf /tmp/apko.tar.gz -C /tmp && mv "/tmp/apko_1.5.3_linux_${TARGETARCH}/apko" /usr/bin/apko
WORKDIR /recipes
COPY deploy/wolfi/*.yaml deploy/wolfi/*.lock.json deploy/wolfi/wolfi-signing.rsa.pub deploy/wolfi/unpack-base.sh ./

FROM locked-base AS builder-root
RUN sh unpack-base.sh builder "$TARGETARCH"
FROM locked-base AS runtime-root
RUN sh unpack-base.sh runtime "$TARGETARCH"
FROM scratch AS local-wolfi-builder
COPY --from=builder-root /rootfs/ /
ENV CXX=/usr/lib/llvm-23/bin/clang++
FROM scratch AS local-wolfi-runtime
COPY --from=runtime-root /rootfs/ /

FROM scratch AS codex-amd64
ADD --checksum=sha256:a2342a8f7f68f088be30620ccfe9cb84162c93a6b56177855961cda3ed6be392 https://github.com/openai/codex/releases/download/rust-v0.172.0/codex-x86_64-unknown-linux-musl.tar.gz /codex.tar.gz

FROM scratch AS codex-arm64
ADD --checksum=sha256:0b99526c185a4425fe96a2214fb7b6a6a7f7c1471883b7afbebe97e15e83e79e https://github.com/openai/codex/releases/download/rust-v0.172.0/codex-aarch64-unknown-linux-musl.tar.gz /codex.tar.gz

FROM codex-${TARGETARCH} AS codex-archive

FROM ${ARCHIVE_TOOLS} AS codex-login
USER 0
COPY --from=codex-archive /codex.tar.gz /tmp/codex.tar.gz
ADD --checksum=sha256:d17f227e4df5da1600391338865ce0f3055211760a36688f816941d58232d8dc https://raw.githubusercontent.com/openai/codex/3d86e43b075adeba2193ec5c22ac92f55afd82e6/LICENSE /codex-login/usr/share/doc/codex/LICENSE
ADD --checksum=sha256:9d71575ecfd9a843fc1677b0efb08053c6ba9fd686a0de1a6f5382fd3c220915 https://raw.githubusercontent.com/openai/codex/3d86e43b075adeba2193ec5c22ac92f55afd82e6/NOTICE /codex-login/usr/share/doc/codex/NOTICE
# Upstream ships no notices for the crates the binary links; scripts/native-notices/rust.sh generates them.
COPY deploy/notices/codex/THIRD-PARTY.txt /codex-login/usr/share/doc/codex/THIRD-PARTY
RUN set -eu; mkdir -p /codex-login/usr/local/bin \
    && tar -xzf /tmp/codex.tar.gz -C /tmp \
    && mv /tmp/codex-*-unknown-linux-musl /codex-login/usr/local/bin/codex \
    && chmod 755 /codex-login/usr/local/bin/codex \
    && printf '0.172.0\n' > /codex-login/usr/share/doc/codex/VERSION \
    && chmod 644 /codex-login/usr/share/doc/codex/* \
    && rm /tmp/codex.tar.gz

FROM ${BUILD_TOOLS} AS toolchain
USER 0
ARG ELIXIR_SOURCE_REVISION=4a28692668bef879029291b7ff329a84a1f933bb
ARG BUILD_SCHEDULERS=2
COPY .tool-versions /opt/ixway-toolchain/.tool-versions
COPY scripts/container-toolchain.sh /opt/ixway-toolchain/install.sh
ENV PATH="/opt/elixir/bin:/usr/local/go/bin:${PATH}" \
    LANG=C.UTF-8 \
    ELIXIR_ERL_OPTIONS="+fnu" \
    ERL_FLAGS="+S ${BUILD_SCHEDULERS}:${BUILD_SCHEDULERS}"
RUN sh /opt/ixway-toolchain/install.sh "${ELIXIR_SOURCE_REVISION}"
RUN test "$(go env GOVERSION)" = go1.27.4

FROM toolchain AS builder
ARG TARGETARCH
ARG VERSION
ARG XLA_TARGET=cpu
WORKDIR /app
ENV MIX_ENV=prod IXWAY_VERSION=${VERSION} XLA_TARGET=${XLA_TARGET} \
    EX_CMD_MIDDLEWARE_MODE=compile GOTOOLCHAIN=local
RUN mix local.hex --force && mix local.rebar --force
COPY mix.exs mix.lock ./
RUN mix deps.get --only prod
RUN mkdir config
COPY config/config.exs config/defaults.exs config/prod.exs config/
# ExCmd ships old Go helpers for several platforms. Rebuild the native helper
# from the locked dependency source, and retain only that platform's executable.
RUN mix deps.compile \
    && helper="odu_linux_${TARGETARCH}" \
    && test -x "deps/ex_cmd/priv/$helper" \
    && find deps/ex_cmd/priv -type f -name 'odu*' ! -name "$helper" -delete
COPY priv priv
COPY lib lib
COPY docs/configure docs/configure
COPY sdk/conformance sdk/conformance
COPY sdk/LICENSE sdk/LICENSE
COPY assets assets
COPY rel rel
COPY config/runtime.exs config/
# `mix release` copies priv/ and runtime.exs with their source modes, and the
# release runs as a non-root user. A checkout made under `umask 077` would
# otherwise ship files the service cannot read.
RUN chmod -R a+rX priv \
    && chmod a+r config/runtime.exs \
    && mix assets.setup \
    && mix compile --warnings-as-errors \
    && mix assets.deploy \
    && mix release \
    && mix ixway.release.notices _build/prod/rel/ixway /app/third-party

FROM ${RUNTIME_BASE_IMAGE} AS source
ARG VERSION
ARG REVISION
ARG CREATED
LABEL org.opencontainers.image.title="ixway" \
      org.opencontainers.image.description="High-performance LLM model router" \
      org.opencontainers.image.source="https://github.com/Ixway-Labs/ixway" \
      org.opencontainers.image.licenses="AGPL-3.0-only" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.created="${CREATED}"
WORKDIR /opt/ixway
COPY LICENSE NOTICE /usr/share/doc/ixway/
COPY sdk/LICENSE /usr/share/doc/ixway/sdk/LICENSE
COPY --from=builder /app/third-party /usr/share/doc/ixway/third-party
COPY rel/notices/SHA256SUMS /usr/share/doc/ixway/third-party/SUPPLEMENTS.sha256
# GPL/LGPL base packages: license texts and the written source offer, whose
# package table is generated from this stage's own apk database below.
COPY deploy/notices/base-image /usr/share/doc/ixway/base-image
COPY --from=codex-login /codex-login/ /
# Application and OTP release files are root-owned; only the explicit cache
# and RELEASE_TMP paths need to be writable by the service account.
COPY --from=builder --chown=0:0 /app/_build/prod/rel/ixway .
USER 0
# COPY keeps the build context's file modes, so a checkout made under a
# restrictive umask would ship notices the service account can't read. Set the
# notice trees to root-owned 0644 files in 0755 directories, and make the
# release's dependency files readable, whatever the checkout's modes were.
# Before the package table is appended to SOURCE.md, every base-image notice
# must match its pinned SHA-256, every file a third-party/INDEX row names must
# be present and non-empty, and every maintained supplement (rel/notices) must
# match its pin and be named in INDEX.
RUN cd /usr/share/doc/ixway/base-image \
    && sha256sum -c -s SHA256SUMS \
    && test "$(find . -type f ! -name SHA256SUMS | wc -l)" -eq "$(wc -l < SHA256SUMS)" \
    && cd /usr/share/doc/ixway/third-party \
    && ! awk -F'\t' '!/^#/ && NF && $4 !~ /[^ ]/' INDEX | grep -q . \
    && for f in $(awk -F'\t' '!/^#/ && NF { print $4 }' INDEX | sed 's/ *([^)]*)//g'); do \
         if [ -d "$f" ]; then test -n "$(ls -A "$f")"; else test -s "$f"; fi \
           || { echo "third-party/INDEX names $f, which is missing or empty" >&2; exit 1; }; \
       done \
    && sha256sum -c -s SUPPLEMENTS.sha256 \
    && while read -r sum path; do \
         grep -qE "$(printf '\t')([^$(printf '\t')]* )?$(echo "$path" | sed 's/[.]/[.]/g')( |\$)" INDEX \
           || { echo "third-party/INDEX does not name the supplement $path" >&2; exit 1; }; \
       done < SUPPLEMENTS.sha256 \
    && awk '/^P:/ { n = substr($0, 3) } /^V:/ { v = substr($0, 3) } \
        /^L:/ { l = substr($0, 3) } /^o:/ { o = substr($0, 3) } \
        /^c:/ { c = substr($0, 3) } \
        /^$/ { if (n != "") print n "|" v "|" l "|" o "|" c; n = v = l = o = c = "" } \
        END { if (n != "") print n "|" v "|" l "|" o "|" c }' /lib/apk/db/installed \
    | sort \
    | awk -F'|' '{ printf "| %s | %s | %s | %s | %s | %s |\n", $1, $2, $3, $4, $5, ($3 ~ /GPL/ ? "yes" : "no") }' \
    >> /usr/share/doc/ixway/base-image/SOURCE.md \
    && grep -q '| busybox |' /usr/share/doc/ixway/base-image/SOURCE.md \
    && cd /usr/share/doc/ixway/base-image \
    && for package in $(awk '/^P:/ { print substr($0, 3) }' /lib/apk/db/installed); do \
         texts=$(awk -F'\t' -v p="$package" '$1 == p { print $2 }' LICENSES.tsv); \
         test -n "$(echo $texts)" || { echo "no licence text listed for base package $package" >&2; exit 1; }; \
         for text in $texts; do test -s "$text" || { echo "missing $text for $package" >&2; exit 1; }; done; \
       done \
    && grep -qF 'GNU C Library distribution that have copyright owners other than the Free' glibc-LICENSES.txt \
    && grep -qF '# Detailed copyright and licensing information for libxcrypt' libxcrypt-LICENSING.txt \
    && grep -qF 'FreeSec: libcrypt for NetBSD' libxcrypt-BSD-NOTICES.txt \
    && grep -qF 'Copyright 2013-2018 Alexander Peslyak' libxcrypt-BSD-NOTICES.txt \
    && grep -qF 'Copyright 1994-2010 Peter Tobias, Anthony Towns and Marco' netbase-NOTICE.txt \
    && cd /opt/ixway \
    && find /usr/share/doc/ixway /usr/share/doc/codex -exec chown 0:0 {} + \
    && find /usr/share/doc/ixway /usr/share/doc/codex -type d -exec chmod 0755 {} + \
    && find /usr/share/doc/ixway /usr/share/doc/codex -type f -exec chmod 0644 {} + \
    && chmod -R go+rX,go-w /opt/ixway/lib \
    && mkdir -p /opt/ixway/.cache \
    && chown 65532:65532 /opt/ixway/.cache \
    && chmod 700 /opt/ixway/.cache
USER 65532:65532
# The commit this image was built from, read by the AI bill of materials at
# run time. The bill accepts only a hexadecimal commit hash; the default
# `unknown` (a custom build) reads as absent.
ENV HOME=/opt/ixway \
    IXWAY_SOURCE_REVISION=${REVISION} \
    XDG_CACHE_HOME=/opt/ixway/.cache \
    RELEASE_TMP=/tmp/ixway \
    LANG=C.UTF-8 \
    ELIXIR_ERL_OPTIONS="+fnu" \
    IXWAY_GENERATE_COOKIE=true \
    IXWAY_METRICS_ENABLED=false \
    PHX_SERVER=true
ENTRYPOINT ["/opt/ixway/bin/ixway"]
CMD ["start"]
