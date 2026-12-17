require 'rails_helper'

RSpec.describe Broadcasts::RetryService do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:broadcast) { create(:broadcast, account: account, status: :paused) }

  def recipient_with(error)
    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                               status: :failed, content_attributes: { external_error: error })
    create(:broadcast_recipient, broadcast: broadcast, contact: create(:contact, account: account), status: :sent,
                                 sent_at: 1.hour.ago, message: message)
  end

  # Meta refused it over the account's payment method: with the card fixed it goes out.
  it 'puts back in line who failed over the Meta account payment' do
    payment = recipient_with('131042: Business eligibility payment issue')

    expect(described_class.new(broadcast).perform).to eq(1)
    expect(payment.reload).to have_attributes(status: 'pending', sent_at: nil, message_id: nil)
  end

  it 'leaves a number without WhatsApp as a failure' do
    undeliverable = recipient_with('131026: Message undeliverable')

    expect(described_class.new(broadcast).perform).to eq(0)
    expect(undeliverable.reload.status).to eq('sent')
  end

  it 'counts who can be sent again for the report' do
    recipient_with('131042: Business eligibility payment issue')
    recipient_with('131026: Message undeliverable')

    expect(described_class.retryable(broadcast).count).to eq(1)
  end
end
