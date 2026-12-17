require 'rails_helper'

# Who a re-run (a copy made with "Duplicar") leaves out.
RSpec.describe Broadcasts::AudienceResolver do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:template) { { 'template' => { 'name' => 'credito_carteira', 'language' => 'pt_BR' } } }
  let(:contacts) { create_list(:contact, 4, account: account).each_with_index { |c, i| c.update!(phone_number: "+553190000000#{i}") } }
  let(:source) { create(:broadcast, account: account, message: template) }
  let(:copy) do
    create(:broadcast, account: account, message: template, cold_contacts_confirmed_at: Time.current,
                       audience: { 'contact_ids' => contacts.map(&:id), 'skip_received_from' => [source.id] })
  end

  def got(broadcast, contact, status: :delivered, error: nil)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, status: status,
                               content_attributes: error ? { external_error: error } : {})
    create(:broadcast_recipient, broadcast: broadcast, contact: contact, status: :sent, sent_at: 1.day.ago, message: message)
  end

  it 'leaves out who got the source, the same template elsewhere and numbers without WhatsApp' do
    got(source, contacts[0])
    got(create(:broadcast, account: account, message: template), contacts[1])
    got(source, contacts[2], status: :failed, error: '131026: Message undeliverable')
    got(source, contacts[3], status: :failed, error: '131042: Business eligibility payment issue')

    expect(described_class.new(copy).already_reached_ids).to contain_exactly(contacts[0].id, contacts[1].id, contacts[2].id)
  end

  it 'leaves nobody out of a campaign that is not a copy' do
    got(source, contacts[0])
    copy.update!(audience: { 'contact_ids' => contacts.map(&:id) })

    expect(described_class.new(copy).already_reached_ids).to be_empty
  end
end
