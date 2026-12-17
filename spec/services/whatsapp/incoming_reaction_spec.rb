require 'rails_helper'

# Reactions from the official number (Cloud API webhooks).
describe Whatsapp::IncomingMessageWhatsappCloudService do
  let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false) }
  let(:conversation) { create(:conversation, account: channel.account, inbox: channel.inbox) }
  let!(:target) { create(:message, account: channel.account, inbox: channel.inbox, conversation: conversation, source_id: 'wamid.OURS') }

  def webhook(reaction)
    {
      phone_number: channel.phone_number,
      object: 'whatsapp_business_account',
      entry: [{ changes: [{ value: {
        contacts: [{ profile: { name: 'Ana' }, wa_id: '5533999990000' }],
        messages: [{ from: '5533999990000', id: 'wamid.REACTION', timestamp: '1797460995', type: 'reaction', reaction: reaction }]
      } }] }]
    }.with_indifferent_access
  end

  it 'puts the reaction on the message it reacts to without creating a message' do
    expect do
      described_class.new(inbox: channel.inbox, params: webhook(message_id: 'wamid.OURS', emoji: '❤️')).perform
    end.not_to change(Message, :count)

    expect(target.reload.content_attributes['reactions']).to contain_exactly(include('emoji' => '❤️', 'from' => 'contact'))
  end

  # Meta sends the reaction without an emoji when the customer takes it back.
  it 'takes the reaction away when it is removed' do
    described_class.new(inbox: channel.inbox, params: webhook(message_id: 'wamid.OURS', emoji: '❤️')).perform
    described_class.new(inbox: channel.inbox, params: webhook(message_id: 'wamid.OURS')).perform

    expect(target.reload.content_attributes['reactions']).to eq([])
  end

  it 'ignores a reaction to a message we do not have' do
    expect do
      described_class.new(inbox: channel.inbox, params: webhook(message_id: 'wamid.UNKNOWN', emoji: '❤️')).perform
    end.not_to change(Message, :count)
  end
end
