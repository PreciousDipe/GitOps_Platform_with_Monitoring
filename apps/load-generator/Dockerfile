FROM node:24.24.0-alpine3.24
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx /opt/yarn* /usr/local/bin/yarn /usr/local/bin/yarnpkg
WORKDIR /app
ENV NODE_ENV=production
COPY package.json loadgen.js ./
USER 10001:10001
CMD ["node", "loadgen.js"]
