# Base stage shared by development and production
FROM node:20-alpine AS base

WORKDIR /app

COPY package*.json ./

# Development stage
FROM base AS development

ENV NODE_ENV=development

RUN npm ci

COPY . .

RUN mkdir -p logs

EXPOSE 3000

CMD ["npm", "run", "dev"]

# Production stage
FROM base AS production

ENV NODE_ENV=production

RUN npm ci --omit=dev && npm cache clean --force

COPY src ./src
COPY drizzle ./drizzle
COPY drizzle.config.js ./

RUN mkdir -p logs && chown -R node:node /app

USER node

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://localhost:' + (process.env.PORT || 3000) + '/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

CMD ["npm", "start"]
