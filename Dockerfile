FROM ruby:4.0.1-slim AS base
WORKDIR /rails
ENV BUNDLE_DEPLOYMENT=1 BUNDLE_PATH=/usr/local/bundle
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y libpq5 && \
    rm -rf /var/lib/apt/lists/*

FROM base AS build
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential libpq-dev libyaml-dev pkg-config
COPY Gemfile Gemfile.lock ./
RUN bundle install && rm -rf /usr/local/bundle/ruby/*/cache

FROM base
RUN useradd --create-home rails && chown rails:rails /rails
COPY --from=build /usr/local/bundle /usr/local/bundle
COPY --chown=rails:rails Gemfile Gemfile.lock Rakefile config.ru ./
COPY --chown=rails:rails app/ app/
COPY --chown=rails:rails config/ config/
COPY --chown=rails:rails db/ db/
COPY --chown=rails:rails bin/ bin/
USER rails
EXPOSE 3000
CMD ["sh", "-c", "ruby bin/rails db:prepare && exec ruby bin/rails server -b 0.0.0.0 -p 3000 -P /tmp/rails.pid"]
