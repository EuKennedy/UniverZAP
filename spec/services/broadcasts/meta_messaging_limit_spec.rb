# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Broadcasts::MetaMessagingLimit do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
  end
  let(:waba) { channel.provider_config['business_account_id'] }
  let(:url) { %r{graph\.facebook\.com/v[\d.]+/#{waba}\?} }

  before { Rails.cache.delete("broadcasts:meta_messaging_limit:#{waba}") }

  def reply(tier)
    stub_request(:get, url).to_return(status: 200, headers: { 'Content-Type' => 'application/json' },
                                      body: { whatsapp_business_manager_messaging_limit: tier, id: waba }.to_json)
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

  describe '.resumes_at' do
    let(:broadcast) { create(:broadcast, account: account, inbox: channel.inbox, mode: 'official') }

    before do
      freeze_time
      allow(described_class).to receive(:new).and_return(instance_double(described_class, daily_limit: 2))
      create(:broadcast_recipient, broadcast: broadcast, status: :sent, sent_at: 20.hours.ago)
    end

    it 'com vaga, não espera' do
      expect(described_class.resumes_at(channel.inbox)).to be_nil
    end

    it 'com o limite cheio, volta quando o envio mais antigo completa 24h' do
      create(:broadcast_recipient, broadcast: broadcast, status: :sent, sent_at: 1.hour.ago)

      expect(described_class.resumes_at(channel.inbox)).to eq(4.hours.from_now)
    end
  end
end
