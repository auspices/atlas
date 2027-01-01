# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Collection editing' do
  let(:owner) { Fabricate(:user) }
  let(:collection) { Fabricate(:collection, user: owner) }
  let!(:content) { collection.contents.create!(user: owner, entity: Fabricate(:text, user: owner)) }

  { removeFromCollection: '', repositionCollectionContent: ', action: MOVE_TO_TOP' }.each do |field, args|
    describe field.to_s do
      let(:query) do
        <<~GRAPHQL
          mutation { #{field}(input: { contentId: "#{content.id}"#{args} }) { content { id } } }
        GRAPHQL
      end

      it 'requires login' do
        result = execute(query)
        expect(result.dig('errors', 0, 'extensions', 'code')).to eq('UNAUTHORIZED')
      end

      it 'rejects a different user' do
        result = execute(query, current_user: Fabricate(:user))
        expect(result.dig('errors', 0, 'extensions', 'code')).to eq('NOT_FOUND')
        expect(collection.contents.reload).to include(content)
      end

      it 'lets the owner edit their content' do
        result = execute(query, current_user: owner)
        expect(result.dig('data', field.to_s, 'content', 'id')).to eq(content.id)
      end
    end
  end
end
