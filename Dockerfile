# Build stage
FROM golang:1.16-alpine AS builder

# Install build dependencies
RUN apk --update upgrade \
    && apk --no-cache --no-progress add git mercurial bash gcc musl-dev curl tar ca-certificates tzdata \
    && update-ca-certificates \
    && rm -rf /var/cache/apk/*

# Install go-bindata (needed for generate step)
RUN mkdir -p /usr/local/bin \
    && curl -fsSL -o /usr/local/bin/go-bindata https://github.com/containous/go-bindata/releases/download/v1.0.0/go-bindata \
    && chmod +x /usr/local/bin/go-bindata

# Set working directory
WORKDIR /go/src/github.com/traefik/traefik

# Copy go mod files first for better caching
COPY go.mod go.sum ./

# Download dependencies
RUN GO111MODULE=on GOPROXY=https://proxy.golang.org go mod download

# Copy the rest of the source code
COPY . .

# Generate code (runs go generate)
RUN go generate

# Build the binary
ARG VERSION
ARG CODENAME=cheddar
ARG DATE

RUN if [ -z "$VERSION" ]; then VERSION=$(git rev-parse HEAD 2>/dev/null || echo "dev"); fi \
    && if [ -z "$DATE" ]; then DATE=$(date -u '+%Y-%m-%d_%I:%M:%S%p'); fi \
    && CGO_ENABLED=0 GOGC=off go build -ldflags "-s -w \
        -X github.com/traefik/traefik/version.Version=$VERSION \
        -X github.com/traefik/traefik/version.Codename=$CODENAME \
        -X github.com/traefik/traefik/version.BuildDate=$DATE" \
        -a -installsuffix nocgo -o dist/traefik ./cmd/traefik

# Final stage - minimal runtime image
FROM scratch

# Copy CA certificates from builder
COPY --from=builder /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/

# Copy the binary from builder
COPY --from=builder /go/src/github.com/traefik/traefik/dist/traefik /

EXPOSE 80
VOLUME ["/tmp"]
ENTRYPOINT ["/traefik"]
