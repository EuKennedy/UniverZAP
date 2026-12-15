# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Broadcasts::MetaMessagingLimit do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false,
                              provider_config: { 'api_key' => 'k', 'phone_number_id' => 'p', 'business_account_id' => 'waba-1' })
  end
  let(:url) { %r{graph\.facebook\.com/v[\d.]+/waba-1} }

  before { Rails.cache.delete('broadcasts:meta_messaging_limit:waba-1') }

  def reply(tier)
    stub_request(:get, url).to_return(status: 200, headers: { 'Content-Type' => 'application/json' },
                                      body: { whatsapp_business_manager_messaging_limit: tier, id: 'waba-1' }.to_json)
  end

  it 'usa o limite que a conta tem na Meta' do
    reply('TIER_2K')

    expect(described_class.new(channel.inbox).daily_limit).to eq(2_000)
  end

  it 'conta sem limite diário vira nil' do
    reply('TIER_UNLIMITED')

    expect(described_class.new(channel.inbox).daily_limit).to be_nil
  end

  it 'sem resposta da Meta segue no menor limite e pergunta de novo na próxima vez' do
    stub_request(:get, url).to_return(status: 500, body: '{}')

    expect(described_class.new(channel.inbox).daily_limit).to eq(250)

    reply('TIER_10K')
    expect(described_class.new(channel.inbox).daily_limit).to eq(10_000)
  end
end
