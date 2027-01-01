# frozen_string_literal: true

module Types
  class QueryType < Types::BaseObject
    field :me, Types::UserType, null: false, description: 'The logged in current user'

    def me
      current_user
    end
  end
end
