# gitsalin application image — used by both `web` (Puma) and `worker` (Sidekiq).
# Per PRD/02 §6 and PRD/07 §2: one build, two entrypoints. Includes the git CLI
# and openssh-client because the sync engine shells out to them (PRD/04 §2, PRD/06 §3).
FROM ruby:3.3-slim

ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_WITHOUT=development:test \
    BUNDLE_PATH=/usr/local/bundle

# System deps: build tools for native gems, plus git/ssh for the sync engine
# and curl for container healthchecks.
RUN apt-get update -qq && apt-get install -y --no-install-recommends \
      build-essential \
      git \
      openssh-client \
      curl \
      libyaml-dev \
      pkg-config \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install gems first for layer caching.
COPY Gemfile Gemfile.lock ./
RUN bundle install && rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache

# App code.
COPY . .

# Precompile bootsnap for faster boot (assets precompile is optional for API-ish app).
RUN bundle exec bootsnap precompile app/ lib/ 2>/dev/null || true

# Non-root runtime user; owns the app and the git cache mount point.
RUN useradd --create-home --shell /bin/bash gitsalin \
    && mkdir -p /var/gitsalin/cache /app/tmp /app/log \
    && chown -R gitsalin:gitsalin /app /var/gitsalin
USER gitsalin

EXPOSE 3000

# Default command runs the web server; the worker service overrides this in compose.
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
