require 'rails_helper'

RSpec.describe WahaReaction do
  let(:account) { create(:account) }
  let(:channel) { create(:channel_api, account: account, additional_attributes: { source: 'waha' }) }
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
  let!(:target) do
    create(:message, account: account, inbox: channel.inbox, conversation: conversation, message_type: :outgoing, content: 'Até amanhã!')
  end

  # What the WAHA Chatwoot app posts for a reaction typed on the phone.
  def deliver(content, type: :incoming, reply_to: target.id)
    create(:message, account: account, inbox: channel.inbox, conversation: conversation, message_type: type, content: content,
                     content_attributes: { in_reply_to: reply_to })
  end

  it 'puts the customer reaction on the message it reacts to' do
    deliver('*Reagiu com* ❤️')

    expect(target.reload.content_attributes['reactions']).to contain_exactly(include('emoji' => '❤️', 'from' => 'contact'))
  end

  it 'keeps the reaction out of the chat as a hidden activity' do
    row = deliver('*Reagiu com* ❤️')

    expect(row).to be_activity
    expect(row).to be_reaction
  end

  # The 74 conversations that sat in "Aguardando" over a heart.
  it 'does not hand the turn to the customer nor reopen the conversation' do
    conversation.update_columns(awaiting_reply: false) # rubocop:disable Rails/SkipsModelValidations
    conversation.resolved!
    deliver('*Reagiu com* 👍')

    expect(conversation.reload).to be_resolved
    expect(conversation.awaiting_reply).to be(false)
  end

  it 'does not trigger bots, automations or webhooks' do
    allow(Rails.configuration.dispatcher).to receive(:dispatch)
    deliver('*Reagiu com* ❤️')

    expect(Rails.configuration.dispatcher).not_to have_received(:dispatch).with(Events::Types::MESSAGE_CREATED, any_args)
    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(Events::Types::MESSAGE_REACTED, any_args)
  end

  it 'takes the reaction away when it is removed on the phone' do
    deliver('*Reagiu com* ❤️')
    deliver('*Reação removida*')

    expect(target.reload.content_attributes['reactions']).to eq([])
  end

  it 'reads our own reaction sent from the phone as the team one' do
    deliver("*📱 Enviado do WhatsApp*\n\n*Reagiu com* 🙏🏻", type: :outgoing)

    expect(target.reload.content_attributes['reactions']).to contain_exactly(include('emoji' => '🙏🏻', 'from' => 'team'))
  end

  it 'keeps one reaction per group participant' do
    deliver("👥 *Marcela 🌸 (886@lid)*\n\n*Reagiu com* ❤️")
    deliver("👥 *Joana (997@lid)*\n\n*Reagiu com* 😂")
    deliver("👥 *Marcela 🌸 (886@lid)*\n\n*Reagiu com* 👍")

    reactions = target.reload.content_attributes['reactions']
    expect(reactions.map { |r| [r['key'], r['name'], r['emoji']] }).to contain_exactly(%w[997@lid Joana 😂], ['886@lid', 'Marcela 🌸', '👍'])
  end

  it 'leaves an ordinary reply alone' do
    row = deliver('Reagiu com carinho, obrigada!')

    expect(row).to be_incoming
    expect(target.reload.content_attributes['reactions']).to be_nil
  end

  it 'only reads the bridge format on WAHA inboxes' do
    other = create(:channel_api, account: account)
    other_conversation = create(:conversation, account: account, inbox: other.inbox)
    row = create(:message, account: account, inbox: other.inbox, conversation: other_conversation, content: '*Reagiu com* ❤️',
                           content_attributes: { in_reply_to: target.id })

    expect(row).to be_incoming
  end
end
