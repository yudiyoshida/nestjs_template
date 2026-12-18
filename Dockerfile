ARG NODE_VERSION=24

# ---- base: runtime shared by every stage ------------------------------------
FROM node:${NODE_VERSION}-alpine AS base

WORKDIR /app

# dumb-init runs as PID 1 and forwards signals, so containers stop right away
RUN apk add --no-cache dumb-init

ENTRYPOINT ["dumb-init", "--"]
EXPOSE 3000

# ---- deps: all dependencies (dev + prod) ------------------------------------
FROM base AS deps

COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --no-audit --no-fund

# ---- development: hot reload ------------------------------------------------
# docker-compose.dev.yml bind-mounts the source folders over the copies below
FROM deps AS development

ENV NODE_ENV=development

COPY . .

CMD ["npm", "run", "start:dev"]

# ---- build: compile TypeScript ----------------------------------------------
FROM deps AS build

COPY . .
RUN npm run build

# ---- prod-deps: production dependencies only --------------------------------
FROM base AS prod-deps

COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --omit=dev --no-audit --no-fund

# ---- production (default target) --------------------------------------------
FROM base AS production

ENV NODE_ENV=production

COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
# Node needs package.json at runtime: "type": "module" makes dist/ load as ESM
COPY package.json ./

USER node

CMD ["node", "dist/main.js"]
