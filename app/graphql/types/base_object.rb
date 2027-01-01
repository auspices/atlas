# frozen_string_literal: true

module Types
  class BaseObject < GraphQL::Schema::Object
    def current_user
      context[:current_user].tap do |user|
        raise(Errors::UnauthorizedError, 'login to continue') if user.nil? || !user.persisted?
      end
    end
  end
end
