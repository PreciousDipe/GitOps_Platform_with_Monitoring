FROM node:24.24.0-alpine3.24 AS deps
WORKDIR /app
COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund

FROM node:24.24.0-alpine3.24
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx /opt/yarn* /usr/local/bin/yarn /usr/local/bin/yarnpkg
WORKDIR /app
ENV NODE_ENV=production \
    NODE_OPTIONS="--require @opentelemetry/auto-instrumentations-node/register"
COPY --from=deps /app/node_modules ./node_modules
COPY package.json server.js telemetry.js ./
COPY public ./public
USER 10001:10001
EXPOSE 8080
CMD ["node", "server.js"]
