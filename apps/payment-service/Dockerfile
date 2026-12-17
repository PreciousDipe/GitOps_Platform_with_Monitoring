FROM ruby:3.4.13-slim AS deps
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY Gemfile ./
RUN bundle install --jobs 4

FROM ruby:3.4.13-slim
ENV RACK_ENV=production
COPY --from=deps /usr/local/bundle /usr/local/bundle
WORKDIR /app
COPY app.rb config.ru ./
USER 10001:10001
EXPOSE 8085
CMD ["ruby", "app.rb"]
