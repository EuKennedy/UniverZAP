require 'rails_helper'

RSpec.describe Messages::ReactionService do
  let(:account) { create(:account) }
  let(:message) { create(:message, account: account) }
  let(:agent) { create(:user, account: account, name: 'Bruna') }

  def react(emoji, from: described_class::TEAM, **options)
    described_class.new(message: message, emoji: emoji, from: from, **options).perform
    message.reload.content_attributes['reactions']
  end

  it 'stores who reacted with what on the message' do
    expect(react('❤️', user: agent)).to contain_exactly(include('emoji' => '❤️', 'from' => 'team', 'name' => 'Bruna', 'user_id' => agent.id))
  end

  # The business number holds one reaction per message, like on the phone.
  it 'swaps the team reaction instead of stacking a second one' do
    react('❤️', user: agent)

    expect(react('👍', user: create(:user, account: account))).to contain_exactly(include('emoji' => '👍', 'from' => 'team'))
  end

  it 'keeps the customer reaction next to ours' do
    react('❤️', from: described_class::CONTACT)

    expect(react('🙏').pluck('from')).to contain_exactly('contact', 'team')
  end

  it 'takes the reaction back with an empty emoji' do
    react('❤️')

    expect(react('')).to eq([])
  end

  it 'keeps the other content attributes' do
    message.update!(content_attributes: { external_created_at: 1_700_000_000 })
    react('❤️')

    expect(message.reload.content_attributes['external_created_at']).to eq(1_700_000_000)
  end

  it 'tells the open screens without sending a message update to webhooks' do
    allow(Rails.configuration.dispatcher).to receive(:dispatch)
    react('❤️')

    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(Events::Types::MESSAGE_REACTED, any_args)
    expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::MESSAGE_UPDATED, any_args)
  end
end
