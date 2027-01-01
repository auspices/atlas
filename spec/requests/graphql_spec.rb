# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'GraphQL API', type: :request do
  let(:user) { Fabricate(:user) }

  it 'rejects malformed sharing keys even when unpublished collections exist' do
    Fabricate(:collection)
    post '/graph/invalid', params: { query: '{ object { id } }' }, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'limits reverse links to the published graph, including the shared root' do
    root = Fabricate(:collection, user:, key: SecureRandom.uuid)
    child = Fabricate(:collection, user:)
    private_parent = Fabricate(:collection, user:)
    root.contents.create!(user:, entity: child)
    private_parent.contents.create!(user:, entity: child)
    private_parent.contents.create!(user:, entity: root)

    query = <<~GRAPHQL
      { object { within { id } collection(id: "#{child.id}") { within { id } } } }
    GRAPHQL
    post "/graph/#{root.key}", params: { query: }, as: :json
    expect(response.parsed_body.dig('data', 'object')).to eq(
      'within' => [], 'collection' => { 'within' => [{ 'id' => root.id }] }
    )
  end
end
