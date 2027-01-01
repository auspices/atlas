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

  it 'fetches a page of previews in a fixed number of SQL queries' do
    text = Fabricate(:text, user:)
    8.times do
      child = Fabricate(:collection, user:)
      add(root, child)
      5.times { add(child, text) }
    end
    result = query('contents { entity { ... on Collection { contents(per: 4) { entity { ... on Text { body } } } } } }')
    previews = result.dig('data', 'object', 'contents').map { |row| row.dig('entity', 'contents') }
    expect(previews.map(&:size)).to eq([4] * 8)
    expect(@queries.size).to be <= 5
  end

  it 'keeps pagination, filters, order and empty results separate per collection and alias' do
    empty, first, second = Fabricate.times(3, :collection, user:)
    [empty, first, second].each { |child| add(root, child) }
    text = Fabricate(:text, user:)
    rows = [first, second].map do |parent|
      [add(parent, text, { 'x' => 1 }), add(parent, text), add(parent, text, { 'x' => 1 })]
    end
    result = query(<<~GRAPHQL)
      contents { entity { ... on Collection {
        id
        front: contents(per: 1) { id }
        middle: contents(page: 2, per: 1) { id }
        filtered: contents(metadata: { x: 1 }, entityType: TEXT, sortBy: POSITION_DESC) { id }
        links: contents(entityType: LINK) { id }
      } } }
    GRAPHQL
    entities = result.dig('data', 'object', 'contents').map { |row| row['entity'] }.index_by { |row| row['id'] }
    expect(entities.fetch(empty.id).except('id').values).to all(eq([]))
    [first, second].zip(rows).each do |child, (back, middle, front)|
      expect(entities.fetch(child.id)).to include(
        'front' => [{ 'id' => front.id }],
        'middle' => [{ 'id' => middle.id }],
        'filtered' => [{ 'id' => back.id }, { 'id' => front.id }],
        'links' => []
      )
    end
  end

  it 'batches adjacent items, skips gaps and stops at the collection boundaries' do
    text = Fabricate(:text, user:)
    4.times { add(root, text) }
    add(Fabricate(:collection, user:), text)
    rows = root.contents.reload.to_a
    rows.last.update_column(:position, 10)

    result = query('contents { id next { id } previous { id } }')
    expect(result.dig('data', 'object', 'contents')).to eq(rows.each_with_index.map do |row, index|
      { 'id' => row.id, 'next' => (index < 3 ? { 'id' => rows[index + 1].id } : nil),
        'previous' => (index.positive? ? { 'id' => rows[index - 1].id } : nil) }
    end)
    expect(@queries.size).to be <= 4
  end

  it 'returns fresh contents and neighbors after each edit in a single request' do
    mutation = <<~GRAPHQL
      mutation {
        first: addToCollection(input: { id: "#{root.id}", value: "one" }) {
          collection { contents { id previous { id } } }
        }
        second: addToCollection(input: { id: "#{root.id}", value: "two" }) {
          collection { contents { id previous { id } } }
        }
      }
    GRAPHQL
    token = JsonWebToken.encode(id: user.id)
    post '/graphql', params: { query: mutation }, headers: { 'Authorization' => "Bearer #{token}" }, as: :json
    result = response.parsed_body.fetch('data')
    first = result.dig('first', 'collection', 'contents')
    second = result.dig('second', 'collection', 'contents')
    expect(first.size).to eq(1)
    expect(first.first['previous']).to be_nil
    expect(second.size).to eq(2)
    expect(second.last).to eq('id' => first.first['id'], 'previous' => { 'id' => second.first['id'] })
  end
end
