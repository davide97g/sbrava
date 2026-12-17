FROM node:24.22.3-alpine
WORKDIR /app
ENV NODE_ENV=production PORT=8787
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund && npm cache clean --force
COPY src ./src
USER node
EXPOSE 8787
# 127.0.0.1, not localhost: busybox wget tries ::1 first (homelab trap).
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s CMD wget -qO- http://127.0.0.1:8787/health || exit 1
CMD ["node", "src/index.ts"]
