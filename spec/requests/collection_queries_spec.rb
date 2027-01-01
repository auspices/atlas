# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Published collection queries', type: :request do
  let(:user) { Fabricate(:user) }
  let(:root) { Fabricate(:collection, user:, key: SecureRandom.uuid, title: 'Atlas', slug: 'atlas') }

  def query(fields)
    key = root.key
    @queries = []
    listener = lambda do |*args|
      event = args.last
      @queries << event[:sql] if event[:name] != 'SCHEMA' && !event[:cached] && event[:sql].include?('SELECT')
    end
    ActiveSupport::Notifications.subscribed(listener, 'sql.active_record') do
      post "/graph/#{key}", params: { query: "{ object { #{fields} } }" }, as: :json
    end
    expect(response).to have_http_status(:ok)
    response.parsed_body
  end

  def add(parent, entity, metadata = {})
    parent.contents.create!(user:, entity:, metadata:)
  end

  it 'resolves the shared homepage by slug without traversing its descendants' do
    add(root, Fabricate(:collection, user:))
    result = query('collection(id: "atlas") { id }')
    expect(result.dig('data', 'object', 'collection', 'id')).to eq(root.id)
    expect(@queries.size).to eq(1)
  end

  it 'allows nested IDs and slugs but rejects an outside parent of the same child' do
    child, leaf, outside = Fabricate.times(3, :collection, user:)
    add(root, child)
    add(child, leaf)
    add(outside, leaf)
    add(leaf, child)
    result = query(<<~GRAPHQL)
      byId: collection(id: "#{leaf.id}") { id }
      bySlug: collection(id: "#{leaf.slug}") { id }
      self: collection(id: "#{root.id}") { id }
    GRAPHQL
    expect(result.dig('data', 'object')).to eq(
      'byId' => { 'id' => leaf.id }, 'bySlug' => { 'id' => leaf.id }, 'self' => { 'id' => root.id }
    )
    rejected = query(%(collection(id: "#{outside.id}") { id }))
    expect(rejected.dig('errors', 0, 'extensions', 'code')).to eq('NOT_FOUND')
  end
end
