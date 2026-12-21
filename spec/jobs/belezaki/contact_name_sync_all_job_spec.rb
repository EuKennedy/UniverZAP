require 'rails_helper'

RSpec.describe Belezaki::ContactNameSyncAllJob do
  it 'queues one name sync per account with the belezaki app connected' do
    linked = create(:integrations_hook, :belezaki).account
    create(:integrations_hook, :belezaki).update!(status: 'disabled')
    create(:account)

    expect { described_class.perform_now }.to have_enqueued_job(Belezaki::ContactNameSyncJob).with(linked.id).exactly(:once)
  end
end
