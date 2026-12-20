FROM --platform=$BUILDPLATFORM dart:stable AS build
ARG APP_VERSION=unknown
ARG TARGETARCH

WORKDIR /app

COPY pubspec.* ./
RUN dart pub get

COPY . .
RUN dart pub get --offline

# Cross-compile natively on the build platform for the target architecture
RUN case "${TARGETARCH}" in \
      amd64) DART_ARCH=x64 ;; \
      arm64) DART_ARCH=arm64 ;; \
      arm)   DART_ARCH=arm ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac \
 && dart compile exe \
      --target-os=linux --target-arch=${DART_ARCH} \
      -DAPP_VERSION=${APP_VERSION} \
      src/leaf_2_mqtt.dart -o src/leaf_2_mqtt

# Runtime libraries (libc, certificates, ...) for the target platform
FROM dart:stable AS runtime

FROM scratch
COPY --from=runtime /runtime/ /
COPY --from=build /app/src/leaf_2_mqtt /app/bin/

CMD ["/app/bin/leaf_2_mqtt"]
