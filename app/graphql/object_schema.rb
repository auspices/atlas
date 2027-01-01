# frozen_string_literal: true

class ObjectSchema < GraphQL::Schema
  trace_with(GraphQL::Tracing::NewRelicTrace, set_transaction_name: true) if Rails.env.production?

  query Types::ObjectQueryType
  use BatchLoader::GraphQL

  # Prevent overly complex queries
  complexity_cost_calculation_mode :future
  max_complexity 300
  # Prevent deeply nested queries
  max_depth 15

  rescue_from ActiveRecord::RecordNotFound do |exception|
    Errors::NotFoundError.new(exception.message)
  end

  rescue_from ActiveRecord::RecordInvalid do |exception|
    Errors::InvalidRecordError.new(exception.record.errors.full_messages.join('; '))
  end
end
