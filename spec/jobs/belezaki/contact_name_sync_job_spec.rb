require 'rails_helper'

RSpec.describe Belezaki::ContactNameSyncJob do
  it 'runs the name sync for the account' do
    account = create(:account)
    service = instance_double(Belezaki::ContactNameSyncService, perform: nil)
    allow(Belezaki::ContactNameSyncService).to receive(:new).with(account: account).and_return(service)

    described_class.perform_now(account.id)

    expect(service).to have_received(:perform)
  end
end
