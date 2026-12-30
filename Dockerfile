# syntax=docker/dockerfile:1.19

# Local plugins. Build with the folder holding the plugin checkouts as the
# "plugins" context, which replaces this empty stage:
#   docker build --build-context plugins=.. .
# Without it, the image builds but plugins with a "../plugins/<name>" source are missing.
FROM scratch AS plugins

FROM node:24-slim
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /usr/src/app

COPY package*.json ./
RUN npm install --legacy-peer-deps

# "../plugins/<name>" in the config resolves from /usr/src/app to /usr/src/plugins/<name>.
# Host node_modules are left out (they may be macOS builds); the plugins ship a built dist/.
# The site checkout itself (quartz/) is left out too.
COPY --from=plugins --exclude=**/node_modules --exclude=**/.git --exclude=quartz . /usr/src/plugins/

COPY . .
RUN npx quartz plugin install --from-config

# Fail here, not at serve time, when a "../plugins/<name>" plugin is missing.
RUN grep -hv '^[[:space:]]*#' quartz.config*.yaml | grep -oE '\.\./plugins/[^"'\'' #]+' | sort -u \
    | while read -r p; do \
        name=$(basename "$p"); \
        [ -d "$p" ] || { echo "Local plugin $p is missing: build with --build-context plugins=.." >&2; exit 1; }; \
        [ -e ".quartz/plugins/$name" ] || { echo "Plugin $name did not install: .quartz/plugins/$name -> $(readlink ".quartz/plugins/$name")" >&2; exit 1; }; \
        echo "Local plugin $name: $(readlink -f ".quartz/plugins/$name")"; \
      done

EXPOSE 8080 3001
CMD ["npx", "quartz", "build", "--serve"]
