require 'rails_helper'

RSpec.describe 'Message reactions API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:channel) { create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false) }
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
  let(:message) { create(:message, account: account, inbox: channel.inbox, conversation: conversation, source_id: 'wamid.ABC') }
  let(:path) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/messages/#{message.id}/react" }

  before { create(:inbox_member, inbox: channel.inbox, user: agent) }

  it 'returns unauthorized without a session' do
    post path, params: { emoji: '❤️' }, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'reacts and answers with the message carrying the reaction' do
    stub_request(:post, "https://graph.facebook.com/v13.0/#{channel.provider_config['phone_number_id']}/messages")
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: { messages: [{ id: 'wamid.R' }] }.to_json)

    post path, params: { emoji: '❤️' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.dig('content_attributes', 'reactions', 0, 'emoji')).to eq('❤️')
  end

  it 'explains why when it cannot react' do
    message.update!(private: true)

    post path, params: { emoji: '❤️' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq(I18n.t('errors.messages.reactions.not_allowed'))
  end
end
