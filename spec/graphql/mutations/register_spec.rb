# frozen_string_literal: true

require 'rails_helper'

describe 'Register' do
  let :mutation do
    <<-'GRAPHQL'
      mutation register(
        $secret: String!
        $username: String!
        $password: String!
        $passwordConfirmation: String!
        $email: String!
      ) {
        register(
          input: {
            secret: $secret
            username: $username
            password: $password
            passwordConfirmation: $passwordConfirmation
            email: $email
          }
        ) {
          jwt
          user {
            id
            slug
          }
        }
      }
    GRAPHQL
  end

  let :response do
    execute mutation, variables: variables
  end

  let :variables do
    {
      secret: 'secret',
      username: 'test',
      password: 'foobar',
      passwordConfirmation: 'foobar',
      email: 'test@example.com'
    }
  end

  describe 'valid input' do
    it 'registers the user' do
      expect { response['data']['register'] }.to change { User.count }.by(1)
      user = User.last
      expect(user.username).to eq('test')
      expect(user.email).to eq('test@example.com')
      expect(JsonWebToken.decode(response['data']['register']['jwt'])[:id]).to eq(user.id)
    end
  end

  describe 'invalid input' do
    it 'requires the registration secret' do
      variables[:secret] = 'incorrect'
      expect { response }.not_to change(User, :count)
      expect(response.dig('errors', 0, 'extensions', 'code')).to eq('UNAUTHORIZED')
    end
  end
end
