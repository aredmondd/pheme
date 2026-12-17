# NBA Catchup daily job. Built on olympus by deploy.sh, run by the nba-catchup timer
# through `docker compose run --rm job` (see deploy/compose.yaml).
FROM node:22-slim

WORKDIR /app

# Dependencies first, so code-only changes reuse this cached layer.
# devDependencies are needed at runtime: tsx and the Tailwind CLI run the build.
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY . .

# The image's built-in unprivileged user (uid 1000). /srv/nba-catchup/{data,www} are owned by it.
USER node

CMD ["sh", "docker/publish.sh"]
