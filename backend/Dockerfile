FROM node:26.15.0-alpine AS builder
WORKDIR /app
COPY package.json ./
RUN npm install
COPY . .
RUN npm run build

FROM node:26.15.0-alpine AS runner
# Security updates for the Alpine base (node image is often behind)
RUN apk upgrade --no-cache
WORKDIR /app
ENV NODE_ENV=production
COPY --from=builder /app/package.json ./
COPY --from=builder /app/node_modules ./node_modules
COPY --from=builder /app/dist ./dist
RUN npm prune --omit=dev
USER node
EXPOSE 4100
CMD ["node", "dist/server.js"]
