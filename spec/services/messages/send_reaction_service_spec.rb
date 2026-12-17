require 'rails_helper'

RSpec.describe Messages::SendReactionService do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, name: 'Bruna') }

  def reactions(message)
    message.reload.content_attributes['reactions']
  end

  describe 'official WhatsApp (Cloud API)' do
    let(:channel) { create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false) }
    let(:contact_inbox) do
      create(:contact_inbox, inbox: channel.inbox, contact: create(:contact, account: account), source_id: '5533999990000')
    end
    let(:conversation) { create(:conversation, account: account, inbox: channel.inbox, contact_inbox: contact_inbox, contact: contact_inbox.contact) }
    let(:message) { create(:message, account: account, inbox: channel.inbox, conversation: conversation, source_id: 'wamid.ABC') }
    let(:endpoint) { 'https://graph.facebook.com/v13.0/random_id/messages' }

    it 'sends the reaction to the message on WhatsApp and shows it' do
      stub_request(:post, endpoint)
        .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: { messages: [{ id: 'wamid.R' }] }.to_json)

      described_class.new(message: message, emoji: '❤️', user: agent).perform

      expect(a_request(:post, endpoint).with(body: hash_including('type' => 'reaction', 'to' => '5533999990000',
                                                                 'reaction' => { 'message_id' => 'wamid.ABC', 'emoji' => '❤️' })))
        .to have_been_made
      expect(reactions(message)).to contain_exactly(include('emoji' => '❤️', 'from' => 'team', 'name' => 'Bruna'))
    end

    it 'shows nothing when WhatsApp refuses it' do
      stub_request(:post, endpoint).to_return(status: 400, headers: { 'Content-Type' => 'application/json' },
                                              body: { error: { message: 'Re-engagement message' } }.to_json)

      expect { described_class.new(message: message, emoji: '❤️', user: agent).perform }.to raise_error(described_class::Error)
      expect(reactions(message)).to be_nil
    end
  end

  describe 'WAHA bridge' do
    let(:channel) { create(:channel_api, account: account, additional_attributes: { source: 'waha', session_name: 'loja' }) }
    let(:contact) { create(:contact, account: account, custom_attributes: { waha_whatsapp_chat_id: '5533999990000@c.us' }) }
    let(:conversation) { create(:conversation, account: account, inbox: channel.inbox, contact: contact) }
    let(:message) { create(:message, account: account, inbox: channel.inbox, conversation: conversation, content: 'Quero agendar *amanhã*') }
    let(:json) { { 'Content-Type' => 'application/json' } }
    let(:chat) { %r{https://waha.test/api/loja/chats/5533999990000@c.us/messages\?.*filter.fromMe=false} }

    around { |example| with_modified_env(WAHA_BASE_URL: 'https://waha.test', WAHA_API_KEY: 'k') { example.run } }

    before { stub_request(:put, 'https://waha.test/api/reaction').to_return(status: 201, headers: json, body: '{}') }

    # The bridge keeps the Chatwoot <-> WhatsApp ids in its own database; the
    # message is found in the chat by side, time and text.
    it 'finds the message in the chat and reacts to it' do
      at = message.created_at.to_i
      stub_request(:get, chat).to_return(status: 200, headers: json, body: [
        { id: 'false_5533999990000@c.us_NEAR', timestamp: at + 1, body: 'Outra coisa' },
        { id: 'false_5533999990000@c.us_SAME', timestamp: at + 4, body: 'Quero agendar amanhã' }
      ].to_json)

      described_class.new(message: message, emoji: '👍', user: agent).perform

      expect(a_request(:put, 'https://waha.test/api/reaction')
        .with(body: { session: 'loja', messageId: 'false_5533999990000@c.us_SAME', reaction: '👍' }.to_json)).to have_been_made
      expect(reactions(message)).to contain_exactly(include('emoji' => '👍', 'from' => 'team'))
    end

    it 'uses the id we already have for what we sent through WAHA' do
      message.update!(source_id: 'true_5533999990000@c.us_OURS', message_type: :outgoing)

      described_class.new(message: message, emoji: '', user: agent).perform

      expect(a_request(:put, 'https://waha.test/api/reaction')
        .with(body: { session: 'loja', messageId: 'true_5533999990000@c.us_OURS', reaction: '' }.to_json)).to have_been_made
    end

    it 'refuses when the message is not in the chat' do
      stub_request(:get, chat).to_return(status: 200, headers: json, body: '[]')

      expect { described_class.new(message: message, emoji: '👍', user: agent).perform }
        .to raise_error(described_class::Error, I18n.t('errors.messages.reactions.not_found'))
    end
  end

  it 'refuses a private note' do
    note = create(:message, account: account, private: true, message_type: :outgoing)

    expect { described_class.new(message: note, emoji: '👍', user: agent).perform }
      .to raise_error(described_class::Error, I18n.t('errors.messages.reactions.not_allowed'))
  end

  it 'refuses text that is not a single emoji' do
    message = create(:message, account: account)

    expect { described_class.new(message: message, emoji: 'oi', user: agent).perform }.to raise_error(described_class::Error)
  end
end
