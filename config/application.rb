# frozen_string_literal: true

require_relative 'boot'

require 'rails/all'

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Atlas
  class Application < Rails::Application
    config.load_defaults 8.1

    # Atlas uses its own image resizing proxy.
    config.active_storage.variant_processor = :disabled

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    config.generators do |generate|
      generate.stylesheets false
      generate.javascripts false
      generate.helpers false
    end

    config.middleware.insert_before 0, Rack::Cors do
      allow do
        origins '*'
        resource '/graphql', headers: :any, methods: %i[options get put post]
        resource '/graph', headers: :any, methods: %i[options get put post]
        resource '/graph/*', headers: :any, methods: %i[options get put post]
      end
    end

    config.middleware.use BatchLoader::Middleware

    config.action_mailer.deliver_later_queue_name = :mailers
    config.action_mailer.perform_deliveries = true

    config.time_zone = 'UTC'
  end
end
